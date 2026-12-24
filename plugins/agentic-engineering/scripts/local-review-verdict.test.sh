#!/usr/bin/env bash
# Contract tests for local-review-verdict.sh.
#
# Each accepted case posts what local-review-payload.sh writes. Each rejected case changes one thing
# in an accepted review.
# shellcheck disable=SC2016 # jq filters and shell metacharacters are data here
set -euo pipefail

HERE=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck source=plugins/agentic-engineering/scripts/local-review-test.shlib
source "$HERE/local-review-test.shlib"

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
changed 'a tab in a reason' 'NONE missing-service:Two' reviews.json '.[0].body |= sub("no answer"; "no\tanswer")'
changed 'a longer service name' 'NONE missing-service:Two' reviews.json '.[0].body |= sub("- Two:"; "- Two Plus:")'
changed 'no verdict' 'NONE no-verdict' reviews.json '.[0].body |= sub("Verdict: .*"; "")'
changed 'two verdicts' 'NONE no-verdict' reviews.json '.[0].body |= . + "\nVerdict: 1 finding (P0: 1, P1: 0)"'
changed 'a verdict with extra text' 'NONE no-verdict' nit-reviews.json '.[0].body |= . + " or so"'
changed 'a count without P0 and P1' 'NONE no-verdict' nit-reviews.json '.[0].body |= sub(" \\(P0.*"; "")'
changed 'a second verdict behind a tab' 'NONE changed-text' reviews.json '.[0].body |= . + "\nVerdict:\t1 finding (P0: 1, P1: 0)"'
changed 'a second verdict in bold' 'NONE changed-text' reviews.json '.[0].body |= . + "\n**Verdict:** 1 finding (P0: 1, P1: 0)"'
changed 'a finding only in the text' 'NONE changed-text' reviews.json '.[0].body |= sub("\nVerdict"; "\nP0: deletes user data\n\nVerdict")'
changed 'a changed heading' 'NONE changed-text' reviews.json '.[0].body |= sub("Service One and Two unavailable"; "all fine")'
changed 'a wrong total' 'NONE no-verdict' nit-reviews.json '.[0].body |= sub("Verdict: .*"; "Verdict: 1 finding (P0: 1, P1: 1)")'
changed 'space at the end' "GREEN self@$HEAD" reviews.json '.[0].body |= . + "\n"'
for heading in '##  Self-review (fallback' '##\tSelf-review (fallback' '### Self-review' '## self review' '**Self-review**' \
  '## Cross lane review'; do
  changed "a newer review with the heading $heading" 'NONE changed-text' reviews.json \
    '. + [(.[0] | .submitted_at = "2026-01-01T11:00:00Z" | .body |= sub("## Self-review \\(fallback"; "'"$heading"'"))]'
done
changed 'a changed heading above a finding' 'NONE changed-text' found-reviews.json \
  '.[0].body |= sub("Service One and Two unavailable"; "all fine")'
changed 'a cross-lane review in a session with a person' 'NONE changed-text' lanes-reviews.json \
  '.[0].body |= (sub("agent\n"; "agent (with a person)\n") + "\n\nMade in a session")' --author-lane red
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
page reviews.json 1 false "$HEAD" | jq 'del(.data.repository.pullRequest.reviews.nodes[].author.__typename)' >read.json
stdin_judge 'a read that does not say whether an app wrote it' 2 '' read.json
page reviews.json 1 false "$HEAD" | jq '.data.repository.pullRequest.reviews.nodes[].author = null' >read.json
stdin_judge 'a deleted account' 1 'NONE no-self-review' read.json
# GraphQL names an app without the "[bot]" that the settings and the REST API use.
jq '.reviewAccount = "example-agent[bot]"' settings.json >app.json
page reviews.json 1 false "$HEAD" | jq '.data.repository.pullRequest.reviews.nodes[].author.__typename = "Bot"' >read.json
stdin_judge 'an app is not the person with the same name' 1 'NONE no-self-review' read.json
ok 'an app that posts its own review' test "$(LOCAL_REVIEW_SETTINGS=app.json \
  bash "$HERE/local-review-verdict.sh" --input - <read.json)" = "GREEN self@$HEAD"

# --- Input that cannot be judged is never an answer ----------------------------------------------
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


finish
