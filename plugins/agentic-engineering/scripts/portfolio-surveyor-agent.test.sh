#!/usr/bin/env bash
#
# Contract test for the portfolio-surveyor agent definition.
#
# GitHub's issueDependenciesSummary exposes open and total blocker counts
# without fetching blocker nodes. Pin that boundary-safe shape and exercise its
# fail-closed projection before the surveyor can classify a candidate.
#
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SURVEYOR="$HERE/../agents/portfolio-surveyor.agent.md"
GUARD="$HERE/forge-readonly-guard.sh"

fail() {
  printf 'portfolio-surveyor agent contract: FAIL — %s\n' "$*" >&2
  exit 1
}

grep -Fq 'issueDependenciesSummary{blockedBy totalBlockedBy}' "$SURVEYOR" ||
  fail 'dependency reads must request the boundary-safe open and total blocker summary'
if grep -Fq -- '--json issueType,blockedBy,assignees' "$SURVEYOR"; then
  fail 'dependency reads must not enumerate blocker nodes through gh issue view'
fi

CI_STEP=$(sed -n \
  '/^### 4\. CI red on the default branch/,/^### 5\. Triage, stale, and advance signals/p' \
  "$SURVEYOR" | tr '\n' ' ' | tr -s '[:space:]' ' ')
[ -n "$CI_STEP" ] || fail 'could not extract the default-branch CI step'
# shellcheck disable=SC2016 # Backticks are literal Markdown contract text.
for log_scope_fragment in \
  'Never read a workflow log body from this survey.' \
  '`--log-failed`, `--log` and `--job`' \
  '`repos/<owner>/<repo>/actions/runs/<run_id>/attempts/<run_attempt>/jobs`' \
  '["failure","timed_out","startup_failure"]' \
  '[.id,.check_run_url]' \
  '`repos/<owner>/<repo>/actions/jobs/<job_id>`' \
  '`repos/<owner>/<repo>/check-runs/<check_run_id>/annotations`' \
  'select(.annotation_level=="failure")' \
  '**with `--paginate`**' \
  'the orchestrator reads the log itself'; do
  grep -Fq "$log_scope_fragment" <<<"$CI_STEP" ||
    fail "default-branch CI must preserve the workflow-log scope contract: $log_scope_fragment"
done
# shellcheck disable=SC2016 # The asserted agent text contains a literal shell idiom.
grep -Fq 'Read the verdict from the helper'"'"'s native tool result, never by appending the guard-denied `; echo "EXIT=$?"` idiom.' \
  <<<"$CI_STEP" ||
  fail 'default-branch CI must prescribe the native tool result instead of denied shell exit capture'
grep -Fq '| observed native process status 0 and completely empty output | no red runs → that branch is **green** |' \
  <<<"$CI_STEP" ||
  fail 'green must require both observed native process status 0 and completely empty classifier output'
# shellcheck disable=SC2016 # Backticks belong to the asserted Markdown contract.
grep -Fq '| observed native process status 0 and **well-formed TSV rows** — exactly nine tab-separated fields in helper order: numeric `workflow_id`, red `conclusion` (`failure`, `timed_out`, or `startup_failure`), `html_url`, `name`, supported `event`, `path`, valid `created_at`, numeric `run_id`, positive numeric `run_attempt` | those are the **red runs** |' \
  <<<"$CI_STEP" ||
  fail 'the complete nine-field TSV predicate must map to the red verdict as one table row'
# shellcheck disable=SC2016 # Backticks belong to the asserted Markdown contract.
grep -Fq '| any nonzero or unavailable native process status; or any other output, including mixed valid and malformed rows | the helper FAILED → **`QUERY-UNKNOWN`**; never `nothing_on_fire: true` |' \
  <<<"$CI_STEP" ||
  fail 'nonzero or unavailable status and malformed or mixed output must fail closed as QUERY-UNKNOWN'

JQ_FILTER=$(sed -n \
  "/issueDependenciesSummary{blockedBy totalBlockedBy}/{n;s/^[[:space:]]*--jq '\\(.*\\)'$/\\1/p;}" \
  "$SURVEYOR")
[ -n "$JQ_FILTER" ] || fail 'could not extract the prescribed dependency jq filter'

# Fixtures written before the label read carry none. Give each a complete, empty label list so it
# still exercises the field it was written for; the label cases below pass their own list untouched.
with_labels() {
  jq -c 'if (.data.repository.issue|type)=="object" and (.data.repository.issue|has("labels")|not)
         then .data.repository.issue.labels={"totalCount":0,"nodes":[]} else . end' <<<"$1"
}

expect_output() {
  local label=$1 requested=$2 input=$3 expected=$4 actual filter
  filter=${JQ_FILTER//<number>/$requested}
  actual=$(jq -c "$filter" <<<"$(with_labels "$input")") ||
    fail "$label: valid dependency summary was rejected"
  [ "$actual" = "$expected" ] ||
    fail "$label: expected $expected, got $actual"
}

expect_unknown() {
  local label=$1 input=$2 output filter
  filter=${JQ_FILTER//<number>/3196}
  if output=$(jq -c "$filter" <<<"$(with_labels "$input")" 2>&1); then
    fail "$label: malformed dependency summary produced actionable output: $output"
  fi
}

# A label can be a consumer's skip reason, so the candidate's labels come from this read and an
# unread list is never an empty one (agent-plugins#545).
labelled() {
  jq -c --argjson labels "$1" '.data.repository.issue.labels=$labels' \
    <<<'{"data":{"repository":{"issue":{"number":3196,"issueDependenciesSummary":{"blockedBy":0,"totalBlockedBy":0},"subIssuesSummary":{"total":0,"completed":0}}}}}'
}
expect_labels() {
  local label=$1 labels=$2 expected=$3 actual
  actual=$(jq -c "${JQ_FILTER//<number>/3196}" <<<"$(labelled "$labels")") ||
    fail "$label: complete label list was rejected"
  [ "$actual" = "{\"number\":3196,\"openBlockedBy\":0,\"totalBlockedBy\":0,\"completedSubIssues\":0,\"totalSubIssues\":0,\"labels\":$expected}" ] ||
    fail "$label: expected labels $expected, got $actual"
}
expect_labels_unknown() {
  local label=$1 input=$2 output
  if output=$(jq -c "${JQ_FILTER//<number>/3196}" <<<"$input" 2>&1); then
    fail "$label: unread label list produced actionable output: $output"
  fi
}
expect_labels 'no labels' '{"totalCount":0,"nodes":[]}' '[]'
expect_labels 'a parking label is reported' \
  '{"totalCount":2,"nodes":[{"name":"roadmap"},{"name":"blocked"}]}' '["blocked","roadmap"]'
expect_labels_unknown 'absent label list' \
  '{"data":{"repository":{"issue":{"number":3196,"issueDependenciesSummary":{"blockedBy":0,"totalBlockedBy":0},"subIssuesSummary":{"total":0,"completed":0}}}}}'
expect_labels_unknown 'null label list' "$(labelled 'null')"
expect_labels_unknown 'label list cut short' "$(labelled '{"totalCount":2,"nodes":[{"name":"roadmap"}]}')"
expect_labels_unknown 'label count missing' "$(labelled '{"nodes":[]}')"
expect_labels_unknown 'label nodes missing' "$(labelled '{"totalCount":0}')"
expect_labels_unknown 'label node without a name' "$(labelled '{"totalCount":1,"nodes":[{}]}')"
expect_labels_unknown 'empty label name' "$(labelled '{"totalCount":1,"nodes":[{"name":""}]}')"
expect_labels_unknown 'null label node' "$(labelled '{"totalCount":1,"nodes":[null]}')"

expect_output 'open and closed blockers' 3196 \
  '{"data":{"repository":{"issue":{"number":3196,"issueDependenciesSummary":{"blockedBy":2,"totalBlockedBy":3},"subIssuesSummary":{"total":0,"completed":0}}}}}' \
  '{"number":3196,"openBlockedBy":2,"totalBlockedBy":3,"completedSubIssues":0,"totalSubIssues":0,"labels":[]}'
expect_output 'closed blockers only' 3261 \
  '{"data":{"repository":{"issue":{"number":3261,"issueDependenciesSummary":{"blockedBy":0,"totalBlockedBy":1},"subIssuesSummary":{"total":3,"completed":1}}}}}' \
  '{"number":3261,"openBlockedBy":0,"totalBlockedBy":1,"completedSubIssues":1,"totalSubIssues":3,"labels":[]}'
expect_output 'no blockers' 5948 \
  '{"data":{"repository":{"issue":{"number":5948,"issueDependenciesSummary":{"blockedBy":0,"totalBlockedBy":0},"subIssuesSummary":{"total":0,"completed":0}}}}}' \
  '{"number":5948,"openBlockedBy":0,"totalBlockedBy":0,"completedSubIssues":0,"totalSubIssues":0,"labels":[]}'

# Negative control: every child closed while the parent stayed open is the delivered-but-open
# shape (monorepo#2994 after its only child, #3668, shipped). The read must surface it, not hide it.
expect_output 'every sub-issue closed' 2994 \
  '{"data":{"repository":{"issue":{"number":2994,"issueDependenciesSummary":{"blockedBy":0,"totalBlockedBy":0},"subIssuesSummary":{"total":1,"completed":1}}}}}' \
  '{"number":2994,"openBlockedBy":0,"totalBlockedBy":0,"completedSubIssues":1,"totalSubIssues":1,"labels":[]}'

expect_unknown 'foreign issue' \
  '{"data":{"repository":{"issue":{"number":3197,"issueDependenciesSummary":{"blockedBy":0,"totalBlockedBy":0},"subIssuesSummary":{"total":0,"completed":0}}}}}'
expect_unknown 'missing sub-issue summary' \
  '{"data":{"repository":{"issue":{"number":3196,"issueDependenciesSummary":{"blockedBy":0,"totalBlockedBy":0}}}}}'
expect_unknown 'null sub-issue summary' \
  '{"data":{"repository":{"issue":{"number":3196,"issueDependenciesSummary":{"blockedBy":0,"totalBlockedBy":0},"subIssuesSummary":null}}}}'
expect_unknown 'wrong-shaped completed count' \
  '{"data":{"repository":{"issue":{"number":3196,"issueDependenciesSummary":{"blockedBy":0,"totalBlockedBy":0},"subIssuesSummary":{"total":2,"completed":"1"}}}}}'
expect_unknown 'completed exceeds total' \
  '{"data":{"repository":{"issue":{"number":3196,"issueDependenciesSummary":{"blockedBy":0,"totalBlockedBy":0},"subIssuesSummary":{"total":1,"completed":2}}}}}'

# The sub-issue summary is delivery evidence only. Pin the rule in its operative paragraph and the
# digest row, and prove each pin fails when that text moves out of its section.
check_subissue_rule() {
  local source=$1 step5 advance
  step5=$(sed -n '/^### 5\. Triage, stale, and advance signals/,/^#### Advance selection evidence$/p' "$source")
  advance=$(sed -n '/^### Advance$/,/^```$/p' "$source")
  # shellcheck disable=SC2016 # Backticks are literal Markdown contract text.
  grep -Fq '`subIssuesSummary` is **delivery evidence, never a skip reason**.' <<<"$step5" || return 1
  grep -Fq 'Never drop, down-rank or close that candidate yourself.' <<<"$step5" || return 1
  grep -Fq 'on every Advance candidate this query deepens' <<<"$step5" || return 1
  grep -Fq 'A ranked candidate you never deepen has no counts' <<<"$step5" || return 1
  grep -Fq 'subissues=<completed>/<total> DELIVERY-CHECK' <<<"$advance" || return 1
}
check_subissue_rule "$SURVEYOR" ||
  fail 'the sub-issue summary must be pinned as delivery evidence, never a skip reason, with its digest row'
MUTANT=$(mktemp)
trap 'rm -f "$MUTANT"' EXIT
# shellcheck disable=SC2016 # Backticks are literal Markdown contract text.
for removed in '`subIssuesSummary` is **delivery evidence' 'right. Never drop, down-rank or close' 'this query deepens, so the consumer' 'A ranked candidate you never deepen' '— subissues=<completed>/<total> DELIVERY-CHECK'; do
  awk -v r="$removed" 'index($0,r) && !done {held=$0; done=1; next} {print} END {if (!done) exit 1; print "\n## Appendix\n" held}' \
    "$SURVEYOR" >"$MUTANT" || fail "removal control did not fire: $removed"
  if check_subissue_rule "$MUTANT"; then
    fail "text moved out of its section still satisfied the sub-issue rule: $removed"
  fi
done

# The label list is the only source for a label-based skip (agent-plugins#545). Pin the rule in its
# operative paragraph and the digest row, with the same moved-text control as above.
check_label_rule() {
  local source=$1 step5 advance
  step5=$(sed -n '/^### 5\. Triage, stale, and advance signals/,/^#### Advance selection evidence$/p' "$source")
  advance=$(sed -n '/^### Advance$/,/^```$/p' "$source")
  # shellcheck disable=SC2016 # Backticks are literal Markdown contract text.
  grep -Fq '`labels` is **the only source for a label-based skip**.' <<<"$step5" || return 1
  grep -Fq 'labels a search or census row carried' <<<"$step5" || return 1
  grep -Fq '"not blocked", without this read' <<<"$step5" || return 1
  # shellcheck disable=SC2016 # Backticks are literal Markdown contract text.
  grep -Fq 'malformed label list makes the candidate `QUERY-UNKNOWN`, never label-free.' <<<"$step5" || return 1
  grep -Fq -- '— labels=<name,...>|none' <<<"$advance" || return 1
}
check_label_rule "$SURVEYOR" ||
  fail 'the label list must be pinned as the only source for a label-based skip, with its digest row'
# shellcheck disable=SC2016 # Backticks are literal Markdown contract text.
for removed in '`labels` is **the only source' 'labels a search or census row carried' '"not blocked", without this read' 'malformed label list makes the candidate' '— labels=<name,...>|none'; do
  awk -v r="$removed" 'index($0,r) && !done {held=$0; done=1; next} {print} END {if (!done) exit 1; print "\n## Appendix\n" held}' \
    "$SURVEYOR" >"$MUTANT" || fail "removal control did not fire: $removed"
  if check_label_rule "$MUTANT"; then
    fail "text moved out of its section still satisfied the label rule: $removed"
  fi
done

expect_unknown 'missing issue' \
  '{"data":{"repository":{"issue":null}}}'
expect_unknown 'missing summary' \
  '{"data":{"repository":{"issue":{"number":3196}}}}'
expect_unknown 'null summary' \
  '{"data":{"repository":{"issue":{"number":3196,"issueDependenciesSummary":null}}}}'
expect_unknown 'wrong-shaped open count' \
  '{"data":{"repository":{"issue":{"number":3196,"issueDependenciesSummary":{"blockedBy":"2","totalBlockedBy":3}}}}}'
expect_unknown 'open count exceeds total' \
  '{"data":{"repository":{"issue":{"number":3196,"issueDependenciesSummary":{"blockedBy":2,"totalBlockedBy":1}}}}}'

# shellcheck disable=SC2016 # GraphQL variables are literal, not shell expansions.
GRAPHQL_QUERY='query($owner:String!,$name:String!,$number:Int!){repository(owner:$owner,name:$name){issue(number:$number){number issueDependenciesSummary{blockedBy totalBlockedBy} subIssuesSummary{total completed} labels(first:100){totalCount nodes{name}}}}}'
GH_TELEMETRY=0 "$GUARD" --command \
  "gh api graphql -F owner=devantler-tech -F name=platform -F number=3196 -f query='$GRAPHQL_QUERY' --jq '${JQ_FILTER//<number>/3196}'" \
  >/dev/null || fail 'the prescribed dependency read is not admitted by the forge guard'

GH_TELEMETRY=0 "$GUARD" --command \
  "gh api repos/example/product/actions/runs/789/attempts/2/jobs --paginate --jq '.jobs[]|select(.conclusion as \$c|[\"failure\",\"timed_out\",\"startup_failure\"]|index(\$c))|[.id,.check_run_url]|@tsv'" \
  >/dev/null || fail 'the prescribed paginated attempt-to-job correlation read is not admitted by the forge guard'
GH_TELEMETRY=0 "$GUARD" --command \
  "gh api repos/example/product/actions/jobs/123 --jq '[.steps[]|select(.conclusion as \$c|[\"failure\",\"timed_out\",\"startup_failure\"]|index(\$c))|.name]'" \
  >/dev/null || fail 'the prescribed workflow-job read is not admitted by the forge guard'
GH_TELEMETRY=0 "$GUARD" --command \
  "gh api repos/example/product/check-runs/456/annotations --paginate --jq '.[]|select(.annotation_level==\"failure\")|[.annotation_level,.path,.message]|@tsv'" \
  >/dev/null || fail 'the prescribed paginated annotation read is not admitted by the forge guard'

# Pentad field (b) is the bundled counter's verdict, never an inline count. Pin the prescribed
# invocation and prove the guard admits exactly it — resolved to the installed sibling — while a
# piped form, which would replace the helper's exit status with a filter's, stays denied.
THREAD_COUNTER_FORM='<installed plugin>/scripts/count-unresolved-review-threads.sh --repo OWNER/REPO --pr NUMBER'
grep -Fq "\`$THREAD_COUNTER_FORM\`" "$SURVEYOR" ||
  fail 'pentad field (b) must prescribe the bundled unresolved-thread counter in its flag form'
# A quoted pattern containing `/` is mis-split by bash 3.2 (macOS), so hold it in a variable.
INSTALLED_SCRIPTS='<installed plugin>/scripts'
THREAD_COUNTER_COMMAND=${THREAD_COUNTER_FORM/"$INSTALLED_SCRIPTS"/$HERE}
THREAD_COUNTER_COMMAND=${THREAD_COUNTER_COMMAND/OWNER\/REPO/example/product}
THREAD_COUNTER_COMMAND=${THREAD_COUNTER_COMMAND/NUMBER/7}
GH_TELEMETRY=0 "$GUARD" --command "$THREAD_COUNTER_COMMAND" >/dev/null ||
  fail 'the prescribed unresolved-thread counter is not admitted by the forge guard'
if GH_TELEMETRY=0 "$GUARD" --command "$THREAD_COUNTER_COMMAND | cat" >/dev/null; then
  fail 'the unresolved-thread counter was admitted inside a pipeline'
fi

ISSUE_AGGREGATION_COMMAND=$(grep -F \
  'gh api graphql --paginate --slurp -f owner=<owner> -f name=<repo>' \
  "$SURVEYOR" || true)
[ -n "$ISSUE_AGGREGATION_COMMAND" ] ||
  fail 'could not extract the prescribed issue aggregation command'
grep -Fq " | jq -ce '" <<<"$ISSUE_AGGREGATION_COMMAND" ||
  fail 'the paginated slurp must be reduced by exit-status-enforcing jq, not unsupported gh --jq'
ISSUE_AGGREGATION_FILTER=$(printf '%s\n' "$ISSUE_AGGREGATION_COMMAND" |
  sed "s/^.* | jq -ce '\(.*\)'$/\1/")
[ -n "$ISSUE_AGGREGATION_FILTER" ] ||
  fail 'could not extract the prescribed issue aggregation jq filter'

ISSUE_PAGES='[{"data":{"repository":{"issues":{"totalCount":4,"nodes":[{"number":1,"issueType":{"name":"Bug"}},{"number":2,"issueType":null}],"pageInfo":{"hasNextPage":true,"endCursor":"first"}}}}},{"data":{"repository":{"issues":{"totalCount":4,"nodes":[{"number":3,"issueType":{"name":"Task"}},{"number":4,"issueType":{"name":"untyped"}}],"pageInfo":{"hasNextPage":false,"endCursor":"last"}}}}}]'
ISSUE_SUMMARY=$(jq -c "$ISSUE_AGGREGATION_FILTER" <<<"$ISSUE_PAGES") ||
  fail 'the prescribed issue aggregation rejected valid issue rows'
[ "$ISSUE_SUMMARY" = '{"total":4,"types":[{"type":null,"count":1},{"type":"Bug","count":1},{"type":"Task","count":1},{"type":"untyped","count":1}]}' ] ||
  fail "the prescribed issue aggregation returned the wrong summary: $ISSUE_SUMMARY"
if (
  set +o pipefail
  { false; } | jq -ce "$ISSUE_AGGREGATION_FILTER" >/dev/null 2>&1
); then
  fail 'an upstream failure with no response pages was masked as a successful empty summary'
fi
if jq -c "$ISSUE_AGGREGATION_FILTER" \
  <<<'[{"data":{"repository":{"issues":{"totalCount":1,"nodes":[{"number":0,"issueType":{"name":"Bug"}}]}}}}]' >/dev/null 2>&1; then
  fail 'the prescribed issue aggregation accepted a malformed issue row'
fi
if jq -c "$ISSUE_AGGREGATION_FILTER" \
  <<<'[{"data":{"repository":{"issues":{"totalCount":2,"nodes":[{"number":1,"issueType":{"name":"Bug"}}]}}}}]' >/dev/null 2>&1; then
  fail 'the prescribed issue aggregation accepted a capped or partial issue census'
fi
# An absent issueType key reads as null in jq, so without a has() check a malformed row would be
# counted as untyped instead of failing closed.
if jq -c "$ISSUE_AGGREGATION_FILTER" \
  <<<'[{"data":{"repository":{"issues":{"totalCount":1,"nodes":[{"number":1}]}}}}]' >/dev/null 2>&1; then
  fail 'the prescribed issue aggregation counted a row with no issueType key as untyped'
fi
if jq -c "$ISSUE_AGGREGATION_FILTER" \
  <<<'[{"data":{"repository":{"issues":{"totalCount":1,"nodes":[{"number":1,"issueType":"Bug"}]}}}}]' >/dev/null 2>&1; then
  fail 'the prescribed issue aggregation accepted an issueType that is not an object'
fi
if jq -c "$ISSUE_AGGREGATION_FILTER" \
  <<<'[{"data":{"repository":{"issues":{"totalCount":1,"nodes":[7]}}}}]' >/dev/null 2>&1; then
  fail 'the prescribed issue aggregation accepted an issue row that is not an object'
fi

GUARDED_ISSUE_AGGREGATION=${ISSUE_AGGREGATION_COMMAND/'<owner>'/example}
GUARDED_ISSUE_AGGREGATION=${GUARDED_ISSUE_AGGREGATION/'<repo>'/product}
GH_TELEMETRY=0 "$GUARD" --command "$GUARDED_ISSUE_AGGREGATION" >/dev/null ||
  fail 'the prescribed issue aggregation is not admitted by the forge guard'

AWK_DENIAL=$(GH_TELEMETRY=0 "$GUARD" --command \
  "gh issue list --repo example/product --state open --limit 1000 --json number,issueType --jq '.[]|[.number,(.issueType.name // \"untyped\")]|@tsv' | awk -F'\\t' '{count[\$2]++} END{for(type in count) print type,count[type]}'" || true)
[ "$AWK_DENIAL" = "deny: 'awk' is not on the read-only allowlist" ] ||
  fail "the observed awk aggregation did not fail for the intended guard reason: $AWK_DENIAL"

DIGEST_RULES=$(sed -n '/^### Digest rules$/,$p' "$SURVEYOR" | tr '\n' ' ' | tr -s '[:space:]' ' ')
[ -n "$DIGEST_RULES" ] || fail 'could not extract the digest rules section'
# shellcheck disable=SC2016 # Backticks are literal Markdown contract text.
for identifier_fragment in \
  '**Copy identifiers from what you read; never construct them.**' \
  'reproduced from the `headRefName` or `headRefOid` you read for that PR' \
  'When you did not read it, write `unknown`.' \
  'Never build a branch name from the consumer'"'"'s naming convention'; do
  grep -Fq "$identifier_fragment" <<<"$DIGEST_RULES" ||
    fail "digest rules must forbid constructed identifiers: $identifier_fragment"
done

# An inline review comment carries no disclosure of its own — a review round puts it on the review
# body — so classifying it by its own body reads the engineer's self-review as maintainer direction
# (devantler-tech/monorepo#2835). Pin parent-review attribution and its one-way asymmetry inside 3f.
MAINTAINER_COMMENTS=$(sed -n \
  '/^### 3f\. Candidate maintainer comments/,/^### 4\. CI red on the default branch/p' \
  "$SURVEYOR" | tr '\n' ' ' | tr -s '[:space:]' ' ')
[ -n "$MAINTAINER_COMMENTS" ] || fail 'could not extract the candidate maintainer comments step'
# shellcheck disable=SC2016 # Backticks are literal Markdown contract text.
for parent_review_fragment in \
  'Pull comments, review-thread replies, and the reviews those replies belong to.' \
  '**An inline review comment is attributed by its parent review, not by its own body.**' \
  'names its parent in `pull_request_review_id`' \
  'when that review is by the same login and its body carries the structural disclosure prefix' \
  'Only a top-level comment inherits it: a reply (`in_reply_to_id` set) is judged by its own body' \
  'An absent or undisclosed parent review leaves the comment to the other checks in this list' \
  'this can only move a comment from maintainer to agent, never the reverse.'; do
  grep -Fq "$parent_review_fragment" <<<"$MAINTAINER_COMMENTS" ||
    fail "candidate maintainer comments must attribute inline comments by their parent review: $parent_review_fragment"
done

# A measurement issue is filed before its window opens, so a createdAt-sourced date reports every
# one as overdue (devantler-tech/agent-plugins#260). Pin the body as the only source inside step 5.
ADVANCE_SIGNALS=$(sed -n \
  '/^### 5\. Triage, stale, and advance signals/,/^### 6\. Reconcile the repo set/p' \
  "$SURVEYOR" | tr '\n' ' ' | tr -s '[:space:]' ' ')
[ -n "$ADVANCE_SIGNALS" ] || fail 'could not extract the triage and advance signals step'
# shellcheck disable=SC2016 # Backticks are literal Markdown contract text.
for measurement_fragment in \
  'Read that date **only from the measurement condition the issue body states**, never from `createdAt`' \
  'is `measurement=unresolved`, never past due' \
  'An issue whose delivery work is still open is not awaiting measurement at all.' \
  '**fetch the body of each issue you are about to nominate**' \
  'a candidate whose body read fails is a candidate-scoped `QUERY-UNKNOWN`, never a nomination' \
  'unresolved-measurement row, do not nominate the issue'; do
  grep -Fq "$measurement_fragment" <<<"$ADVANCE_SIGNALS" ||
    fail "measurement issues must be dated from their body, never createdAt: $measurement_fragment"
done

# The unresolved state needs an exact digest row, or each surveyor invents its own shape.
grep -Fq -- '— measurement=unresolved, condition="<body condition, ≤80 chars>" → candidate-scoped unknown; not nominated; full-survey freshness cursor unchanged' "$SURVEYOR" ||
  fail 'the digest must define an exact row for an unresolved measurement'

GH_TELEMETRY=0 "$GUARD" --command 'gh issue view 3196 --repo devantler-tech/platform --json body' >/dev/null ||
  fail 'the prescribed measurement-body read is not admitted by the forge guard'

printf 'portfolio-surveyor agent contract: PASS\n'
