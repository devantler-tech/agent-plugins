#!/usr/bin/env bash
# Style checks leave out the skills copied from other projects, and only those.
#
# Nobody may edit such a copy here (guard-bundled-skill-edits.sh), so a style finding in
# one can never be fixed in this repository. Security, secret, link and schema checks
# still read every copy. This test compares both lists of left-out skills with the origin
# each SKILL.md records, so a skill written here can never slip out of the checks.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/frontmatter.shlib
source "$root/scripts/frontmatter.shlib"
fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

copies=()
authored=0
for entry in "$root"/plugins/*/skills/*/SKILL.md; do
  directory=${entry%/SKILL.md}
  directory=${directory#"$root"/}
  if [[ -n "$(frontmatter_repository <"$entry")" ]]; then
    copies+=("$directory")
  else
    authored=$((authored + 1))
  fi
done
((${#copies[@]} >= 50 && authored >= 5)) || fail 'too few skills found; the comparison would prove nothing'

expected=$(printf '%s\n' "${copies[@]}" | LC_ALL=C sort | jq -Rn '[inputs]')
config=$(yq -o=json '.' "$root/.mega-linter.yml")
for key in MARKDOWN_MARKDOWNLINT MARKDOWN_MARKDOWN_TABLE_FORMATTER JSON_PRETTIER SPELL_CSPELL; do
  pattern=$(jq -er --arg key "${key}_FILTER_REGEX_EXCLUDE" '.[$key]' <<<"$config")
  listed=$(jq -n --arg pattern "$pattern" '$pattern | capture("^\\^\\((?<names>[^()]*)\\)/$").names | split("|")')
  diff <(printf '%s\n' "$expected") <(printf '%s\n' "$listed") >&2 ||
    fail "${key}_FILTER_REGEX_EXCLUDE differs from the copied skills (< recorded origin, > listed)"
done
listed=$(jq '[.ignore[] | select(startswith("plugins/")) | rtrimstr("/**")]' "$root/.jscpd.json")
diff <(printf '%s\n' "$expected") <(printf '%s\n' "$listed") >&2 ||
  fail '.jscpd.json differs from the copied skills (< recorded origin, > listed)'

printf 'PASS: style checks leave out exactly the %d copied skills and read all %d written here\n' "${#copies[@]}" "$authored"
