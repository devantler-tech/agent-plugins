#!/usr/bin/env bash
# Self-test for take-main.sh.
#
# Proves the routine update settles versions and the changelog without a hand edit, keeps every
# other change from both sides, never touches the checkout, and refuses a real conflict.
#
# Self-contained: throwaway git repos, the REAL helper, no network.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TAKE="$SCRIPT_DIR/take-main.sh"
GATE="$SCRIPT_DIR/check-plugin-version-bump.sh"
prettier="$SCRIPT_DIR/../node_modules/.bin/prettier"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

pass=0
fail=0
ok() {
  echo "  ✓ $1"
  pass=$((pass + 1))
}
ko() {
  echo "  ✗ $1"
  fail=$((fail + 1))
}
check() { # check <description> <command...>
  local desc=$1
  shift
  if "$@" >/dev/null 2>&1; then ok "$desc"; else ko "$desc"; fi
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
today=$(date -u +%Y-%m-%d)

# Set one plugin's version in every manifest, and change nothing else.
set_version() {
  local root=$1 name=$2 version=$3 file
  for file in "plugins/$name/.claude-plugin/plugin.json" "plugins/$name/.codex-plugin/plugin.json"; do
    [ -f "$root/$file" ] || continue
    jq --arg v "$version" '.version = $v' "$root/$file" >"$tmp/j"
    "$prettier" --parser json --no-config <"$tmp/j" >"$root/$file"
  done
  file=.claude-plugin/marketplace.json
  jq --arg n "$name" --arg v "$version" \
    '.plugins |= map(if .name == $n then .version = $v else . end)' "$root/$file" >"$tmp/j"
  "$prettier" --parser json --no-config <"$tmp/j" >"$root/$file"
}

# Put a changelog entry on top.
add_entry() {
  local log="$1/plugins/$2/CHANGELOG.md"
  {
    head -2 "$log"
    printf '## %s — 2020-01-01\n\n%s\n\n' "$3" "$4"
    tail -n +3 "$log"
  } >"$tmp/l"
  cat "$tmp/l" >"$log"
}

save() { git -C "$1" add -A && git -C "$1" commit -q -m "$2"; }

make_repo() {
  local root=$1 name
  mkdir -p "$root/.claude-plugin"
  printf '%s' '{"name":"m","metadata":{"version":"1.0.0"},"plugins":[
    {"name":"alpha","description":"a","version":"1.2.3","source":"./plugins/alpha"},
    {"name":"beta","description":"b","version":"4.0.0","source":"./plugins/beta"}]}' |
    "$prettier" --parser json --no-config >"$root/.claude-plugin/marketplace.json"
  for name in alpha beta; do
    mkdir -p "$root/plugins/$name/.claude-plugin" "$root/plugins/$name/.codex-plugin"
    printf '{"name":"%s","description":"%s","version":"0.0.0"}' "$name" "$name" \
      >"$root/plugins/$name/.claude-plugin/plugin.json"
    cp "$root/plugins/$name/.claude-plugin/plugin.json" "$root/plugins/$name/.codex-plugin/plugin.json"
    printf '# Changelog\n\n## start — 2019-01-01\n\nFirst.\n' >"$root/plugins/$name/CHANGELOG.md"
    printf 'one\ntwo\nthree\n' >"$root/plugins/$name/guide.md"
  done
  set_version "$root" alpha 1.2.3
  set_version "$root" beta 4.0.0
  git -C "$root" init -q --initial-branch=main
  git -C "$root" config user.email test@example.com
  git -C "$root" config user.name Test
  git -C "$root" config commit.gpgsign false
  save "$root" base
  git -C "$root" checkout -q -b work
}

# One side's change to a plugin: a file, its version and its entry.
change() {
  local root=$1 name=$2 version=$3 file=$4 text=$5
  printf '%s\n' "$text" >"$root/plugins/$name/$file"
  set_version "$root" "$name" "$version"
  add_entry "$root" "$name" "$version" "$text"
  save "$root" "$text"
}

# Run the command as documented, and take the result only when it gives one.
take() {
  local new
  new=$(cd "$1" && "$TAKE" --no-sign "${2:-main}" 2>"$tmp/out") || return
  git -C "$1" merge -q --ff-only --no-overwrite-ignore "$new" >>"$tmp/out" 2>&1
}
version_is() { # every manifest agrees on <version>
  local root=$1 name=$2 want=$3
  [ "$(jq -r .version "$root/plugins/$name/.claude-plugin/plugin.json")" = "$want" ] &&
    [ "$(jq -r .version "$root/plugins/$name/.codex-plugin/plugin.json")" = "$want" ] &&
    [ "$(jq -r --arg n "$name" '.plugins[]|select(.name==$n).version' "$root/.claude-plugin/marketplace.json")" = "$want" ]
}
headings() { grep '^## ' "$1/plugins/$2/CHANGELOG.md" | tr '\n' '|'; }
headings_are() { [ "$(headings "$1" "$2")" = "$3" ]; }
# Refused: status 1, and the checkout is exactly as before.
refused() {
  local root=$1 before=$2 status=$3
  [ "$status" = 1 ] &&
    [ "$(git -C "$root" rev-parse HEAD)" = "$before" ] &&
    [ -z "$(git -C "$root" status --porcelain)" ]
}

echo "Two branches take the same version"
r="$tmp/same"
make_repo "$r"
chmod +x "$r/plugins/alpha/CHANGELOG.md"
save "$r" mode
git -C "$r" branch -f main work
change "$r" alpha 1.3.0 mine.md "Mine."
git -C "$r" checkout -q main
change "$r" alpha 1.3.0 theirs.md "Theirs."
git -C "$r" checkout -q work
take "$r"
check "the command succeeds" test $? = 0
check "this branch gets the next version of the same kind" version_is "$r" alpha 1.4.0
check "the other plugin keeps its version" version_is "$r" beta 4.0.0
check "both entries stay, with this branch's on top and dated today" \
  headings_are "$r" alpha "## 1.4.0 — $today|## 1.3.0 — 2020-01-01|## start — 2019-01-01|"
check "this branch's text stays in its own entry" \
  test "$(sed -n 5p "$r/plugins/alpha/CHANGELOG.md")" = "Mine."
check "both sides' files are there" test -f "$r/plugins/alpha/mine.md" -a -f "$r/plugins/alpha/theirs.md"
check "file modes are kept" test -x "$r/plugins/alpha/CHANGELOG.md"
check "the merge has both parents" \
  test "$(git -C "$r" rev-parse HEAD^2)" = "$(git -C "$r" rev-parse main)"
check "the checkout is clean" test -z "$(git -C "$r" status --porcelain)"
gate() { (cd "$1" && "$GATE" main HEAD); }
check "the version gate accepts the result" gate "$r"
take "$r"
check "running it again changes nothing" grep -q 'already contains' "$tmp/out"

echo "The kind of step is kept"
for row in "1.2.4 2.0.0 2.0.1" "2.0.0 1.3.0 2.0.0" "2.0.0 2.0.0 3.0.0" "1.3.0 2.0.0 2.1.0"; do
  read -r mine theirs want <<<"$row"
  r="$tmp/step-$mine-$theirs"
  make_repo "$r"
  change "$r" alpha "$mine" mine.md "Mine."
  git -C "$r" checkout -q main
  change "$r" alpha "$theirs" theirs.md "Theirs."
  git -C "$r" checkout -q work
  take "$r"
  check "own $mine on top of $theirs becomes $want" version_is "$r" alpha "$want"
done

echo "Changes besides the version survive"
r="$tmp/other"
make_repo "$r"
jq '.description = "better"' "$r/plugins/alpha/.claude-plugin/plugin.json" >"$tmp/j"
cat "$tmp/j" >"$r/plugins/alpha/.claude-plugin/plugin.json"
change "$r" alpha 1.2.4 mine.md "Mine."
change "$r" beta 4.0.1 mine.md "Mine too."
git -C "$r" checkout -q main
jq '.metadata.version = "1.1.0" | .plugins += [{"name":"gamma","version":"1.0.0"}]' \
  "$r/.claude-plugin/marketplace.json" >"$tmp/j"
cat "$tmp/j" >"$r/.claude-plugin/marketplace.json"
change "$r" alpha 1.2.4 theirs.md "Theirs."
change "$r" alpha 1.2.5 theirs2.md "Theirs again."
git -C "$r" checkout -q work
take "$r"
check "a plugin the base branch moved twice continues from there" version_is "$r" alpha 1.2.6
check "a second bumped plugin that nobody else moved keeps its version" version_is "$r" beta 4.0.1
check "this branch's manifest change is kept" \
  test "$(jq -r .description "$r/plugins/alpha/.claude-plugin/plugin.json")" = better
check "the base branch's marketplace changes are kept" \
  jq -e '.metadata.version == "1.1.0" and (.plugins | length == 3)' "$r/.claude-plugin/marketplace.json"
check "every entry is kept once" headings_are "$r" alpha \
  "## 1.2.6 — $today|## 1.2.5 — 2020-01-01|## 1.2.4 — 2020-01-01|## start — 2019-01-01|"

echo "A branch that bumped nothing is merged as usual"
r="$tmp/plain"
make_repo "$r"
echo note >"$r/notes.md"
save "$r" notes
git -C "$r" checkout -q main
change "$r" alpha 1.3.0 theirs.md "Theirs."
git -C "$r" checkout -q work
take "$r"
check "the command succeeds" test $? = 0
check "the base branch's version is taken as it is" version_is "$r" alpha 1.3.0

echo "The changelog is never lost or misplaced"
r="$tmp/archived"
make_repo "$r"
change "$r" alpha 1.3.0 mine.md "Mine."
git -C "$r" checkout -q main
set_version "$r" alpha 1.3.0
printf '# Changelog\n\nOlder notes moved to the archive.\n' >"$r/plugins/alpha/CHANGELOG.md"
save "$r" archived
git -C "$r" checkout -q work
before=$(git -C "$r" rev-parse HEAD)
take "$r"
check "a log with no entry to put it above is refused" refused "$r" "$before" $?

r="$tmp/fence"
make_repo "$r"
change "$r" alpha 1.3.0 mine.md "Mine."
sed -i.bak 's/^## 1.3.0 — 2020-01-01$/## 1.3.0 — 2020-01-01 — Good news/' "$r/plugins/alpha/CHANGELOG.md"
rm "$r/plugins/alpha/CHANGELOG.md.bak"
save "$r" title
git -C "$r" checkout -q main
# shellcheck disable=SC2016 # A literal code fence.
printf '# Changelog\n\n```\n## X.Y.Z — date\n```\n\n## start — 2019-01-01\n\nFirst.\n' \
  >"$r/plugins/alpha/CHANGELOG.md"
set_version "$r" alpha 1.2.4
save "$r" sample
git -C "$r" checkout -q work
take "$r"
check "a sample heading in a code example is not an entry" \
  test "$(sed -n 7p "$r/plugins/alpha/CHANGELOG.md")" = "## 1.3.0 — $today — Good news"

r="$tmp/bare"
make_repo "$r"
printf '## start — 2019-01-01\n\nFirst.\n' >"$r/plugins/beta/CHANGELOG.md"
save "$r" bare
git -C "$r" branch -f main work
change "$r" alpha 1.3.0 mine.md "Mine."
set_version "$r" beta 4.1.0
printf '## 4.1.0 — 2020-01-01\n\nOnly this.\n' >"$r/plugins/beta/CHANGELOG.md"
save "$r" replaced
git -C "$r" checkout -q main
change "$r" alpha 1.3.0 theirs.md "Theirs."
git -C "$r" checkout -q work
take "$r"
check "one plugin's notes never reach another's" \
  test "$(sed -n 3p "$r/plugins/beta/CHANGELOG.md")" = "Only this." -a "$(grep -c Changelog "$r/plugins/beta/CHANGELOG.md")" = 0

echo "Real conflicts are refused and undone"
r="$tmp/real"
make_repo "$r"
change "$r" alpha 1.3.0 guide.md "Mine."
git -C "$r" checkout -q main
change "$r" alpha 1.3.0 guide.md "Theirs."
git -C "$r" checkout -q work
before=$(git -C "$r" rev-parse HEAD)
take "$r"
check "a conflict in a normal file leaves the checkout as it was" refused "$r" "$before" $?
check "the file is named" grep -q 'plugins/alpha/guide.md' "$tmp/out"

r="$tmp/manifest"
make_repo "$r"
sed -i.bak 's/"description": "a"/"description": "mine"/' "$r/.claude-plugin/marketplace.json"
rm "$r/.claude-plugin/marketplace.json.bak"
change "$r" alpha 1.3.0 mine.md "Mine."
git -C "$r" checkout -q main
sed -i.bak 's/"description": "a"/"description": "theirs"/' "$r/.claude-plugin/marketplace.json"
rm "$r/.claude-plugin/marketplace.json.bak"
change "$r" alpha 1.3.0 theirs.md "Theirs."
git -C "$r" checkout -q work
before=$(git -C "$r" rev-parse HEAD)
take "$r"
check "two different descriptions are never settled by guessing" refused "$r" "$before" $?

r="$tmp/entry"
make_repo "$r"
set_version "$r" alpha 1.3.0
save "$r" "no entry"
git -C "$r" checkout -q main
change "$r" alpha 1.3.0 theirs.md "Theirs."
git -C "$r" checkout -q work
before=$(git -C "$r" rev-parse HEAD)
take "$r"
check "a bump without its changelog entry is refused" refused "$r" "$before" $?

r="$tmp/wrong"
make_repo "$r"
add_entry "$r" alpha 1.9.0 "Wrong number."
set_version "$r" alpha 1.3.0
save "$r" "wrong entry"
git -C "$r" checkout -q main
change "$r" alpha 1.3.0 theirs.md "Theirs."
git -C "$r" checkout -q work
before=$(git -C "$r" rev-parse HEAD)
take "$r"
check "an entry for another version is refused" refused "$r" "$before" $?

echo "The upgrade heading follows a major version"
r="$tmp/upgrade"
make_repo "$r"
change "$r" alpha 2.0.0 mine.md $'Mine.\n\n### Upgrading to 2.0.0\n\nLeave 1.2.0.0 alone. See 2.0.0.\nFrom 2.0.0. Then go on.\nFollow [the steps](#upgrading-to-200).'
git -C "$r" checkout -q main
change "$r" alpha 2.0.0 theirs.md $'Theirs.\n\n### Upgrading to 2.0.0\n\nSteps.'
git -C "$r" checkout -q work
take "$r"
check "each entry keeps its own upgrade heading" \
  test "$(grep '^### ' "$r/plugins/alpha/CHANGELOG.md" | tr '\n' '|')" = "### Upgrading to 3.0.0|### Upgrading to 2.0.0|"
check "and another mention of the old version is pointed out" grep -q '  Leave 1.2.0.0 alone. See 2.0.0.' "$tmp/out"
check "also when it ends a sentence inside a line" grep -q '  From 2.0.0. Then go on.' "$tmp/out"
check "and so is a link to the old heading" grep -q '(#upgrading-to-200)' "$tmp/out"

echo "Local files and personal settings"
r="$tmp/ignored"
make_repo "$r"
echo local.env >"$r/.gitignore"
save "$r" ignore
git -C "$r" branch -f main work
change "$r" alpha 1.3.0 mine.md "Mine."
git -C "$r" checkout -q main
echo shared >"$r/local.env"
git -C "$r" add -f local.env
change "$r" alpha 1.3.0 theirs.md "Theirs."
git -C "$r" checkout -q work
echo precious >"$r/local.env"
take "$r"
check "an ignored file in the way is kept" grep -q precious "$r/local.env"
check "and git names it" grep -q local.env "$tmp/out"

for setting in "branch.work.mergeoptions=-X theirs" "pull.twohead=ours"; do
  r="$tmp/set-${setting%%=*}"
  make_repo "$r"
  change "$r" alpha 1.3.0 guide.md "Mine."
  git -C "$r" checkout -q main
  change "$r" alpha 1.3.0 guide.md "Theirs."
  git -C "$r" checkout -q work
  git -C "$r" config "${setting%%=*}" "${setting#*=}"
  before=$(git -C "$r" rev-parse HEAD)
  take "$r"
  check "$setting does not hide a real conflict" refused "$r" "$before" $?
done

echo 'guide.m[#d] merge=union' >"$tmp/personal-attributes"
for setting in "merge.default=union" "merge.text.driver=true" "core.attributesFile=$tmp/personal-attributes" info/attributes; do
  r="$tmp/join-${setting%%[=/]*}"
  make_repo "$r"
  change "$r" alpha 1.3.0 guide.md "Mine."
  git -C "$r" checkout -q main
  change "$r" alpha 1.3.0 guide.md "Theirs."
  git -C "$r" checkout -q work
  if [ "$setting" = info/attributes ]; then
    mkdir -p "$r/.git/info"
    cp "$tmp/personal-attributes" "$r/.git/info/attributes"
  else
    git -C "$r" config "${setting%%=*}" "${setting#*=}"
  fi
  before=$(git -C "$r" rev-parse HEAD)
  take "$r"
  check "a personal ${setting%%=*} does not join a real conflict" refused "$r" "$before" $?
done

r="$tmp/subdir"
make_repo "$r"
change "$r" alpha 1.3.0 mine.md "Mine."
git -C "$r" checkout -q main
change "$r" alpha 1.3.0 theirs.md "Theirs."
git -C "$r" checkout -q work
take "$r/plugins/beta"
check "it works from a folder inside the repository" version_is "$r" alpha 1.4.0

r="$tmp/tools"
make_repo "$r"
change "$r" alpha 1.3.0 guide.md "Mine."
git -C "$r" checkout -q main
change "$r" alpha 1.3.0 guide.md "Theirs."
git -C "$r" checkout -q work
for tool in sort grep sed tr; do
  mkdir -p "$tmp/broken-$tool"
  printf '#!/bin/sh\nexit 2\n' >"$tmp/broken-$tool/$tool"
  chmod +x "$tmp/broken-$tool/$tool"
  out=$(cd "$r" && PATH="$tmp/broken-$tool:$PATH" "$TAKE" --no-sign main 2>/dev/null)
  check "a failing $tool never lets a conflict through" test $? != 0 -a -z "$out"
done
echo 'guide.md merge=union' >"$r/.gitattributes"
out=$(cd "$r" && "$TAKE" --no-sign main 2>/dev/null)
check "an uncommitted attribute does not hide a conflict" test $? = 1 -a -z "$out"

echo "Your checkout is never touched"
r="$tmp/dirty"
make_repo "$r"
change "$r" alpha 1.3.0 mine.md "Mine."
git -C "$r" checkout -q main
change "$r" alpha 1.3.0 theirs.md "Theirs."
git -C "$r" checkout -q work
echo draft >>"$r/plugins/alpha/guide.md"
echo staged >"$r/new.md"
git -C "$r" add new.md
state() { git -C "$1" status --porcelain && git -C "$1" rev-parse HEAD && git -C "$1" diff HEAD; }
state "$r" >"$tmp/before"
new=$(cd "$r" && "$TAKE" --no-sign main 2>/dev/null)
state "$r" >"$tmp/after"
check "uncommitted and staged work stay as they were" cmp "$tmp/before" "$tmp/after"
check "only the commit is printed" git -C "$r" rev-parse -q --verify "$new^{commit}"
check "and uncommitted work is not in it" \
  test -z "$(git -C "$r" ls-tree "$new" new.md)" -a "$(git -C "$r" show "$new:plugins/alpha/guide.md" | tail -1)" = three

echo "Refusals"
(cd "$r" && "$TAKE" --no-sign missing/branch) >"$tmp/out" 2>&1
check "an unknown base branch is an error" test $? = 1
git -C "$r" config user.signingkey "$tmp/no-such-key"
git -C "$r" config gpg.format ssh
out=$(cd "$r" && "$TAKE" main 2>"$tmp/err")
check "without a working key nothing unsigned is printed" test $? = 1 -a -z "$out"
check "and the reason is given" grep -q 'needs signed commits' "$tmp/err"

echo
echo "take-main: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
