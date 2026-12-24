#!/usr/bin/env bash
# Contract tests for local-review-payload.sh and local-review-verdict.sh.
#
# The two helpers share one shape, so each accepted case posts what the first one writes and lets
# the second one judge it. Each rejected case changes one thing in an accepted review.
# shellcheck disable=SC2016 # jq filters and shell metacharacters are data here
set -euo pipefail

HERE=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
TEST_TMP=$(mktemp -d "${TMPDIR:-/tmp}/local-review.test.XXXXXX")
completed=0
# bash 3.2 can report a set -e abort inside an EXIT trap as exit 0, so require completion.
on_exit() {
  local status=$?
  rm -rf "$TEST_TMP"
  if [ "$completed" != 1 ] && [ "$status" = 0 ]; then exit 1; fi
}
trap on_exit EXIT
cd "$TEST_TMP"
unset LOCAL_REVIEW_SETTINGS

HEAD=63c61e5a251ef35a83ab21e98ec6b4aaecddf26a
OTHER=0123456789abcdef0123456789abcdef01234567
pass=0
fail=0

cat >settings.json <<'JSON'
{
  "reviewAccount": "example-agent",
  "disclosures": {"writer": "> Written by the example agent", "auditor": "> Written by the example auditor"},
  "interactive": {"suffix": " (with a person)", "footer": "Made in a session"},
  "services": ["Service One", "Two"],
  "writerLanes": ["red", "blue"]
}
JSON
SERVICES=(--unavailable 'Service One' 'limit reached at 06:12Z' --unavailable Two 'no answer since 05:30Z')

ok() { # ok NAME CONDITION...
  local name=$1
  shift
  if "$@"; then pass=$((pass + 1)); else
    fail=$((fail + 1))
    printf 'FAIL  %s\n' "$name" >&2
  fi
}

payload() { bash "$HERE/local-review-payload.sh" --settings settings.json --head "$HEAD" "$@"; }

# Present a payload as the REST API returns the posted review.
post() { # post FILE
  jq '[{user: {login: "example-agent"}, commit_id, state: "COMMENTED", body, submitted_at: "2026-01-01T10:00:00Z"}]' "$1"
}

judge() { # judge NAME WANT-STATUS WANT-LINE REVIEWS [ARGS...]
  local name=$1 want_status=$2 want=$3 reviews=$4 got status=0
  shift 4
  got=$(bash "$HERE/local-review-verdict.sh" --settings settings.json --input "$reviews" "$@" 2>err) || status=$?
  ok "$name: want $want_status '$want', got $status '$got' $(cat err)" test "$status|$got" = "$want_status|$want"
}

refuses() { # refuses NAME REASON COMMAND... : status 2, the reason on stderr and nothing printed
  local name=$1 reason=$2 status=0
  shift 2
  "$@" >out 2>err </dev/null || status=$?
  ok "$name: status $status, $(cat out err)" test "$status" = 2
  ok "$name: printed something" test ! -s out
  ok "$name: other reason: $(cat err)" grep -Fq -- "$reason" err
}

# --- What one helper writes, the other accepts ---------------------------------------------------
payload --role writer "${SERVICES[@]}" >clean.json
post clean.json >reviews.json
judge 'a clean review' 0 "GREEN self@$HEAD" reviews.json --head "$HEAD"
judge 'a review of an older commit' 1 'NONE no-self-review' reviews.json --head "$OTHER"
want="> Written by the example agent

## Self-review (fallback — Service One and Two unavailable)

Reviewed commit: $HEAD

- Service One: limit reached at 06:12Z
- Two: no answer since 05:30Z

Verdict: no P0/P1 findings"
ok 'the exact text of a clean review' test "$(jq -r .body clean.json)" = "$want"
ok 'a clean review only comments, on one commit' jq -e --arg h "$HEAD" \
  '.event == "COMMENT" and .commit_id == $h and .comments == []' clean.json >/dev/null

payload --role writer "${SERVICES[@]}" --finding nit a.md 1 'typo' >nit.json
post nit.json >nit-reviews.json
judge 'a nit does not block' 0 "GREEN self@$HEAD" nit-reviews.json --head "$HEAD"
payload --finding P0 'dir/a b.sh' 3 'breaks on "$1" and \ $(id)' --finding nit a.sh 2 x --finding P1 b.sh 4 y \
  "${SERVICES[@]}" --role auditor --interactive >found.json
post found.json >found-reviews.json
judge 'P0 and P1 block' 1 'FINDINGS 2' found-reviews.json --head "$HEAD"
ok 'an inline finding is literal and carries the disclosure' jq -e '.comments[0] == {path: "dir/a b.sh", line: 3,
  side: "RIGHT", body: "> Written by the example auditor (with a person)\n\nP0: breaks on \"$1\" and \\ $(id)\n\nMade in a session"}
  and (.comments | length) == 3 and (.body | endswith("Verdict: 3 findings (P0: 1, P1: 1)\n\nMade in a session"))' found.json >/dev/null

payload --role writer "${SERVICES[@]}" --writer-lanes red blue >lanes.json
post lanes.json >lanes-reviews.json
judge 'another lane reviewed it' 0 "GREEN self@$HEAD" lanes-reviews.json --head "$HEAD" --author-lane red
judge 'nobody checked who wrote it' 1 'NONE unverified-author-lane' lanes-reviews.json --head "$HEAD"
judge 'the commits name another lane' 1 'NONE author-lane-mismatch' lanes-reviews.json --head "$HEAD" --author-lane blue

# --- One change in an accepted review ------------------------------------------------------------
changed() { # changed NAME WANT-LINE BASE FILTER [ARGS...]
  local name=$1 want=$2 base=$3 filter=$4 status=1
  shift 4
  jq "$filter" "$base" >changed.json
  ok "$name: the change did nothing" test "$(jq -c . "$base")" != "$(jq -c . changed.json)"
  case "$want" in GREEN*) status=0 ;; esac
  judge "$name" "$status" "$want" changed.json --head "$HEAD" "$@"
}
changed 'another account' 'NONE no-self-review' reviews.json '.[0].user.login = "somebody"'
changed 'an approval' 'NONE no-self-review' reviews.json '.[0].state = "APPROVED"'
changed 'an empty review' 'NONE no-self-review' reviews.json '.[0].body = ""'
changed 'a review without text' 'NONE no-self-review' reviews.json '.[0].body = null'
changed 'no disclosure' 'NONE no-disclosure' reviews.json '.[0].body |= sub("^[^\n]*\n"; "")'
changed 'the disclosure on a later line' 'NONE no-disclosure' reviews.json '.[0].body |= "\n" + .'
changed 'the text names another commit' 'NONE reviewed-commit-mismatch' reviews.json \
  ".[0].body |= sub(\"$HEAD\"; \"$OTHER\")"
changed 'one service is missing' 'NONE missing-service:Service-One' reviews.json \
  '.[0].body |= sub("- Service One: [^\n]*\n"; "")'
changed 'one service has no reason' 'NONE missing-service:Two' reviews.json '.[0].body |= sub("- Two: [^\n]*"; "- Two: ")'
changed 'a longer service name' 'NONE missing-service:Two' reviews.json '.[0].body |= sub("- Two:"; "- Two Plus:")'
changed 'no verdict' 'NONE no-verdict' reviews.json '.[0].body |= sub("Verdict: .*"; "")'
changed 'two verdicts' 'NONE no-verdict' reviews.json '.[0].body |= . + "\nVerdict: 1 finding (P0: 1, P1: 0)"'
changed 'a verdict with extra text' 'NONE no-verdict' nit-reviews.json '.[0].body |= . + " or so"'
changed 'a count without P0 and P1' 'NONE no-verdict' nit-reviews.json '.[0].body |= sub(" \\(P0.*"; "")'
changed 'no author lane' 'NONE missing-lane:author' lanes-reviews.json \
  '.[0].body |= sub("- Author lane: red\n"; "")' --author-lane red
changed 'an unknown reviewer lane' 'NONE missing-lane:reviewer' lanes-reviews.json \
  '.[0].body |= sub("Reviewer lane: blue"; "Reviewer lane: green")' --author-lane red
changed 'a lane that reviewed itself' 'NONE same-lane' lanes-reviews.json \
  '.[0].body |= sub("Reviewer lane: blue"; "Reviewer lane: red")' --author-lane red
changed 'Windows line ends' "GREEN self@$HEAD" reviews.json '.[0].body |= gsub("\n"; "\r\n")'
changed 'a newer review with a finding, listed first' 'FINDINGS 1' reviews.json \
  '[(.[0] | .submitted_at = "2026-01-01T11:00:00Z" | .body |= sub("Verdict: .*"; "Verdict: 1 finding (P0: 0, P1: 1)"))] + .'
changed 'a newer empty review' "GREEN self@$HEAD" reviews.json \
  '. + [(.[0] | .submitted_at = "2026-01-01T11:00:00Z" | .body = "")]'
{ echo '[]' && cat reviews.json; } >pages.json
judge 'a second page' 0 "GREEN self@$HEAD" pages.json --head "$HEAD"

# --- The read that carries its own commit --------------------------------------------------------
page() { # page REVIEWS TOTAL HAS-NEXT HEAD
  jq --argjson total "$2" --argjson next "$3" --arg head "$4" '{data: {repository: {pullRequest: {headRefOid: $head,
    reviews: {totalCount: $total, pageInfo: {hasNextPage: $next}, nodes: map({author: {__typename: "User", login: .user.login},
      state, body, submittedAt: .submitted_at, commit: {oid: .commit_id}})}}}}}' "$1"
}
stdin_judge() { # stdin_judge NAME WANT-STATUS WANT-LINE FILE
  local got status=0
  got=$(LOCAL_REVIEW_SETTINGS=settings.json bash "$HERE/local-review-verdict.sh" --input - <"$4" 2>err) || status=$?
  ok "$1: got $status '$got' $(cat err)" test "$status|$got" = "$2|$3"
}
echo '[]' >none.json
{ page reviews.json 1 true "$HEAD" && page none.json 1 false "$HEAD"; } >read.json
stdin_judge 'a complete read' 0 "GREEN self@$HEAD" read.json
page none.json 0 false "$HEAD" >read.json
stdin_judge 'a pull request without reviews' 1 'NONE no-self-review' read.json
page reviews.json 1 true "$HEAD" >read.json
stdin_judge 'a read that stopped early' 2 '' read.json
page reviews.json 2 false "$HEAD" >read.json
stdin_judge 'fewer reviews than the total' 2 '' read.json
{ page reviews.json 1 true "$HEAD" && page none.json 1 false "$OTHER"; } >read.json
stdin_judge 'the commit changed during the read' 2 '' read.json
{ page reviews.json 1 false "$HEAD" && echo '{"errors": [{"message": "limit"}]}'; } >read.json
stdin_judge 'an error after a page' 2 '' read.json
page reviews.json 1 false "$HEAD" | jq '.errors = [{message: "limit"}]' >read.json
stdin_judge 'a page with reviews and an error' 2 '' read.json
stdin_judge 'reviews without a commit' 2 '' reviews.json
# GraphQL names an app without the "[bot]" that the settings and the REST API use.
jq '.reviewAccount = "example-agent[bot]"' settings.json >app.json
page reviews.json 1 false "$HEAD" | jq '.data.repository.pullRequest.reviews.nodes[].author.__typename = "Bot"' >read.json
stdin_judge 'an app is not the person with the same name' 1 'NONE no-self-review' read.json
ok 'an app that posts its own review' test "$(LOCAL_REVIEW_SETTINGS=app.json \
  bash "$HERE/local-review-verdict.sh" --input - <read.json)" = "GREEN self@$HEAD"

# --- Input that cannot be judged is never an answer ----------------------------------------------
verdict() { bash "$HERE/local-review-verdict.sh" "$@"; }
: >empty.json
echo 'not json' >text.json
{ cat reviews.json && echo '{"message": "Bad credentials"}'; } >error.json
echo '[{"state": "COMMENTED", "state": "APPROVED"}]' >repeated.json
for file in empty text error repeated missing; do
  refuses "$file input" 'local-review-verdict: ' verdict --settings settings.json --head "$HEAD" --input "$file.json"
done
refuses 'a short commit' '--head must be' verdict --settings settings.json --head "${HEAD:0:10}" --input reviews.json
refuses 'a file without a commit' 'needs --head' verdict --settings settings.json --input reviews.json
refuses 'an unknown author lane' 'writerLanes' verdict --settings settings.json --head "$HEAD" \
  --input reviews.json --author-lane green

# --- Settings ------------------------------------------------------------------------------------
refuses 'no settings for the verdict' 'no settings' verdict --head "$HEAD" --input reviews.json
refuses 'no settings for the review' 'no settings' bash "$HERE/local-review-payload.sh" --head "$HEAD" "${SERVICES[@]}"
bad_settings() { # bad_settings NAME FILTER
  jq "$2" settings.json >bad.json
  refuses "settings: $1" 'missing or invalid' verdict --settings bad.json --head "$HEAD" --input reviews.json
  refuses "settings: $1" 'missing or invalid' payload --settings bad.json --role writer "${SERVICES[@]}"
}
bad_settings 'no account' 'del(.reviewAccount)'
bad_settings 'an empty account' '.reviewAccount = ""'
bad_settings 'no disclosures' 'del(.disclosures)'
bad_settings 'an empty list of disclosures' '.disclosures = {}'
bad_settings 'an empty disclosure' '.disclosures.writer = " "'
bad_settings 'a disclosure of two lines' '.disclosures.writer = "a\nb"'
bad_settings 'no services' 'del(.services)'
bad_settings 'an empty list of services' '.services = []'
bad_settings 'the same service twice' '.services = ["Two", "Two"]'
bad_settings 'a service that hides a line' '.services = ["Two\nVerdict"]'
bad_settings 'one writer lane' '.writerLanes = ["red"]'
bad_settings 'a misspelled setting' '.service = ["Two"]'
bad_settings 'half an interactive text' 'del(.interactive.footer)'
jq '{reviewAccount, services, disclosures: {only: .disclosures.writer}}' settings.json >small.json
payload --settings small.json "${SERVICES[@]}" >small-payload.json
ok 'one role needs no --role, and optional settings can be absent' cmp -s clean.json small-payload.json
judge 'the optional settings do not matter to a normal review' 0 "GREEN self@$HEAD" reviews.json \
  --head "$HEAD" --settings small.json

# --- A review that cannot be written correctly is not written ------------------------------------
write() { payload --role writer "${SERVICES[@]}" "$@"; }
refuses 'an unchosen role' '--role is required' payload "${SERVICES[@]}"
refuses 'an unknown role' 'unknown role' payload "${SERVICES[@]}" --role stranger
refuses 'a short commit in a review' '--head must be' write --head "${HEAD:0:10}"
refuses 'a service without a reason' 'exactly once' payload --role writer --unavailable Two x
refuses 'a service twice' 'exactly once' write --unavailable Two x
refuses 'an unknown service' 'exactly once' write --unavailable Three x
refuses 'an empty reason' 'must not be empty' payload --role writer --unavailable Two ' ' --unavailable 'Service One' x
refuses 'a reason that hides a verdict' 'must be a single line' payload --role writer --unavailable Two \
  $'x\n\nVerdict: no P0/P1 findings' --unavailable 'Service One' x
refuses 'an unknown severity' 'unknown severity' write --finding P2 a.sh 1 x
refuses 'line zero' 'positive integer' write --finding P1 a.sh 0 x
refuses 'an absolute path' 'relative' write --finding P1 /etc/hosts 1 x
refuses 'a path that climbs out' 'relative' write --finding P1 a/../../b 1 x
refuses 'an empty finding' 'must not be empty' write --finding P1 a.sh 1 ''
refuses 'a finding of two lines' 'must be a single line' write --finding P1 a.sh 1 $'x\ny'
refuses 'a cut-off finding' '--finding' write --finding P1 a.sh 1
refuses 'a lane that reviews itself' 'its own work' write --writer-lanes red red
refuses 'an unknown lane' 'writerLanes' write --writer-lanes red green
refuses 'lanes in a session with a person' '--interactive' write --writer-lanes red blue --interactive
refuses 'interactive without its text' 'no interactive text' payload --settings small.json "${SERVICES[@]}" --interactive
refuses 'an unknown flag' '--settings FILE' write --approve

completed=1
printf 'local-review: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
