#!/usr/bin/env bash
# Style checks leave out the skills copied from other projects, and only those.
#
# Nobody may edit such a copy here (guard-bundled-skill-edits.sh), so a style finding in
# one can never be fixed in this repository. Security, secret, link and schema checks
# still read every copy. This test compares both lists of left-out skills with the origin
# each SKILL.md records, and refuses any other linter exclusion or .jscpd.json entry.
#
# The table check is the one exception: it leaves out every plugin file, because assistants load
# those as they are and aligned tables would only make them longer.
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
style_linters=(MARKDOWN_MARKDOWNLINT MARKDOWN_MARKDOWN_TABLE_FORMATTER JSON_PRETTIER SPELL_CSPELL)
names=$(jq -r 'keys[] | select(endswith("FILTER_REGEX_EXCLUDE"))' <<<"$config")
[[ "$names" == "$(printf '%s_FILTER_REGEX_EXCLUDE\n' "${style_linters[@]}" | LC_ALL=C sort)" ]] ||
  fail "only these style checks may leave files out: ${style_linters[*]}"
for key in "${style_linters[@]}"; do
  if [[ "$key" == MARKDOWN_MARKDOWN_TABLE_FORMATTER ]]; then
    jq -e --arg key "${key}_FILTER_REGEX_EXCLUDE" '.[$key] == "^plugins/"' <<<"$config" >/dev/null ||
      fail "${key}_FILTER_REGEX_EXCLUDE must leave out the plugin files and nothing else"
    continue
  fi
  pattern=$(jq -er --arg key "${key}_FILTER_REGEX_EXCLUDE" '.[$key]' <<<"$config")
  listed=$(jq -n --arg pattern "$pattern" '$pattern | capture("^\\^\\((?<names>[^()]*)\\)/$").names | split("|")')
  diff <(printf '%s\n' "$expected") <(printf '%s\n' "$listed") >&2 ||
    fail "${key}_FILTER_REGEX_EXCLUDE differs from the copied skills (< recorded origin, > listed)"
done
# The other entries are MegaLinter's own defaults, which a repository file replaces.
general=$(jq -c '[.ignore[] | select(startswith("plugins/") | not)]' "$root/.jscpd.json")
[[ "$general" == '["**/node_modules/**","**/.git/**","**/.rbenv/**","**/.venv/**","**/report/**","**/megalinter-reports/**","**/hardis-report/**","**/*cache*/**","**/*.json","**/*.yaml","**/*.yml","**/*.md","**/*.html","**/*.xml","**/*.jpg","**/*.png","**/*.svg","**/*.zip","**/*.bin"]' ]] ||
  fail '.jscpd.json leaves out more than the copied skills and the default folders and file types'
listed=$(jq '[.ignore[] | select(startswith("plugins/")) | rtrimstr("/**")]' "$root/.jscpd.json")
diff <(printf '%s\n' "$expected") <(printf '%s\n' "$listed") >&2 ||
  fail '.jscpd.json differs from the copied skills (< recorded origin, > listed)'

printf 'PASS: style checks leave out exactly the %d copied skills and read all %d written here; the table check leaves out plugin files\n' "${#copies[@]}" "$authored"
