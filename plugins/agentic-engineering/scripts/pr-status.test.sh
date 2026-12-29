#!/usr/bin/env bash
# Hermetic tests for pr-status.sh. A stub gh on PATH answers from files, so nothing is sent.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/pr-status.test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"

# The checks query names statusCheckRollup, the thread query names reviewThreads.
cat >"$tmp/bin/gh" <<'STUB'
#!/usr/bin/env bash
case "$*" in
*statusCheckRollup*) file=$STUB_DIR/pr.json ;;
*reviewThreads*) file=$STUB_DIR/threads.json ;;
*) exit 9 ;;
esac
[ -s "$file" ] || exit 1
cat "$file"
STUB
chmod +x "$tmp/bin/gh"
export STUB_DIR=$tmp

pass=0
fail=0
run() { out=$(PATH="$tmp/bin:$PATH" "$here/pr-status.sh" "$@" 2>&1) && rc=0 || rc=$?; }
check() { # name, expected exit status, text that must be in the output
  if [ "$rc" -eq "$2" ] && [[ "$out" == *"$3"* ]]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s: exit %s, wanted %s with "%s"\n%s\n' "$1" "$rc" "$2" "$3" "$out"
  fi
}

run_check() { # name, status, conclusion, [run], [required]
  jq -nc --arg n "$1" --arg s "$2" --arg c "$3" --argjson t "${4:-1}" --argjson r "${5:-false}" \
    '{__typename:"CheckRun",name:$n,status:$s,conclusion:(if $c=="" then null else $c end),
      isRequired:$r,checkSuite:{databaseId:$t,app:{slug:"github-actions"},
        workflowRun:{databaseId:$t,event:"pull_request",workflow:{databaseId:1}}}}'
}
passed=$(run_check Test COMPLETED SUCCESS)

# page <nodes as JSON lines> [jq edit of the pull request]
page() {
  jq -sc '{data:{repository:{defaultBranchRef:{name:"main"},pullRequest:{number:7,state:"OPEN",isDraft:false,headRefOid:"abc",
    baseRefName:"main",mergeStateStatus:"CLEAN",labels:{totalCount:0,nodes:[]},reviewDecision:null,mergeQueueEntry:null,
    statusCheckRollup:{contexts:{totalCount:length,pageInfo:{hasNextPage:false,endCursor:null},
      nodes:(to_entries | map({id:"\(.value | .name // .context)\(.key)"} + .value))}}}}}}
    | .data.repository.pullRequest |= (
        .commits = {nodes:[{commit:{oid:.headRefOid,checkSuites:{nodes:
          ([.statusCheckRollup.contexts.nodes[] | select(.checkSuite.workflowRun != null)]
            | group_by(.checkSuite.databaseId) | map(.[0].checkSuite + {
                status:(if all(.[]; .status == "COMPLETED") then "COMPLETED" else "IN_PROGRESS" end),
                conclusion:(if any(.[]; .conclusion == "FAILURE") then "FAILURE"
                  elif any(.[]; .conclusion == "CANCELLED") then "CANCELLED" else "SUCCESS" end)}
              | .workflowRun.workflow.name = "CI"))}}}]}
        | .commits.nodes[0].commit.checkSuites.totalCount = (.commits.nodes[0].commit.checkSuites.nodes | length)
        | ('"${2:-.}"'))' <<<"$1"
}
threads() { # resolved flags
  jq -nc --argjson r "$1" '{data:{repository:{nameWithOwner:"o/r",pullRequest:{number:7,reviewThreads:{
    totalCount:($r|length),nodes:[$r|to_entries[]|{id:"t\(.key)",isResolved:.value}],
    pageInfo:{hasNextPage:false,endCursor:(if ($r|length)>0 then "x" else null end)}}}}}}' >"$tmp/threads.json"
}
expect_next() { # name, nodes, jq edit, next step
  page "$2" "$3" >"$tmp/pr.json"
  run --repo o/r 7
  check "$1" 0 "o/r#7 NEXT: $4"
}

threads '[true]'
expect_next clean "$passed" . 'merge it, once your review rule is met'
check 'counts' 0 'checks: 1 passed, 0 failed, 0 running, 0 skipped'
check 'threads line' 0 'threads: 0 unresolved of 1'
expect_next draft "$passed" '.isDraft=true' 'mark it ready, once your review rule is met'
expect_next conflict "$passed" '.mergeStateStatus="DIRTY"' 'resolve the merge conflict with main'
expect_next behind "$passed" '.mergeStateStatus="BEHIND"' 'bring the branch up to date with main'
expect_next blocked "$passed" '.mergeStateStatus="BLOCKED"' 'find the missing required review or check'
expect_next unknown "$passed" '.mergeStateStatus="UNKNOWN"' 'read it again'
expect_next changes "$passed" '.reviewDecision="CHANGES_REQUESTED"' 'answer the requested changes'
expect_next merged "$passed" '.state="MERGED"' 'nothing, it is merged'
expect_next queued "$passed" '.mergeQueueEntry={state:"QUEUED",position:2}' 'wait for the merge queue'
check 'queue place' 0 'queue place 2 (QUEUED)'
expect_next 'queue cannot merge' "$passed" '.mergeQueueEntry={state:"UNMERGEABLE",position:1}' 'find out why the merge queue'

# "Merge it" needs a merge state that is known to be good, for a draft too.
expect_next unstable "$passed" '.mergeStateStatus="UNSTABLE"' 'find the check that has not passed'
expect_next 'new merge state, draft' "$passed" '.isDraft=true | .mergeStateStatus="SOMETHING_NEW"' 'look at it on GitHub'
expect_next 'unstable draft' "$passed" '.isDraft=true | .mergeStateStatus="UNSTABLE"' 'find the check that has not passed'
expect_next 'new merge state' "$passed" '.mergeStateStatus="SOMETHING_NEW"' 'look at it on GitHub, its merge state is SOMETHING_NEW'
expect_next hooks "$passed" '.mergeStateStatus="HAS_HOOKS"' 'merge it, once'
expect_next 'unknown draft' "$passed" '.isDraft=true | .mergeStateStatus="UNKNOWN"' 'read it again'
expect_next 'blocked draft' "$passed" '.isDraft=true | .mergeStateStatus="BLOCKED"' 'find the missing required review or check, then mark it ready'
expect_next 'other base' "$passed" '.baseRefName="part-one"' 'merge it, once your review rule is met (it goes into part-one, not main)'

# A bot that reports a check has not tested anything.
bot='{"__typename":"StatusContext","context":"CodeRabbit","state":"SUCCESS"}'
expect_next 'only a bot' "$bot" . 'merge it, once your review rule is met, but no workflow has passed'
expect_next 'only a bot, draft' "$bot" '.isDraft=true' 'mark it ready, once your review rule is met, but no workflow has passed'

# A pull request that is parked with a label is not ready, however green it is.
labels() { printf '.labels={totalCount:1,nodes:[{name:"%s"}]}' "$1"; }
expect_next 'parked' "$passed" "$(labels blocked)" 'find out what blocks it, it has the label "blocked"'
expect_next 'parked draft' "$passed" "$(labels Blocked) | .isDraft=true" 'find out what blocks it'
expect_next 'parked and red' "$(run_check Lint COMPLETED FAILURE)" "$(labels blocked)" 'fix the failed checks'
expect_next 'another label' "$passed" "$(labels 'needs docs')" 'merge it'
check 'lists it' 0 'labels: "needs docs"'
expect_next 'no label' "$passed" . 'merge it'
[[ "$out" != *labels:* ]] && rc=0 || rc=1
check 'no empty line for labels' 0 'NEXT: merge it'

# No passed check is never ready.
expect_next 'no checks' '' '.statusCheckRollup=null' 'find out why no check has run'
expect_next 'only skipped' "$(run_check Test COMPLETED SKIPPED)" . 'find out why no check has run'
expect_next 'only neutral' "$(run_check Test COMPLETED NEUTRAL)" . 'find out why no check has run'

failed=$(run_check Lint COMPLETED FAILURE 1 true)
running=$(run_check Build IN_PROGRESS '')
expect_next failed "$passed"$'\n'"$failed"$'\n'"$running" . 'fix the failed checks'
check 'names the failed check' 0 'failed: "Lint" (required)'
check 'names the running check' 0 'running: "Build"'
expect_next running "$passed"$'\n'"$running" . 'wait for the running checks'
for conclusion in CANCELLED TIMED_OUT ACTION_REQUIRED STALE; do
  expect_next "$conclusion counts as failed" "$(run_check Lint COMPLETED "$conclusion")" . 'fix the failed checks'
done

# Only the newest run of a check counts, whichever order they come in.
newer=$(run_check Lint COMPLETED SUCCESS 2)
expect_next 'rerun passed' "$newer"$'\n'"$failed" . 'merge it'
later_failure=$(run_check Test COMPLETED FAILURE 3)
expect_next 'rerun failed' "$later_failure"$'\n'"$passed" . 'fix the failed checks'

# Two jobs of one run can share a name. Neither may hide the other.
expect_next 'twin failed' "$newer"$'\n'"$(run_check Lint COMPLETED FAILURE 2)" . 'fix the failed checks'
expect_next 'twin running' "$newer"$'\n'"$(run_check Lint IN_PROGRESS '' 2)" . 'wait for the running checks'

# Nor may another workflow that has the same name.
expect_next 'twin workflow' "$(jq -c '.checkSuite.workflowRun.workflow.databaseId=2' <<<"$newer")"$'\n'"$(run_check Lint COMPLETED FAILURE 1)" . 'fix the failed checks'

# A newer run that skipped a check does not undo what an older run found.
not_run=$(run_check Lint COMPLETED SKIPPED 4)
expect_next 'failed, then skipped' "$passed"$'\n'"$failed"$'\n'"$not_run" . 'fix the failed checks'
expect_next 'running, then skipped' "$passed"$'\n'"$(run_check Lint IN_PROGRESS '')"$'\n'"$not_run" . 'wait for the running checks'
expect_next 'cancelled, then skipped' "$passed"$'\n'"$(run_check Lint COMPLETED CANCELLED)"$'\n'"$not_run" . 'merge it'
expect_next 'one of two cancelled, then skipped' "$newer"$'\n'"$(run_check Lint COMPLETED CANCELLED 2)"$'\n'"$not_run" . 'fix the failed checks'
expect_next 'failed, passed, then skipped' "$failed"$'\n'"$newer"$'\n'"$not_run" . 'merge it'
expect_next 'failed, cancelled, then skipped' "$passed"$'\n'"$failed"$'\n'"$(run_check Lint COMPLETED CANCELLED 2)"$'\n'"$not_run" . 'fix the failed checks'

# A workflow run that has no check, because it failed before a job started, waits for approval or
# is between two jobs, is known only from its check suite.
suite() { # status, conclusion, run, [workflow]: a jq edit that adds the suite
  printf '.commits.nodes[0].commit.checkSuites |= (.totalCount += 1 | .nodes += [{databaseId:9%s,status:"%s",conclusion:%s,workflowRun:{databaseId:%s,event:"pull_request",workflow:{databaseId:%s,name:"Go"}}}])' \
    "$3" "$1" "$2" "$3" "${4:-2}"
}
expect_next 'never started' "$passed" "$(suite COMPLETED '"STARTUP_FAILURE"' 5)" 'fix the failed checks'
check 'names the workflow' 0 'failed: "workflow Go"'
expect_next 'waits for approval' "$passed" "$(suite COMPLETED '"ACTION_REQUIRED"' 5)" 'fix the failed checks'
expect_next 'skipped workflow' "$passed" "$(suite COMPLETED '"SKIPPED"' 5)" 'merge it'
expect_next 'started on the second try' "$passed" "$(suite COMPLETED '"STARTUP_FAILURE"' 5) | $(suite COMPLETED '"SUCCESS"' 6)" 'merge it'
expect_next 'never started, then skipped' "$passed" "$(suite COMPLETED '"STARTUP_FAILURE"' 5) | $(suite COMPLETED '"SKIPPED"' 6)" 'fix the failed checks'
expect_next 'waits for approval, then skipped' "$passed" "$(suite COMPLETED '"ACTION_REQUIRED"' 5) | $(suite COMPLETED '"SKIPPED"' 6)" 'fix the failed checks'
expect_next 'still going, then skipped' "$passed" "$(suite IN_PROGRESS null 5) | $(suite COMPLETED '"SKIPPED"' 6)" 'wait for the running checks'
expect_next 'never started, passed, then skipped' "$passed" "$(suite COMPLETED '"STARTUP_FAILURE"' 5) | $(suite COMPLETED '"SUCCESS"' 6) | $(suite COMPLETED '"SKIPPED"' 7)" 'merge it'
expect_next 'cancelled, then skipped, no checks' "$passed" "$(suite COMPLETED '"CANCELLED"' 5) | $(suite COMPLETED '"SKIPPED"' 6)" 'merge it'
expect_next 'old run stuck in the queue' "$passed" "$(suite QUEUED null 5) | $(suite COMPLETED '"SUCCESS"' 6)" 'merge it'
expect_next 'app suite stuck in the queue' "$passed" "$(suite QUEUED null 5) | .commits.nodes[0].commit.checkSuites.nodes[-1].workflowRun=null" 'merge it'
expect_next 'green, newer run between jobs' "$passed" "$(suite IN_PROGRESS null 5 1)" 'wait for the running checks'
expect_next 'red, newer run between jobs' "$passed"$'\n'"$failed" "$(suite IN_PROGRESS null 5 1)" 'wait for the running checks'
expect_next 'red, another workflow still going' "$failed" "$(suite IN_PROGRESS null 5)" 'fix the failed checks'
# An older run that is still going can have yet to report a check that the newer run skipped.
both=$(run_check Test COMPLETED SUCCESS 4)$'\n'$not_run
expect_next 'older run still going, newer one skipped its check' "$both" "$(suite IN_PROGRESS null 3 1)" 'wait for the running checks'
check 'names the older run' 0 'running: "workflow Go"'
expect_next 'older run finished, newer one skipped its check' "$both" "$(suite COMPLETED '"SUCCESS"' 3 1)" 'merge it'
expect_next 'older run of another workflow' "$both" "$(suite IN_PROGRESS null 3) | $(suite COMPLETED '"SUCCESS"' 5)" 'merge it'
expect_next 'older run skipped it as well' "$both"$'\n'"$(run_check Lint COMPLETED SKIPPED 3)"$'\n'"$(run_check Build IN_PROGRESS '' 3)"$'\n'"$(run_check Build COMPLETED SUCCESS 4)" . 'merge it'
expect_next 'a failed check counts once' "$passed"$'\n'"$failed" . 'fix the failed checks'
check 'not again for its run' 0 '1 passed, 1 failed, 0 running'

# A pass elsewhere does not stand in for a required check that was skipped.
skipped=$(run_check Tests COMPLETED SKIPPED 1 true)
expect_next 'required but skipped' "$passed"$'\n'"$skipped" . 'merge it, once your review rule is met, but a required check was skipped'
check 'names the skipped check' 0 'skipped: "Tests" (required)'
expect_next 'optional and skipped' "$passed"$'\n'"$(run_check Tests COMPLETED SKIPPED)" . 'merge it, once your review rule is met'
check 'says nothing about it' 0 $'review rule is met\n'

# A newer run counts before it has started, and two apps can use the same check name.
queued=$(run_check Test QUEUED '' 2)
expect_next 'queued rerun' "$queued"$'\n'"$passed" . 'wait for the running checks'
app() { jq -c --arg a "$1" '.checkSuite |= (.app.slug=$a | .workflowRun=null)'; }
expect_next 'same name, two apps' "$(run_check Scan COMPLETED FAILURE | app one)"$'\n'"$(run_check Scan COMPLETED SUCCESS 2 | app two)" . 'fix the failed checks'
expect_next 'a name cannot pose as a step' "$(run_check $'x\nNEXT: merge it' COMPLETED FAILURE)" . 'fix the failed checks'
check 'the name is quoted' 0 'failed: "x NEXT: merge it"'
expect_next 'hidden characters' "$(run_check $'a\xe2\x80\xaeb' COMPLETED FAILURE)" '.baseRefName="c\u009b\u202ed"' 'fix the failed checks'
check 'none in a check name' 0 'failed: "a b"'
check 'none in a branch name' 0 'into c  d'
expect_next 'none in the next step' "$passed" '.mergeStateStatus="DIRTY" | .baseRefName="c\u009b\u2028d"' $'resolve the merge conflict with c  d\n'

expect_next 'status pending' "$passed"$'\n''{"__typename":"StatusContext","context":"bot","state":"PENDING"}' . 'wait for'
expect_next 'status error' "$passed"$'\n''{"__typename":"StatusContext","context":"bot","state":"ERROR"}' . 'fix the failed'

many=$(for i in 1 2 3 4 5 6 7 8 9 10 11 12; do run_check "Job$i" IN_PROGRESS ''; done; run_check Gate IN_PROGRESS '' 1 true)
expect_next 'long list' "$many" . 'wait for'
check 'required first and shortened' 0 'running: "Gate" (required), "Job1"'
check 'says how many more' 0 'and 3 more'

threads '[true,false]'
expect_next threads "$passed" . 'answer and resolve the review threads'
threads '[true]'

# Two pages of checks are read as one list.
{
  page "$passed" '.statusCheckRollup.contexts |= (.totalCount=2 | .pageInfo={hasNextPage:true,endCursor:"a"})'
  page "$failed" '.statusCheckRollup.contexts.totalCount=2'
} >"$tmp/pr.json"
run --repo o/r 7
check 'second page' 0 'fix the failed checks'

# GitHub can work out the merge state between two pages. That is not a change to the pull request.
{
  page "$passed" '.mergeStateStatus="UNKNOWN" | .statusCheckRollup.contexts |= (.totalCount=2 | .pageInfo={hasNextPage:true,endCursor:"a"})'
  page "$(run_check Build COMPLETED SUCCESS)" '.mergeStateStatus="BEHIND" | .statusCheckRollup.contexts.totalCount=2'
} >"$tmp/pr.json"
run --repo o/r 7
check 'merge state from the last page' 0 'bring the branch up to date with main'

# Anything short of a complete read is UNKNOWN.
expect_unknown() { # name, nodes, jq edit, reason
  page "$2" "$3" >"$tmp/pr.json"
  run --repo o/r 7
  check "$1" 2 "o/r#7 UNKNOWN: $4"
}
expect_unknown 'missing page' "$passed" '.statusCheckRollup.contexts.totalCount=2' 'incomplete checks'
expect_unknown 'more pages left' "$passed" '.statusCheckRollup.contexts.pageInfo.hasNextPage=true' 'incomplete checks'
expect_unknown 'other pull request' "$passed" '.number=8' 'not found'
expect_unknown 'missing field' "$passed" 'del(.mergeStateStatus)' 'incomplete answer'
for field in statusCheckRollup reviewDecision mergeQueueEntry; do
  expect_unknown "no $field" "$passed" "del(.$field)" 'incomplete answer'
done
expect_unknown 'no commit' "$passed" 'del(.commits)' 'incomplete workflow runs'
expect_unknown 'another commit' "$passed" '.commits.nodes[0].commit.oid="def"' 'incomplete workflow runs'
expect_unknown 'more suites than were read' "$passed" '.commits.nodes[0].commit.checkSuites.totalCount=101' 'incomplete workflow runs'
expect_unknown 'no workflow number' "$passed" "$(suite COMPLETED '"SUCCESS"' 5 null)" 'incomplete workflow runs'
expect_unknown 'more labels than were read' "$passed" '.labels.totalCount=1' 'incomplete labels'
expect_unknown 'no labels' "$passed" 'del(.labels)' 'incomplete labels'
expect_unknown 'a check twice' "$passed"$'\n'"$running" '.statusCheckRollup.contexts.nodes |= map(.id="same")' 'incomplete checks'
expect_unknown 'no run number' "$(jq -c '.checkSuite.workflowRun.databaseId=null' <<<"$passed")" . 'incomplete checks'
expect_unknown 'no suite' "$(jq -c '.checkSuite=null' <<<"$passed")" . 'incomplete checks'
{
  page "$passed" '.statusCheckRollup.contexts |= (.totalCount=2 | .pageInfo={hasNextPage:true,endCursor:"a"})'
  page "$running" '.statusCheckRollup.contexts.totalCount=3'
} >"$tmp/pr.json"
run --repo o/r 7
check 'a check appeared while reading' 2 'incomplete checks'
expect_unknown 'new conclusion shape' "$(run_check Test COMPLETED '')" . 'unknown conclusion'
{
  page "$passed" '.statusCheckRollup.contexts |= (.totalCount=2 | .pageInfo={hasNextPage:true,endCursor:"a"})'
  page "$newer" '.headRefOid="def" | .statusCheckRollup.contexts.totalCount=2'
} >"$tmp/pr.json"
run --repo o/r 7
check 'pushed while reading' 2 'it changed while it was read'
page "$passed" | jq -c '.errors=[{message:"x"}]' >"$tmp/pr.json"
run --repo o/r 7
check 'error in the answer' 2 'read failed'
: >"$tmp/pr.json"
run --repo o/r 7
check 'failed read' 2 'could not be read'
page "$passed" >"$tmp/pr.json"
: >"$tmp/threads.json"
run --repo o/r 7
check 'failed thread read' 2 'the review threads could not be read (read-failed)'

# One unreadable pull request does not hide the others.
threads '[true]'
run --repo o/r 8 7
check 'keeps going' 2 'o/r#7 NEXT: merge it'

for args in '' '--repo o/r' '--repo o 7' '--repo o/r x' '--repo o/r 0' '7 --repo o/r'; do
  # shellcheck disable=SC2086 # each word is an argument
  run $args
  check "usage: $args" 2 'usage: pr-status.sh'
done

printf 'pr-status: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
