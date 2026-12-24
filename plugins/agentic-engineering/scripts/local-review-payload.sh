#!/usr/bin/env bash
# Build the review an agent posts itself when no review service can review a pull request.
#
#   local-review-payload.sh --settings FILE --head SHA --unavailable SERVICE TEXT...
#                           [--finding P0|P1|nit PATH LINE TEXT]... [--role NAME]
#                           [--interactive] [--writer-lanes AUTHOR REVIEWER]
#
# local-review-verdict.sh accepts such a review in one exact shape. This helper writes that
# shape, so nobody writes it by hand and finds out after posting that it does not count.
#
#   --settings      the consumer's settings; local-review.lib.sh describes the file. Without the
#                   flag, LOCAL_REVIEW_SETTINGS names it.
#   --head          the full 40-character commit that was reviewed
#   --unavailable   what failed for one review service, and when; required once per service in
#                   the settings
#   --finding       one inline finding, on a line of the new version of the file. P0 and P1 block,
#                   a nit does not.
#   --role          which disclosure from the settings to use; needed when there are several
#   --interactive   written in a session with a person: adds the interactive text of the settings
#   --writer-lanes  one agent lane reviewed a pull request that another lane wrote
#
# Every text is one line, so no input can add a second verdict line.
#
# Stdout: the body for `gh api --method POST repos/OWNER/REPO/pulls/NUMBER/reviews --input FILE`.
# This helper posts nothing, and it does not decide whether a local review is allowed.
#
# Exit status: 0 printed; 2 wrong use or settings, and nothing printed.
set -euo pipefail

HERE=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)

die() {
  printf 'local-review-payload: %s\n' "$1" >&2
  exit 2
}

usage() {
  sed -n '4,6p' "${BASH_SOURCE[0]}" >&2
  exit 2
}

command -v jq >/dev/null 2>&1 || die 'jq is required'
# shellcheck source=plugins/agentic-engineering/scripts/json-stream.lib.sh
source "$HERE/json-stream.lib.sh" || die 'json-stream.lib.sh is missing'
# shellcheck source=plugins/agentic-engineering/scripts/local-review.lib.sh
source "$HERE/local-review.lib.sh" || die 'local-review.lib.sh is missing'

settings_file=${LOCAL_REVIEW_SETTINGS:-}
head=''
role=''
interactive=false
lanes='[]'
unavailable='[]'
findings='[]'

while [ "$#" -gt 0 ]; do
  case "$1" in
  --settings | --head | --role)
    [ "$#" -ge 2 ] || usage
    case "$1" in
    --settings) settings_file=$2 ;;
    --head) head=$2 ;;
    --role) role=$2 ;;
    esac
    shift 2
    ;;
  --interactive)
    interactive=true
    shift
    ;;
  --writer-lanes)
    [ "$#" -ge 3 ] || usage
    lanes=$(jq -cn '$ARGS.positional' --args -- "$2" "$3")
    shift 3
    ;;
  --unavailable)
    [ "$#" -ge 3 ] || usage
    unavailable=$(jq -cn --argjson all "$unavailable" '$all + [$ARGS.positional]' --args -- "$2" "$3")
    shift 3
    ;;
  --finding)
    [ "$#" -ge 5 ] || usage
    findings=$(jq -cn --argjson all "$findings" '$all + [$ARGS.positional]' --args -- "$2" "$3" "$4" "$5")
    shift 5
    ;;
  *) usage ;;
  esac
done

[ -n "$settings_file" ] || die 'no settings: pass --settings or set LOCAL_REVIEW_SETTINGS'
settings=$(local_review_settings "$settings_file") || die "the settings in $settings_file are missing or invalid"
[[ "$head" =~ ^[0-9a-f]{40}$ ]] || die '--head must be a full 40-character lowercase commit'

# Prints the review, or one line that starts with "refused: ".
# shellcheck disable=SC2016 # jq variables, not shell expansions
result=$(jq -cn --argjson settings "$settings" --arg head "$head" --arg role "$role" \
  --argjson interactive "$interactive" --argjson lanes "$lanes" \
  --argjson unavailable "$unavailable" --argjson findings "$findings" '
  def refuse($why): "refused: \($why)" | halt_error(3);
  def line($what):
    if test("[\\x00-\\x1f\\x7f\\x{85}\\x{2028}\\x{2029}]") then refuse("\($what) must be a single line")
    elif test("[^[:space:]]") then . else refuse("\($what) must not be empty") end;
  def service_list: if length == 1 then .[0] else (.[:-1] | join(", ")) + " and " + .[-1] end;

  ($settings.disclosures | keys_unsorted) as $roles
  | (if $role != "" then $role elif ($roles | length) == 1 then $roles[0]
     else refuse("--role is required, one of: \($roles | join(", "))") end) as $chosen
  | ($settings.disclosures[$chosen] // refuse("unknown role: \($chosen)")) as $disclosure
  | (if $interactive | not then {suffix: "", footer: ""}
     else $settings.interactive // refuse("the settings have no interactive text") end) as $session
  | ($disclosure + $session.suffix) as $first
  | (if $session.footer == "" then "" else "\n\n" + $session.footer end) as $footer

  | (if ($unavailable | map(.[0]) | sort) == ($settings.services | sort) then . else
      refuse("--unavailable is required exactly once for each of: \($settings.services | join(", "))") end)
  | ($unavailable | map({key: .[0], value: (.[1] | line("the text for \($unavailable[0][0])"))}) | from_entries) as $reasons

  | ($findings | map(
      .[0] as $severity | .[1] as $path | .[2] as $line | .[3] as $text
      | if (["P0", "P1", "nit"] | index($severity)) == null then refuse("unknown severity \($severity): use P0, P1 or nit") else . end
      | ($path | line("the path of a finding"))
      | if ($path | startswith("/")) or ($path | split("/") | index("..")) != null
        then refuse("the path of a finding must be relative to the repository root") else . end
      | if ($line | test("^[1-9][0-9]{0,8}$")) then . else refuse("the line of a finding must be a positive integer") end
      | {path: $path, line: ($line | tonumber), side: "RIGHT",
         body: "\($first)\n\n\($severity): \($text | line("the text of a finding"))\($footer)"})) as $comments

  | (if $lanes == [] then "Self-review"
     elif ($settings.writerLanes // []) as $known | ($lanes - $known) != []
     then refuse("--writer-lanes takes lanes from writerLanes in the settings")
     elif $lanes[0] == $lanes[1] then refuse("a lane cannot review its own work")
     elif $interactive then refuse("--writer-lanes cannot be combined with --interactive")
     else "Cross-lane review" end) as $kind

  | ($findings | map(.[0])) as $severities
  | ($severities | map(select(. == "P0")) | length) as $p0
  | ($severities | map(select(. == "P1")) | length) as $p1
  | (if $findings == [] then "Verdict: no P0/P1 findings"
     else "Verdict: \($findings | length) finding\(if ($findings | length) == 1 then "" else "s" end) (P0: \($p0), P1: \($p1))"
     end) as $verdict

  | {commit_id: $head, event: "COMMENT", body: (
      [$first, "",
       "## \($kind) (fallback — \($settings.services | service_list) unavailable)", "",
       "Reviewed commit: \($head)", ""]
      + (if $lanes == [] then [] else ["- Author lane: \($lanes[0])", "- Reviewer lane: \($lanes[1])"] end)
      + ($settings.services | map("- \(.): \($reasons[.])"))
      + ["", $verdict + $footer] | join("\n")), comments: $comments}' 2>&1) ||
  die "${result#refused: }"
printf '%s\n' "$result"
