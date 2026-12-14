#!/usr/bin/env bash
# Guard the fail-closed, single-runner skill-spec validation contract.
# Shell fragments below are intentionally matched and mutated literally.
# shellcheck disable=SC2016
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
WORKFLOW=${1:-$HERE/../.github/workflows/ci.yaml}
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

job_block() {
  local job=$1 workflow=$2
  awk -v job="$job" '
    $0 == "  " job ":" { inside=1 }
    inside && $0 ~ /^  [a-zA-Z0-9_-]+:$/ && $0 != "  " job ":" { exit }
    inside { print }
  ' "$workflow"
}

aggregate_dependencies() {
  job_block ci-required-checks "$1" | awk '
    /^    needs:/ { inside=1; sub(/^    needs:/, "") }
    inside && /^    [a-zA-Z0-9_-]+:/ { exit }
    inside { print }
  ' | tr -d '[:space:][]'
}

check_workflow() {
  local workflow=$1 validate required dependencies failures=0
  validate=$(job_block validate-spec "$workflow")
  required=$(job_block ci-required-checks "$workflow")
  dependencies=$(aggregate_dependencies "$workflow")

  require() {
    local description=$1 pattern=$2 text=$3
    if ! grep -Fq -- "$pattern" <<<"$text"; then
      echo "FAIL: $description" >&2
      failures=$((failures + 1))
    fi
  }
  reject() {
    local description=$1 pattern=$2 text=$3
    if grep -Fq -- "$pattern" <<<"$text"; then
      echo "FAIL: $description" >&2
      failures=$((failures + 1))
    fi
  }

  require 'validate-spec job is present' '  validate-spec:' "$validate"
  require 'complete depth-bounded skill discovery is retained' \
    "find plugins -mindepth 4 -maxdepth 4 -name SKILL.md -print0" "$validate"
  require 'discovery is sorted without corrupting filenames' 'sort -z' "$validate"
  require 'empty discovery is refused' 'if [ "${#skills[@]}" -eq 0 ]; then' "$validate"
  require 'validator installer runs once in the consolidated job' \
    'run: bash scripts/install-skills-ref.sh' "$validate"
  require 'each discovered path is validated' 'skills-ref validate "$skill"' "$validate"
  require 'each skill is judged through the reviewed spec view' \
    'skill=$(bash scripts/skill-spec-view.sh "$skill_path" ' "$validate"
  require 'the view loop covers every discovered path' 'for skill_path in "${skills[@]}"; do' "$validate"
  require 'the view is proven to read as the skill itself' \
    'if ! cmp -s "$views/original.json" "$views/view.json"; then' "$validate"
  require 'the original skill is read by the same parser' \
    'skills-ref read-properties "$skill_path" > "$views/original.json"' "$validate"
  require 'the view is read by the same parser' \
    'skills-ref read-properties "$skill" > "$views/view.json"' "$validate"
  require 'validation failures stop the job' 'set -euo pipefail' "$validate"
  require 'required aggregate waits for validation' ',validate-spec,' ",$dependencies,"
  require 'required aggregate consumes the validation result' \
    '${{ needs.validate-spec.result }}' "$required"

  reject 'dynamic per-skill matrix must not return' 'matrix:' "$validate"
  reject 'validation must not tolerate command failure' '|| true' "$validate"
  reject 'validation must not use continue-on-error' 'continue-on-error:' "$validate"
  reject 'obsolete discovery job must not return' '  discover-skills:' "$(cat "$workflow")"

  if [ "$(grep -Fc 'skills-ref validate' <<<"$validate")" -ne 1 ]; then
    echo 'FAIL: consolidated job must contain exactly one validator command' >&2
    failures=$((failures + 1))
  fi

  [ "$failures" -eq 0 ]
}

expect_rejected() {
  local label=$1 workflow=$2
  if check_workflow "$workflow" >"$WORK/$label.log" 2>&1; then
    echo "FAIL: negative control was accepted: $label" >&2
    return 1
  fi
  echo "PASS: rejected $label"
}

check_workflow "$WORKFLOW"

sed 's/-mindepth 4/-mindepth 5/' "$WORKFLOW" >"$WORK/dropped-skill.yaml"
expect_rejected dropped-skill "$WORK/dropped-skill.yaml"

sed 's/skills-ref validate "$skill"/echo "$skill"/' "$WORKFLOW" >"$WORK/replaced-validator.yaml"
expect_rejected replaced-validator "$WORK/replaced-validator.yaml"

sed 's/skills-ref validate "$skill"/skills-ref validate "$skill" || true/' \
  "$WORKFLOW" >"$WORK/tolerated-failure.yaml"
expect_rejected tolerated-failure "$WORK/tolerated-failure.yaml"

sed 's|bash scripts/skill-spec-view.sh|bash scripts/strip-all-fields.sh|' "$WORKFLOW" >"$WORK/replaced-view.yaml"
expect_rejected replaced-view "$WORK/replaced-view.yaml"

sed '/if ! cmp -s "$views\/original.json" "$views\/view.json"; then/,/^            fi$/d' "$WORKFLOW" >"$WORK/unproven-view.yaml"
expect_rejected unproven-view "$WORK/unproven-view.yaml"

sed 's/skills-ref read-properties "$skill" > "$views\/view.json"/skills-ref read-properties "$skill_path" > "$views\/view.json"/' "$WORKFLOW" >"$WORK/self-compared.yaml"
expect_rejected self-compared "$WORK/self-compared.yaml"

dependencies=$(aggregate_dependencies "$WORKFLOW")
dependencies=$(tr ',' '\n' <<<"$dependencies" | awk 'length && $0 != "validate-spec"' | paste -sd ',' -)
awk -v dependencies="$dependencies" '
  /^  ci-required-checks:$/ { aggregate=1 }
  aggregate && /^    needs:/ {
    print "    needs: [" dependencies "]"
    aggregate=0
    flow=($0 !~ /]/)
    next
  }
  flow { if ($0 ~ /]/) flow=0; next }
  { print }
' "$WORKFLOW" >"$WORK/missing-aggregate.yaml"
expect_rejected missing-aggregate "$WORK/missing-aggregate.yaml"
grep -Fxq 'FAIL: required aggregate waits for validation' "$WORK/missing-aggregate.log"

echo 'PASS: consolidated skill validation is complete, fail-closed, and required'
