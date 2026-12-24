#!/usr/bin/env bash
# Shared by local-review-payload.sh and local-review-verdict.sh: read the consumer's settings.
# The caller sources json-stream.lib.sh first.

# local_review_settings <file> prints the validated settings as one line, or fails with status 2.
# The file is JSON:
#   reviewAccount  the account that may post a local review, as the REST API names it
#                  (an app ends in "[bot]")
#   disclosures    one line per role, each starting a review, for example
#                  {"engineer": "> Written by our engineering agent"}
#   services       the review services that must be unavailable first, for example ["CodeRabbit"]
#   interactive    optional: {"suffix", "footer"}, added to the disclosure and the end of a review
#                  written in a session with a person
#   writerLanes    optional: the names of the agent lanes that may review each other's work
local_review_settings() {
  local raw
  [ -f "$1" ] && [ -r "$1" ] || return 2
  raw=$(json_stream_retain_raw <"$1") || return 2
  printf '%s\n' "$raw" | json_stream_unique || return 2
  # shellcheck disable=SC2016 # jq variables, not shell expansions
  jq -ces '
    def line: type == "string" and test("[^[:space:]]") and (test("[\\x00-\\x1f\\x7f\\x{85}\\x{2028}\\x{2029}]") | not);
    def names($pattern): type == "array" and all(.[]; type == "string" and test($pattern)) and (unique | length) == length;
    if length == 1 and (.[0] |
      type == "object"
      and (keys - ["disclosures", "interactive", "reviewAccount", "services", "writerLanes"]) == []
      and (.reviewAccount | type == "string" and test("^[A-Za-z0-9][A-Za-z0-9_-]*(\\[bot\\])?$"))
      and (.disclosures | type == "object" and length > 0 and all(.[]; line))
      and (.services | names("^[A-Za-z0-9]+([ _-][A-Za-z0-9]+)*$") and length > 0)
      and (if has("interactive") then .interactive
        | type == "object" and keys == ["footer", "suffix"] and all(.[]; line) else true end)
      and (if has("writerLanes") then .writerLanes
        | names("^[a-z0-9]+(-[a-z0-9]+)*$") and length > 1 else true end))
    then .[0] else error("invalid settings") end' <<<"$raw" 2>/dev/null || return 2
}
