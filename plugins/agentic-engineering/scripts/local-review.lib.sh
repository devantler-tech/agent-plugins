#!/usr/bin/env bash
# Shared by local-review-payload.sh and local-review-verdict.sh: the consumer's settings and the
# text of a local review. The caller sources json-stream.lib.sh first.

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
# A text that could be read as another part of a review is refused.
local_review_settings() {
  local raw
  if [ ! -f "$1" ] || [ ! -r "$1" ]; then return 2; fi
  raw=$(json_stream_retain_raw <"$1") || return 2
  printf '%s\n' "$raw" | json_stream_unique || return 2
  jq -ces "$LOCAL_REVIEW_JQ"'
    def line: type == "string" and has_text and
      (breaks_line or test("\\s\\z") or test("^(#|- |Verdict: |Reviewed commit: )") | not);
    def names($pattern): type == "array" and all(.[]; type == "string" and test($pattern)) and (unique | length) == length;
    if length == 1 and (.[0] |
      type == "object"
      and (keys - ["disclosures", "interactive", "reviewAccount", "services", "writerLanes"]) == []
      and (.reviewAccount | type == "string" and test("^[A-Za-z0-9][A-Za-z0-9_-]*(\\[bot\\])?\\z"))
      and (.disclosures | type == "object" and length > 0 and all(.[]; line))
      and (.services | names("^[A-Za-z0-9]+([ _-][A-Za-z0-9]+)*\\z") and length > 0 and (. - ["Author lane", "Reviewer lane"]) == .)
      and (if has("interactive") then .interactive
        | type == "object" and keys == ["footer", "suffix"] and all(.[]; line) else true end)
      and (if has("interactive") then .interactive.suffix as $suffix | [.disclosures[]] as $plain
        | ($plain | map(. + $suffix)) as $session | ($plain - $session) == $plain else true end)
      and (if has("writerLanes") then .writerLanes
        | names("^[a-z0-9]+(-[a-z0-9]+)*\\z") and length > 1 else true end))
    then .[0] else error("invalid settings") end' <<<"$raw" 2>/dev/null || return 2
}

# jq functions. review_body is the only place that knows the text of a review: one helper writes
# it, and the other rebuilds it from a posted review and accepts nothing that differs.
# shellcheck disable=SC2016 # jq variables, not shell expansions
LOCAL_REVIEW_JQ='
  def has_text: test("[\\p{L}\\p{N}]");
  def breaks_line: test("[\\x00-\\x1f\\x7f\\x{85}\\x{2028}\\x{2029}]");

  # Input: the settings. $lanes is [] or [author, reviewer]; $reasons maps each service to a text.
  def review_body($disclosure; $interactive; $head; $lanes; $reasons; $total; $p0; $p1):
    (.services | if length == 1 then .[0] else (.[:-1] | join(", ")) + " and " + .[-1] end) as $services
    | [$disclosure + (if $interactive then .interactive.suffix else "" end), "",
       "## \(if $lanes == [] then "Self-review" else "Cross-lane review" end) (fallback — \($services) unavailable)", "",
       "Reviewed commit: \($head)", ""]
      + (if $lanes == [] then [] else ["- Author lane: \($lanes[0])", "- Reviewer lane: \($lanes[1])"] end)
      + (.services | map("- \(.): \($reasons[.])"))
      + ["", (if $total == 0 then "Verdict: no P0/P1 findings"
          else "Verdict: \($total) finding\(if $total == 1 then "" else "s" end) (P0: \($p0), P1: \($p1))" end)]
      + (if $interactive then ["", .interactive.footer] else [] end)
    | join("\n");
'
