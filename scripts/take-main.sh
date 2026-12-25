#!/usr/bin/env bash
# Merge the base branch into a plugin pull request and settle its version conflicts.
#
# Every PR that changes a plugin moves the version in the same files, so each merge leaves the
# other open PRs in conflict. This command does that routine update: it merges the base branch,
# moves each plugin this branch had bumped to the next version after the base branch's, with the
# same kind of step (patch, minor or major), and puts this branch's changelog entry on top.
#
# It settles only versions and the changelog entry. Any other conflict is a real one, and is
# refused with the names of the files. So is a branch with several new entries for one plugin.
#
# The command never touches your checkout, index or branch. It writes the finished merge as a
# signed commit and prints it; you take it with an ordinary fast-forward:
#
#   git fetch origin
#   new=$(bash scripts/take-main.sh) && git show "$new" && git merge --ff-only --no-overwrite-ignore "$new"
#
# Usage:  ./scripts/take-main.sh [--no-sign] [base-ref]        # default: origin/main
#
# Only committed work is merged. stdout has the commit and nothing else; notes go to stderr.
# Exit codes: 0 commit printed (your own, when there is nothing to merge); 1 refused
set -euo pipefail

script_dir=$(cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/plugin-version.shlib
. "$script_dir/plugin-version.shlib"
plugin_version_git_context

sign=-S
if [ "${1:-}" = --no-sign ]; then
  sign=--no-gpg-sign
  shift
fi
BASE_REF="${1:-origin/main}"
MARKETPLACE=".claude-plugin/marketplace.json"
prettier="$script_dir/../node_modules/.bin/prettier"

refuse() {
  echo "::error::$1" >&2
  exit 1
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

cd "$(git rev-parse --show-toplevel)"
[ -x "$prettier" ] || refuse 'Locked Prettier is unavailable. Run npm ci in the tool checkout.'
plugin_version_history || exit 1
ours=$(git rev-parse --verify 'HEAD^{commit}')
theirs=$(git rev-parse --verify --quiet "$BASE_REF^{commit}") || refuse "Cannot find '$BASE_REF'. Fetch it first."
base=$(git merge-base --all "$ours" "$theirs") || refuse "'$BASE_REF' shares no history with this branch."
[[ "$base" =~ ^[0-9a-f]{40}$ ]] || refuse 'The branches have more than one merge base. Merge by hand.'
if [ "$base" = "$theirs" ]; then
  echo "✓ This branch already contains $BASE_REF at ${theirs:0:8}. Fetch if you expected something newer." >&2
  echo "$ours"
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
  sed -E "1s/^## [0-9.]+/## $next/; 1s/[0-9]{4}-[0-9]{2}-[0-9]{2}/$(date -u +%Y-%m-%d)/
    s/^(#+ Upgrading to )${own//./\\.}\$/\1$next/" "$work/entry" >"$work/entry.next"
  if [ "$own" != "$next" ] && grep -E "(^|[^0-9.])${own//./\\.}\.?([^0-9.]|\$)|#upgrading-to-${own//./}([^0-9]|\$)" "$work/entry.next" >"$work/mentions"; then
    echo "note: the entry in $log still mentions $own. Check whether it should say $next:" >&2
    sed 's/^/  /' "$work/mentions" >&2
  fi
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
  echo "✓ $name $own → $next ($BASE_REF is at $new)" >&2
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

# Let git merge everything else, in its object store only and with committed attributes. Personal
# settings can join both sides of a conflict without a word, so none of them may apply.
private=$(git rev-parse --git-path info/attributes)
if [ -f "$private" ] && grep -E '^[[:space:]]*[^#[:space:]].*[[:space:]].*merge' "$private" >/dev/null; then
  refuse "Your own $private changes how files are merged. Merge by hand."
fi
if git config --get-regexp '^merge\.(text|binary|union)\.driver$' >/dev/null; then
  refuse 'Your own git settings replace a built-in way to merge files. Merge by hand.'
fi
status=0
GIT_ATTR_NOSYSTEM=1 git -c merge.default=text -c core.attributesFile=/dev/null --attr-source="$ours" merge-tree --write-tree --name-only --no-messages -z "$ours" "$theirs" >"$work/result" || status=$?
[ "$status" -le 1 ] || refuse 'Git could not work out the merge. Merge by hand.'
tr '\0' '\n' <"$work/result" >"$work/lines"
tree=$(sed -n 1p "$work/lines")
sed 1d "$work/lines" | sort -u >"$work/conflicts"
# Git says 1 when there are conflicts. An empty list then means that it was not read.
[ "$status" = 0 ] || [ -s "$work/conflicts" ] || refuse 'The conflicts could not be read. Merge by hand.'
status=0
real=$(grep -vxFf "$work/paths" "$work/conflicts") || status=$?
[ "$status" -le 1 ] || refuse 'The conflicts could not be checked. Merge by hand.'
if [ -n "$real" ]; then
  printf '%s\n' "$real" | sed 's/^/  /' >&2
  refuse 'These files have real conflicts. Merge by hand.'
fi

# Put the settled files into that result, through a private index.
export GIT_INDEX_FILE="$work/index"
git read-tree "$tree"
while IFS= read -r path; do
  blob=$(git hash-object -w --no-filters "$work/tree/$path")
  mode=$(git ls-tree "$tree" -- "$path" | cut -d " " -f 1)
  [[ "$mode" == 100644 || "$mode" == 100755 ]] || refuse "$path is not a regular file. Merge by hand."
  git update-index --add --cacheinfo "$mode,$blob,$path"
done <"$work/paths"
tree=$(git write-tree)
unset GIT_INDEX_FILE

git commit-tree "$sign" -p "$ours" -p "$theirs" -m "Merge $BASE_REF" "$tree" >"$work/commit" ||
  refuse 'The merge commit could not be made. This repository needs signed commits; set up signing first.'
echo '✓ The merge is ready. Read it with git show, then take it with git merge --ff-only --no-overwrite-ignore.' >&2
cat "$work/commit"
