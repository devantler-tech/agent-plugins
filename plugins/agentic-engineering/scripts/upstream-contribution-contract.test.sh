#!/usr/bin/env bash
# Preserve the separate, quiet handoff for contributions to third-party projects.
set -Eeuo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../skills" && pwd)"
reference="portfolio-maintenance/references/upstream-contributions.md"
tmp="$(mktemp -d)"
# Bash 3.2 must not turn an early errexit abort into a successful cleanup.
completed=0
trap 'rm -rf "$tmp"; [ "$completed" = 1 ] || exit 1' EXIT

check_contract() {
  local root="$1" flat skill clause
  [[ -f "$root/$reference" ]] || return 1
  flat="$(tr '\n' ' ' <"$root/$reference" | tr -s '[:space:]')"
  for clause in \
    'Mark the current-head draft Ready for Review' \
    'Do not post internal reviews' \
    'Keep only the PR title and description up to date' \
    'Upstream approval is not a prerequisite for this handoff' \
    '## Check for follow-up every run' \
    'open entry independently of the single-artifact carry-forward' \
    'Read every relevant page' \
    'New unanswered feedback overrides a previous waiting state' \
    'request is still unanswered after 24 hours' \
    'Reply to received feedback in the contributor' \
    'Resolve a thread only after' \
    'Never merge or administer the upstream repository'; do
    [[ "$flat" == *"$clause"* ]] || return 1
  done
  for skill in portfolio-maintenance product-engineering self-improvement agent-improvement; do
    [[ -f "$root/$skill/SKILL.md" ]] || return 1
    grep -Fq 'references/upstream-contributions.md)' "$root/$skill/SKILL.md" || return 1
  done
}

if ! check_contract "$repo_root"; then
  printf 'FAIL: upstream contributions lack a reachable quiet Ready for Review handoff\n' >&2
  exit 1
fi

mkdir -p "$tmp/fixture"
for skill in portfolio-maintenance product-engineering self-improvement agent-improvement; do
  mkdir -p "$tmp/fixture/$skill"
  cp "$repo_root/$skill/SKILL.md" "$tmp/fixture/$skill/SKILL.md"
done
mkdir -p "$tmp/fixture/portfolio-maintenance/references"
cp "$repo_root/$reference" "$tmp/fixture/$reference"
check_contract "$tmp/fixture" || {
  printf 'FAIL: copied fixture does not satisfy the contract\n' >&2
  exit 1
}

# Each regression loses a real obligation; explanatory text elsewhere cannot
# make a disconnected standalone skill inherit the procedure.
for clause in 'Mark the current-head draft Ready for Review' 'Do not post internal reviews' \
  'Upstream approval is not a prerequisite for this handoff' \
  '## Check for follow-up every run' \
  'open entry independently of the single-artifact carry-forward' \
  'Read every relevant page' \
  'New unanswered feedback overrides a previous waiting state' \
  'request is still unanswered after 24 hours' \
  'Reply to received feedback in the contributor'; do
  sed "/$clause/d" "$repo_root/$reference" >"$tmp/fixture/$reference"
  if check_contract "$tmp/fixture"; then
    printf 'FAIL: missing obligation was accepted: %s\n' "$clause" >&2
    exit 1
  fi
done
cp "$repo_root/$reference" "$tmp/fixture/$reference"
sed '/references\/upstream-contributions.md)/d' "$repo_root/product-engineering/SKILL.md" >"$tmp/fixture/product-engineering/SKILL.md"
if check_contract "$tmp/fixture"; then
  printf 'FAIL: disconnected standalone product-engineering skill was accepted\n' >&2
  exit 1
fi
completed=1
printf 'PASS: quiet upstream handoff and received-feedback obligations remain reachable\n'
