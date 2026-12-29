#!/usr/bin/env bash
# Say what one or more pull requests still need before they can merge.
#
#   pr-status.sh --repo OWNER/REPO NUMBER [NUMBER ...]
#
# Agents ask this all day, and putting the answer together by hand takes a read of the pull
# request, its checks, its review threads and the merge queue. This helper does it in two reads
# per pull request and prints one block for each:
#
#   OWNER/REPO#12 NEXT: fix the failed checks
#     state: open draft, merge BLOCKED, into main
#     head: 0123456789abcdef0123456789abcdef01234567
#     checks: 30 passed, 1 failed, 0 running, 4 skipped
#     failed: "Test" (required)
#     threads: 0 unresolved of 3
#
# NEXT names the first thing in the way. A pull request with the label "blocked" is never called
# ready. Other labels are only listed, so check what they mean in the repository. NEXT never says that a review is good enough: that
# depends on your own review rule, so "ready" always means "once your review rule is met".
# The answer is about the commit in the head line, so merge only that one, with
# gh pr merge --match-head-commit.
#
# Exit status: 0 when every pull request was read completely, which is not the same as ready. 2
# when any was not (its line says UNKNOWN, so treat it as not ready) or the call is wrong. It
# only reads.
set -euo pipefail

usage() {
  echo 'usage: pr-status.sh --repo OWNER/REPO NUMBER [NUMBER ...]' >&2
  exit 2
}

if [ "$#" -lt 3 ] || [ "$1" != --repo ]; then
  usage
fi
repo=$2
shift 2
[[ "$repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || usage
for number in "$@"; do
  [[ "$number" =~ ^[1-9][0-9]*$ ]] || usage
done

if ! command -v jq >/dev/null 2>&1 || ! command -v gh >/dev/null 2>&1; then
  echo 'pr-status.sh needs gh and jq' >&2
  exit 2
fi
export GH_TELEMETRY=0 GH_HOST=github.com

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)

# shellcheck disable=SC2016 # GraphQL variables, not shell expansions
query='query($owner:String!,$name:String!,$number:Int!,$endCursor:String){
  repository(owner:$owner,name:$name){defaultBranchRef{name} pullRequest(number:$number){
    number state isDraft headRefOid baseRefName mergeStateStatus reviewDecision
    mergeQueueEntry{state position} labels(first:100){totalCount nodes{name}}
    commits(last:1){nodes{commit{oid checkSuites(first:100){totalCount nodes{databaseId status conclusion
      workflowRun{databaseId event workflow{databaseId name}}}}}}}
    statusCheckRollup{contexts(first:100,after:$endCursor){
      totalCount pageInfo{hasNextPage endCursor}
      nodes{__typename
        ... on CheckRun{id name status conclusion isRequired(pullRequestNumber:$number)
          checkSuite{databaseId app{slug} workflowRun{databaseId event workflow{databaseId}}}}
        ... on StatusContext{id context state isRequired(pullRequestNumber:$number)}}}}}}}'

# Turns all pages and the thread count into the printed block. A page that is missing a field, or
# pages that disagree about the pull request, are an error and never an empty list of checks.
# shellcheck disable=SC2016 # jq program
program='
  def fail($why): error($why);
  def kind:
    if .__typename == "StatusContext" then
      if .state == "SUCCESS" then "passed"
      elif .state == "PENDING" or .state == "EXPECTED" then "running"
      elif .state == "FAILURE" or .state == "ERROR" then "failed"
      else fail("unknown status") end
    elif .__typename == "CheckRun" then
      if .status != "COMPLETED" then "running"
      elif .conclusion == "SUCCESS" then "passed"
      elif .conclusion == "SKIPPED" or .conclusion == "NEUTRAL" then "skipped"
      elif (.conclusion | type) == "string" then "failed"
      else fail("unknown conclusion") end
    else fail("unknown check") end;
  # Text from GitHub, without characters that could move the cursor or turn the line around.
  def clean: gsub("[\\p{C}\\p{Zl}\\p{Zp}]"; " ");
  def key: [.__typename, (.name // .context), .checkSuite.app.slug,
            .checkSuite.workflowRun.workflow.databaseId, .checkSuite.workflowRun.event];
  if length == 0 or any(.[]; (.errors // []) != []) then fail("read failed") else . end
  | [.[].data.repository.pullRequest] as $pages
  | if any($pages[]; type != "object" or .number != $pr) then fail("not found") else . end
  | if ([$pages[] | {state, isDraft, headRefOid}] | unique | length) != 1
    then fail("it changed while it was read") else . end
  # These three may be null, but a complete answer always has them.
  | if any($pages[]; (has("statusCheckRollup") and has("reviewDecision") and has("mergeQueueEntry")) | not)
    then fail("incomplete answer") else . end
  # GitHub works out the merge state after the first request, so the last page knows it best.
  | $pages[-1] as $p
  | .[-1].data.repository.defaultBranchRef.name as $default
  | if any($default, $p.state, $p.headRefOid, $p.baseRefName, $p.mergeStateStatus; type != "string")
      or ($p.isDraft | type) != "boolean" then fail("incomplete answer") else . end
  | if ($p.labels.nodes | type) != "array" or $p.labels.totalCount != ($p.labels.nodes | length)
      or any($p.labels.nodes[]; (.name | type) != "string") then fail("incomplete labels") else . end
  | [$p.labels.nodes[].name | clean] as $labels
  | ($p.baseRefName | clean) as $base | ($default | clean) as $default
  | [$pages[].statusCheckRollup | select(. != null) | .contexts] as $c
  | [$c[].nodes[]] as $all
  | if ($c | length) > 0 and (any($c[]; .totalCount != ($all | length)) or $c[-1].pageInfo.hasNextPage != false
        or ([$all[].id | strings] | unique | length) != ($all | length))
    then fail("incomplete checks") else . end
  # A new run leaves the checks of the older run in the list, so only the newest run of each check
  # counts. Two with the same name in one run are two jobs, and both count: after a rerun of one
  # job GitHub lists only the latest attempt. A newer run that skipped the check says nothing about
  # it, so then the last run that finished it, or is still at it, counts.
  | if any($all[]; .__typename == "CheckRun" and ((.checkSuite.databaseId | type) != "number"
      or (.checkSuite.workflowRun != null and any(.checkSuite.workflowRun | .databaseId, .workflow.databaseId; type != "number"))))
    then fail("incomplete checks") else . end
  # A workflow that failed before it started a job has no check at all. Only its check suite tells,
  # so read those as well. Suites without a workflow belong to apps and can stay queued for good.
  | $p.commits.nodes[-1].commit as $commit
  | if $commit.oid != $p.headRefOid or ($commit.checkSuites.nodes | type) != "array"
      or $commit.checkSuites.totalCount != ($commit.checkSuites.nodes | length)
    then fail("incomplete workflow runs") else . end
  | [$commit.checkSuites.nodes[] | select(.workflowRun != null)] as $suites
  | if any($suites[]; any(.workflowRun | .databaseId, .workflow.databaseId; type != "number")
      or any(.status, .workflowRun.event, .workflowRun.workflow.name; type != "string"))
    then fail("incomplete workflow runs") else . end
  | [$suites | group_by([.workflowRun.workflow.databaseId, .workflowRun.event])[]
      # As with checks, a newer run that skipped does not undo what an older run found.
      | max_by(.workflowRun.databaseId) as $last
      | if $last.conclusion == "SKIPPED"
        then (map(select(.conclusion != "SKIPPED" and .conclusion != "CANCELLED")) | max_by(.workflowRun.databaseId)) // $last
        else $last end
      | {run: .workflowRun.databaseId, workflow: .workflowRun.workflow.databaseId, event: .workflowRun.event,
         label: "workflow \(.workflowRun.workflow.name)", isRequired: false,
         kind: (if .status != "COMPLETED" then "running"
                elif any(.conclusion == ("SUCCESS", "SKIPPED", "NEUTRAL"); .) then "ok" else "failed" end)}] as $runs
  | def run: .checkSuite.workflowRun.databaseId // .checkSuite.databaseId // 0;
    def newest($runs): ($runs | max) as $run | map(select(run == $run));
    [$all | map(. + {kind: kind, label: (.name // .context)}) | group_by(key)[]
      | map(select(.kind != "skipped" and .conclusion != "CANCELLED") | run) as $told
      | newest(map(run)) as $last
      | if ($last | all(.kind == "skipped")) and $told != [] then newest($told) else $last end
      | .[]] as $listed
  # A newer run that skipped a check hides an older one that is still going and has yet to report
  # that check. Count the older run as well.
  | ($runs + [$suites[] | select(.status != "COMPLETED") | .workflowRun as $older
      | select(any($listed[]; .kind == "skipped" and run > $older.databaseId
          and .checkSuite.workflowRun.workflow.databaseId == $older.workflow.databaseId
          and .checkSuite.workflowRun.event == $older.event
          and (key as $k | any($all[]; key == $k and run == $older.databaseId) | not)))
      | select(any($runs[]; .run == $older.databaseId) | not)
      | {run: $older.databaseId, workflow: $older.workflow.databaseId, event: $older.event,
         label: "workflow \($older.workflow.name)", isRequired: false, kind: "running"}]) as $runs
  # While a newer run of the same workflow is going, an older result no longer counts.
  | [$listed[] | . as $check | select(any($runs[]; .kind == "running" and .run > ($check | run)
        and .workflow == $check.checkSuite.workflowRun.workflow.databaseId
        and .event == $check.checkSuite.workflowRun.event) | not)] as $current
  # Add a run only when none of its checks says the same.
  | ($current + [$runs[] | select(.kind != "ok") | . as $r
        | select(any($current[]; .kind == $r.kind and run == $r.run) | not)]) as $checks
  | def count($k): [$checks[] | select(.kind == $k)] | length;
    # Bots that only comment also report a check. Only a workflow is known to have run anything.
    def tested: any($checks[]; .kind == "passed" and .checkSuite.workflowRun != null);
    # Required ones first, and at most ten, since a large repository can run dozens at once.
    def names($k): [$checks[] | select(.kind == $k and ($k != "skipped" or .isRequired))] | sort_by(.isRequired != true) | map(
      (.label | clean | tojson) + (if .isRequired then " (required)" else "" end))
      | (.[:10] | join(", ")) + (if length > 10 then " and \(length - 10) more" else "" end);
    def finish($step): $step + ", once your review rule is met"
      + (if tested then "" else ", but no workflow has passed: make sure the tests have run" end)
      + (if names("skipped") != "" then ", but a required check was skipped: make sure that is right" else "" end)
      + (if $base != $default then " (it goes into \($base), not \($default))" else "" end);
    (if $p.state != "OPEN" then "nothing, it is " + ($p.state | ascii_downcase)
     elif $p.mergeQueueEntry.state == "UNMERGEABLE" then "find out why the merge queue cannot merge it"
     elif $p.mergeQueueEntry != null then "wait for the merge queue"
     elif $p.mergeStateStatus == "DIRTY" then "resolve the merge conflict with " + $base
     elif count("failed") > 0 then "fix the failed checks"
     elif $unresolved > 0 then "answer and resolve the review threads"
     elif count("running") > 0 then "wait for the running checks"
     elif $p.mergeStateStatus == "BEHIND" then "bring the branch up to date with " + $base
     elif $p.reviewDecision == "CHANGES_REQUESTED" then "answer the requested changes"
     elif any($labels[]; ascii_downcase == "blocked") then "find out what blocks it, it has the label \"blocked\""
     elif count("passed") == 0 then "find out why no check has run"
     elif $p.mergeStateStatus == "UNKNOWN" then "read it again, GitHub is still working out if it can merge"
     elif $p.mergeStateStatus == "UNSTABLE" then "find the check that has not passed, GitHub sees one that this list does not"
     elif $p.mergeStateStatus == "BLOCKED"
     then "find the missing required review or check" + (if $p.isDraft then ", then mark it ready" else "" end)
     elif $p.mergeStateStatus == "CLEAN" or $p.mergeStateStatus == "HAS_HOOKS"
     then finish(if $p.isDraft then "mark it ready" else "merge it" end)
     else "look at it on GitHub, its merge state is \($p.mergeStateStatus)" end) as $next
  | "\($repo)#\($pr) NEXT: \($next)",
    "  state: \($p.state | ascii_downcase)\(if $p.isDraft then " draft" else "" end), merge \($p.mergeStateStatus), into \($base)"
      + (if $p.mergeQueueEntry != null then ", queue place \($p.mergeQueueEntry.position) (\($p.mergeQueueEntry.state))" else "" end),
    "  head: \($p.headRefOid)",
    "  checks: \(count("passed")) passed, \(count("failed")) failed, \(count("running")) running, \(count("skipped")) skipped",
    (if count("failed") > 0 then "  failed: " + names("failed") else empty end),
    (if count("running") > 0 then "  running: " + names("running") else empty end),
    (if names("skipped") != "" then "  skipped: " + names("skipped") else empty end),
    (if $labels != [] then "  labels: " + ($labels | map(tojson) | join(", ")) else empty end),
    "  threads: \($unresolved) unresolved of \($total)"'

status=0
unknown() {
  printf '%s#%s UNKNOWN: %s\n' "$repo" "$1" "$2"
  status=2
}

for number in "$@"; do
  if ! pages=$(gh api graphql --paginate -f owner="${repo%%/*}" -f name="${repo#*/}" \
    -F number="$number" -f query="$query" 2>/dev/null); then
    unknown "$number" 'the pull request could not be read'
    continue
  fi
  threads=$("$here/count-unresolved-review-threads.sh" --repo "$repo" --pr "$number") || [ "$?" -eq 1 ] || {
    unknown "$number" "the review threads could not be read (${threads#UNKNOWN })"
    continue
  }
  unresolved=${threads#unresolved=}
  unresolved=${unresolved%% *}
  if ! block=$(jq -s -r --arg repo "$repo" --argjson pr "$number" --argjson unresolved "$unresolved" \
    --argjson total "${threads##*total=}" "$program" <<<"$pages" 2>&1); then
    block=${block##*: }
    unknown "$number" "${block%%$'\n'*}"
    continue
  fi
  printf '%s\n' "$block"
done
exit "$status"
