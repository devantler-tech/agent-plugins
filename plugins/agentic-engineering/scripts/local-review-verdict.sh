#!/usr/bin/env bash
# Decide whether an agent's own posted review counts for one exact commit.
#
#   local-review-verdict.sh --settings FILE --head SHA [--input FILE|-] [--author-lane LANE]
#   local-review-verdict.sh --input -
#
# When no review service can review a pull request, an agent may post the review itself with
# local-review-payload.sh. A look at the pull request does not settle whether such a review
# counts: an old commit, a missing line or an empty review all look alike. This helper checks it.
#
#   --settings     the consumer's settings; local-review.lib.sh describes the file. Without the
#                  flag, LOCAL_REVIEW_SETTINGS names it.
#   --head         the full 40-character commit the pull request is at now
#   --input        the output of `gh api --paginate repos/OWNER/REPO/pulls/NUMBER/reviews`
#   --author-lane  the agent lane that wrote the pull request, read from its commits and never
#                  from the review. A review by another lane counts only when this agrees.
#
# Without --head, stdin is the output of this read, and the commit comes from the read itself.
# forge-readonly-guard.sh admits a consumer's own classifier only as `--input -`.
#   gh api graphql --paginate -F number=NUMBER -f query='query($number:Int!,$endCursor:String){
#     repository(owner:"OWNER",name:"REPO"){pullRequest(number:$number){headRefOid
#     reviews(first:100,after:$endCursor){totalCount nodes{author{__typename login} state body
#     submittedAt commit{oid}} pageInfo{hasNextPage endCursor}}}}}'
#
# The caller checks who wrote the pull request: this helper cannot see it, and an agent's own
# review never replaces a review of somebody else's contribution. Two more things are not judged
# here: inline comments, whose open threads must be resolved as usual, and reviews that approve or
# request changes, because a local review only comments.
#
# Stdout: exactly one line about the newest local review at that commit.
#   GREEN self@SHA   it is complete and has no P0 or P1 finding
#   FINDINGS N       it has N P0 or P1 findings
#   NONE REASON      nothing counts: no-self-review, no-disclosure, reviewed-commit-mismatch,
#                    missing-service:NAME, missing-lane:ROLE, same-lane, unverified-author-lane,
#                    author-lane-mismatch, no-verdict, or changed-text when any other
#                    part differs from what local-review-payload.sh writes
#
# Exit status: 0 GREEN; 1 FINDINGS or NONE; 2 wrong use, settings or input, and nothing judged.
set -euo pipefail

HERE=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)

die() {
  printf 'local-review-verdict: %s\n' "$1" >&2
  exit 2
}

usage() {
  sed -n '4,5p' "${BASH_SOURCE[0]}" >&2
  exit 2
}

command -v jq >/dev/null 2>&1 || die 'jq is required'
# shellcheck source=plugins/agentic-engineering/scripts/json-stream.lib.sh
source "$HERE/json-stream.lib.sh" || die 'json-stream.lib.sh is missing'
# shellcheck source=plugins/agentic-engineering/scripts/local-review.lib.sh
source "$HERE/local-review.lib.sh" || die 'local-review.lib.sh is missing'

settings_file=${LOCAL_REVIEW_SETTINGS:-}
head=''
input='-'
author_lane=''

while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] || usage
  case "$1" in
  --settings) settings_file=$2 ;;
  --head) head=$2 ;;
  --input) input=$2 ;;
  --author-lane) author_lane=$2 ;;
  *) usage ;;
  esac
  shift 2
done

[ -n "$settings_file" ] || die 'no settings: pass --settings or set LOCAL_REVIEW_SETTINGS'
settings=$(local_review_settings "$settings_file") || die "the settings in $settings_file are missing or invalid"

if [ "$input" = '-' ]; then
  raw=$(json_stream_retain_raw) || die 'stdin is empty or not valid text'
else
  [ -n "$head" ] || die 'a file needs --head'
  if [ ! -f "$input" ] || [ ! -r "$input" ]; then die "cannot read $input"; fi
  raw=$(json_stream_retain_raw <"$input") || die "$input is empty or not valid text"
fi
printf '%s\n' "$raw" | json_stream_unique || die 'the input is not unambiguous JSON'

if [ -z "$head" ]; then
  # The pipe hides a failed read. Judge only pages that show they are complete: one commit, one
  # total, as many reviews as that total, and no page after the last. An app needs its __typename,
  # because GraphQL gives it the login of a person.
  # shellcheck disable=SC2016 # jq variables, not shell expansions
  read_result=$(jq -ces '
    map(if type == "object" and .errors == null then .data.repository.pullRequest else error("failed read") end)
    | if length > 0 and all(.[]; (.headRefOid | type == "string")
        and (.reviews | (.totalCount | type == "number") and (.nodes | type == "array")))
        and (map([.headRefOid, .reviews.totalCount]) | unique | length) == 1
        and (map(.reviews.nodes | length) | add) == .[0].reviews.totalCount
        and all(.[].reviews.nodes[].author; . == null or (.__typename | type == "string"))
        and (.[-1].reviews.pageInfo.hasNextPage == false)
      then {head: .[0].headRefOid, reviews: [.[].reviews.nodes[] | {
        user: {login: ((.author.login // "") + (if .author.__typename == "Bot" then "[bot]" else "" end))},
        commit_id: .commit.oid, state, body, submitted_at: .submittedAt}]}
      else error("incomplete read") end' <<<"$raw" 2>/dev/null) || die 'stdin is not a complete read of the reviews'
  head=$(jq -r '.head' <<<"$read_result")
  raw=$(jq -c '.reviews' <<<"$read_result")
fi
[[ "$head" =~ ^[0-9a-f]{40}$ ]] || die '--head must be a full 40-character lowercase commit'
if [ -n "$author_lane" ]; then
  # shellcheck disable=SC2016 # jq variables, not shell expansions
  jq -e --arg lane "$author_lane" '(.writerLanes // []) | index($lane) != null' <<<"$settings" >/dev/null ||
    die '--author-lane must be one of writerLanes in the settings'
fi

# An error object after a page, or a review that is no object, is a failed read and not an answer.
# shellcheck disable=SC2016 # jq variables, not shell expansions
verdict=$(jq -rs --argjson settings "$settings" --arg head "$head" --arg author_lane "$author_lane" "$LOCAL_REVIEW_JQ"'
  # A line that starts with these words, in any Markdown markup, makes it a local review. The newest one
  # decides, so a badly written review never leaves an older one standing.
  def is_local_review: test("(^|\n)[^\\p{L}\n]*(self|cross[^\\p{L}\n]*lane)[^\\p{L}\n]*review"; "i");
  # The value of the one line that starts with $prefix. No such line, or two, is no answer.
  def value($prefix): map(select(startswith($prefix))) | if length == 1 then .[0][($prefix | length):] else "" end;

  if length == 0 or any(.[]; type != "array" or any(.[]; type != "object")) then error("not reviews") else add end
  | map(select(.user.login == $settings.reviewAccount and .commit_id == $head and .state == "COMMENTED")
      | .body = ((.body // "") | gsub("\r\n?"; "\n")) | select(.body | is_local_review))
  | if length == 0 then "NONE no-self-review" else
    (sort_by(.submitted_at) | last.body | sub("\\s+\\z"; "")) as $body
    | ($body | split("\n")) as $lines
    | [$settings.disclosures[] | {text: ., interactive: false},
        ($settings.interactive.suffix as $suffix | select($suffix) | {text: ., interactive: true, suffix: $suffix})]
    | map(select(.text + (.suffix // "") == $lines[0])) | .[0] as $disclosure
    | ($settings.services | map({key: ., value: (. as $name | $lines | value("- \($name): "))}) | from_entries) as $reasons
    | ($settings.services | map(select($reasons[.] | has_text and (breaks_line | not) | not))) as $missing
    | ($lines | map(select(startswith("## Cross-lane"))) | length > 0) as $cross
    | (if $cross then [($lines | value("- Author lane: ")), ($lines | value("- Reviewer lane: "))] else [] end) as $lanes
    | ($lines | value("Verdict: ")) as $verdict
    | (if $verdict == "no P0/P1 findings" then {total: 0, p0: 0, p1: 0} else
        ($verdict | capture("^(?<total>[0-9]{1,6}) findings? \\(P0: (?<p0>[0-9]{1,6}), P1: (?<p1>[0-9]{1,6})\\)\\z") | map_values(tonumber))
        // null end) as $count
    | if $disclosure == null then "NONE no-disclosure"
      elif ($lines | value("Reviewed commit: ")) != $head then "NONE reviewed-commit-mismatch"
      elif $missing != [] then "NONE missing-service:\($missing[0] | gsub(" "; "-"))"
      elif $cross and (($settings.writerLanes // []) | index($lanes[0])) == null then "NONE missing-lane:author"
      elif $cross and (($settings.writerLanes // []) | index($lanes[1])) == null then "NONE missing-lane:reviewer"
      elif $cross and $lanes[0] == $lanes[1] then "NONE same-lane"
      elif $cross and $author_lane == "" then "NONE unverified-author-lane"
      elif $cross and $lanes[0] != $author_lane then "NONE author-lane-mismatch"
      elif $count == null or $count.p0 + $count.p1 > $count.total then "NONE no-verdict"
      elif $cross and $disclosure.interactive then "NONE changed-text"
      elif ($settings | review_body($disclosure.text; $disclosure.interactive; $head; $lanes; $reasons;
          $count.total; $count.p0; $count.p1)) != $body then "NONE changed-text"
      elif $count.p0 + $count.p1 > 0 then "FINDINGS \($count.p0 + $count.p1)"
      else "GREEN self@\($head)" end
    end' <<<"$raw" 2>/dev/null) || die 'the input is not a list of reviews'

printf '%s\n' "$verdict"
case "$verdict" in GREEN\ *) exit 0 ;; *) exit 1 ;; esac
