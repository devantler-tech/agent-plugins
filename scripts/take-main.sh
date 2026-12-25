#!/usr/bin/env bash
# Merge the base branch into a plugin pull request and settle its version conflicts.
#
# Every PR that changes a plugin moves the version in the same files, so each merge leaves the
# other open PRs in conflict. This command does that routine update: it merges the base branch,
# moves each plugin this branch had bumped to the next version after the base branch's, with the
# same kind of step (patch, minor or major), and puts this branch's changelog entry on top.
#
# It settles only versions and the changelog entry. Any other conflict is a real one: the
# files are named and nothing changes. Everything is worked out before the checkout is touched.
#
# Usage:  ./scripts/take-main.sh [base-ref]        # default: origin/main; fetch it first
#
# On success the merge is staged, not committed, so you can read it and sign it:
#         git commit -S
#
# A branch with several new changelog entries for one plugin is refused; merge that one by hand.
#
# Exit codes: 0 merge staged, or nothing to merge
#             1 refused; the checkout is as it was
set -euo pipefail

script_dir=$(cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/plugin-version.shlib
. "$script_dir/plugin-version.shlib"
plugin_version_git_context

BASE_REF="${1:-origin/main}"
MARKETPLACE=".claude-plugin/marketplace.json"
prettier="$script_dir/../node_modules/.bin/prettier"

refuse() {
  echo "::error::$1" >&2
  exit 1
}

work=$(mktemp -d)
merging=0
# shellcheck disable=SC2317,SC2329 # Invoked indirectly by the EXIT trap.
finish() {
  local status=$?
  trap - EXIT
  if [ "$merging" = 1 ]; then
    git merge --abort ||
      echo '::error::The merge could not be undone. Your work is committed; run: git restore --source=HEAD --staged --worktree .' >&2
  fi
  rm -rf "$work"
  exit "$status"
}
trap finish EXIT

cd "$(git rev-parse --show-toplevel)"
[ -x "$prettier" ] || refuse 'Locked Prettier is unavailable. Run npm ci in the tool checkout.'
plugin_version_history || exit 1
if git rev-parse --quiet --verify MERGE_HEAD >/dev/null; then
  refuse 'A merge is already in progress. Finish or abort it first.'
fi
dirty=$(git status --porcelain --untracked-files=no)
[ -z "$dirty" ] || refuse 'Commit your changes first. The merge must start from a clean checkout.'

ours=$(git rev-parse --verify 'HEAD^{commit}')
theirs=$(git rev-parse --verify --quiet "$BASE_REF^{commit}") || refuse "Cannot find '$BASE_REF'. Fetch it first."
base=$(git merge-base --all "$ours" "$theirs") || refuse "'$BASE_REF' shares no history with this branch."
[[ "$base" =~ ^[0-9a-f]{40}$ ]] || refuse 'The branches have more than one merge base. Merge by hand.'
if [ "$base" = "$theirs" ]; then
  echo "✓ This branch already contains $BASE_REF at ${theirs:0:8}. Fetch if you expected something newer."
  exit 0
fi

# Name the kind of step between two versions; the same kind is taken again from the new version.
step() {
  jq -ern --arg a "$1" --arg b "$2" '
    ($a | split(".") | map(tonumber)) as $a | ($b | split(".") | map(tonumber)) as $b
    | if $b[0] > $a[0] then "major" elif $b[1] > $a[1] then "minor" else "patch" end'
}

# A blob of one side, or failure when that side does not have the file.
side() { git cat-file blob "$1:$2" 2>/dev/null; }

# Plugins this branch bumped: "<plugin> <old> <own> <base branch> <step>".
: >"$work/moved"
git ls-tree -d --name-only "$ours" plugins/ >"$work/plugins"
while IFS= read -r dir; do
  name=${dir#plugins/}
  [[ "$name" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || refuse "Unsupported plugin directory '$dir'."
  manifest="$dir/.claude-plugin/plugin.json"
  # A plugin that is new here, or gone there, has no shared version to continue from.
  if ! side "$base" "$manifest" >/dev/null || ! side "$theirs" "$manifest" >/dev/null; then continue; fi
  old=$(plugin_version_at "$base" "$name")
  own=$(plugin_version_at "$ours" "$name")
  new=$(plugin_version_at "$theirs" "$name")
  [ "$old" != "$own" ] || continue
  plugin_version_increases "$old" "$own" || refuse "$name moves from $old to $own. Versions must increase."
  printf '%s %s %s %s %s\n' "$name" "$old" "$own" "$new" "$(step "$old" "$own")" >>"$work/moved"
done <"$work/plugins"

# Write one side of a manifest with the base branch's version in place of its own, so that the
# three-way merge below sees every change except the version.
manifest_side() {
  local commit=$1 path=$2 name=$3 version=$4 out=$5
  side "$commit" "$path" >"$work/raw" || return 1
  if [ "$path" = "$MARKETPLACE" ]; then
    jq --arg n "$name" --arg v "$version" \
      '.plugins |= map(if .name == $n then .version = $v else . end)' "$work/raw" >"$work/json"
  else
    jq --arg v "$version" '.version = $v' "$work/raw" >"$work/json"
  fi || return 1
  (cd -- "$script_dir" &&
    "$prettier" --parser json --no-config --no-editorconfig --ignore-path /dev/null <"$work/json") >"$out"
}

# Every reader below sees the same headings: "## " lines, but not those inside a code example.
heading='/^ *(```|~~~)/ { fence = !fence } { head = (!fence && /^## /) }'

# Split this branch's own changelog entry from the part it shares with the base branch.
changelog_own_entry() {
  local own=$1 first
  : >"$work/entry"
  : >"$work/log.ours"
  first=$(awk "$heading"' head && !seen { seen = 1; print }' "$work/log.base")
  [ -n "$first" ] || return 1
  awk -v first="$first" -v entry="$work/entry" -v rest="$work/log.ours" "$heading"'
    head && !seen { seen = 1; own = ($0 != first) }
    own && head && $0 == first { own = 0 }
    { print > (own ? entry : rest) }' "$work/log.full"
  # Exactly one entry, and it is for the version this branch claimed.
  [ "$(awk "$heading"' head { n++ } END { print n + 0 }' "$work/entry")" = 1 ] &&
    sed -n 1p "$work/entry" | grep -E "^## ${own//./\\.}( |$)" >/dev/null
}

# Put the entry above the first heading, and fail when there is no place for it.
changelog_insert() {
  awk -v entry="$work/entry.next" "$heading"'
    head && !seen { seen = 1; while ((getline line < entry) > 0) print line }
    { print }
    END { exit !seen }' "$work/log.merged"
}

while read -r name old own new level; do
  next=$(plugin_version_next "$new" "$level")
  log="plugins/$name/CHANGELOG.md"
  if ! side "$base" "$log" >"$work/log.base" || ! side "$theirs" "$log" >"$work/log.theirs" ||
    ! side "$ours" "$log" >"$work/log.full"; then
    refuse "$log is missing on one side. Merge by hand."
  fi
  changelog_own_entry "$own" ||
    refuse "$log must have exactly one new entry on top, for $own. Merge by hand."
  git merge-file -p -q "$work/log.ours" "$work/log.base" "$work/log.theirs" >"$work/log.merged" ||
    refuse "$log also changes older entries in conflict. Merge by hand."
  sed -E "1s/^## [0-9.]+/## $next/; 1s/[0-9]{4}-[0-9]{2}-[0-9]{2}/$(date -u +%Y-%m-%d)/" "$work/entry" >"$work/entry.next"
  mkdir -p "$work/tree/plugins/$name"
  changelog_insert >"$work/tree/$log" || refuse "$log on $BASE_REF has no entry to put yours above. Merge by hand."
  printf '%s\n' "$log" >>"$work/paths"

  for path in "plugins/$name/.claude-plugin/plugin.json" "plugins/$name/.codex-plugin/plugin.json"; do
    side "$ours" "$path" >/dev/null || side "$theirs" "$path" >/dev/null || continue
    for commit in ours base theirs; do
      manifest_side "${!commit}" "$path" "$name" "$next" "$work/m.$commit" ||
        refuse "$path is missing or unreadable on one side. Merge by hand."
    done
    mkdir -p "$work/tree/$(dirname "$path")"
    git merge-file -p -q "$work/m.ours" "$work/m.base" "$work/m.theirs" >"$work/tree/$path" ||
      refuse "$path has changes in conflict besides the version. Merge by hand."
    printf '%s\n' "$path" >>"$work/paths"
  done
  echo "✓ $name $own → $next ($BASE_REF is at $new)"
done <"$work/moved"

# The marketplace holds every plugin, so its versions are settled together.
if [ -s "$work/moved" ]; then
  for commit in ours base theirs; do
    side "${!commit}" "$MARKETPLACE" >"$work/market.$commit" || refuse "$MARKETPLACE is missing on one side."
    while read -r name old own new level; do
      jq --arg n "$name" --arg v "$(plugin_version_next "$new" "$level")" \
        '.plugins |= map(if .name == $n then .version = $v else . end)' \
        "$work/market.$commit" >"$work/json"
      mv "$work/json" "$work/market.$commit"
    done <"$work/moved"
    (cd -- "$script_dir" && "$prettier" --parser json --no-config --no-editorconfig \
      --ignore-path /dev/null <"$work/market.$commit") >"$work/m.$commit"
  done
  mkdir -p "$work/tree/.claude-plugin"
  git merge-file -p -q "$work/m.ours" "$work/m.base" "$work/m.theirs" >"$work/tree/$MARKETPLACE" ||
    refuse "$MARKETPLACE has changes in conflict besides the versions. Merge by hand."
  printf '%s\n' "$MARKETPLACE" >>"$work/paths"
fi
touch "$work/paths"

# Find the conflicts and the resulting files without touching the checkout.
status=0
git merge-tree --write-tree --name-only --no-messages -z "$ours" "$theirs" >"$work/result" || status=$?
[ "$status" -le 1 ] || refuse 'Git could not work out the merge. Merge by hand.'
tr '\0' '\n' <"$work/result" >"$work/lines"
tree=$(sed -n 1p "$work/lines")
sed 1d "$work/lines" | sort -u >"$work/conflicts"
real=$(grep -vxFf "$work/paths" "$work/conflicts" || true)
if [ -n "$real" ]; then
  printf '%s\n' "$real" | sed 's/^/  /' >&2
  refuse 'These files have real conflicts. Nothing was changed; merge by hand.'
fi

# Git overwrites an ignored file without a word when the base branch starts to track its path.
git diff --no-ext-diff --no-renames --no-relative --name-only --diff-filter=A -z "$ours" "$tree" >"$work/added"
while IFS= read -r -d '' path; do
  if [ -e "$path" ] || [ -L "$path" ]; then
    refuse "$BASE_REF adds '$path', and you have a local file there. Move it first."
  fi
  parent=$path
  while [[ "$parent" == */* ]]; do
    parent=${parent%/*}
    if [ -L "$parent" ] || { [ -e "$parent" ] && [ ! -d "$parent" ]; }; then
      refuse "$BASE_REF adds '$path', and '$parent' is a local file. Move it first."
    fi
  done
done <"$work/added"

# From here the checkout changes. It takes a moment, so an interrupt waits until it is whole.
# The options undo personal settings that would settle a conflict without telling anyone.
trap '' INT TERM HUP
merging=1
branch=$(git symbolic-ref --quiet --short HEAD || true)
options=(-c rerere.enabled=false)
[ -z "$branch" ] || options+=(-c "branch.$branch.mergeoptions=")
git "${options[@]}" merge --no-ff --no-commit --quiet -m "Merge $BASE_REF" "$theirs" >"$work/merge.log" 2>&1 || true
git rev-parse --quiet --verify MERGE_HEAD >/dev/null || {
  cat "$work/merge.log" >&2
  dirty=$(git status --porcelain --untracked-files=no)
  [ -n "$dirty" ] || merging=0
  refuse 'Git could not start the merge.'
}
git diff --name-only --diff-filter=U | sort -u >"$work/unmerged"
if grep -vxFf "$work/paths" "$work/unmerged" >/dev/null; then
  refuse 'The merge gave other conflicts than expected. It is undone; merge by hand.'
fi
while IFS= read -r path; do
  cat "$work/tree/$path" >"$path"
  git add -- "$path"
done <"$work/paths"
merging=0
echo "✓ Merge of $BASE_REF is staged. Check it with 'git diff --staged', then run: git commit -S"
