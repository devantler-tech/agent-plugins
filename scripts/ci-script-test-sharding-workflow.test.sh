#!/usr/bin/env bash
# Guard complete, independent, fail-closed script-test sharding in CI.
# Shell and workflow fragments below are intentionally matched literally.
# shellcheck disable=SC2016
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
WORKFLOW=${1:-$HERE/../.github/workflows/ci.yaml}
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# Print one named top-level workflow job without consuming the next job.
job_block() {
  local job=$1 workflow=$2
  awk -v job="$job" '
    $0 == "  " job ":" { inside=1 }
    inside && $0 ~ /^  [a-zA-Z0-9_-]+:$/ && $0 != "  " job ":" { exit }
    inside { print }
  ' "$workflow"
}

# Verify that every script-test command is assigned once to an independent required shard.
check_workflow() {
  local workflow=$1 job shard required combined='' failures=0
  required=$(job_block ci-required-checks "$workflow")

  # Record a failure when a fixed string occurs a different number of times than required.
  require_count() {
    local description=$1 pattern=$2 expected=$3 text=$4 actual
    actual=$(grep -Fc -- "$pattern" <<<"$text" || true)
    if [ "$actual" -ne "$expected" ]; then
      echo "FAIL: $description (expected $expected, found $actual)" >&2
      failures=$((failures + 1))
    fi
  }
  # Record a failure when a forbidden fixed string occurs in the selected text.
  reject() {
    local description=$1 pattern=$2 text=$3
    if grep -Fq -- "$pattern" <<<"$text"; then
      echo "FAIL: $description" >&2
      failures=$((failures + 1))
    fi
  }

  for job in lint-scripts test-manifest-guard test-packages test-bundled-helpers; do
    shard=$(job_block "$job" "$workflow")
    combined+="$shard"$'\n'
    require_count "$job exists" "  $job:" 1 "$shard"
    require_count "$job checks out independently" 'uses: actions/checkout@' 1 "$shard"
    require_count "$job installs the locked parser" \
      'run: npm ci --ignore-scripts --no-audit --no-fund' 1 "$shard"
    require_count "$job provisions Node independently" 'uses: actions/setup-node@' 1 "$shard"
    require_count "$job provisions Go independently" 'uses: actions/setup-go@' 1 "$shard"
    require_count "$job has read-only repository permission" 'contents: read' 1 "$shard"
    require_count "$job is required and aggregated" "$job" 2 "$required"
  done

  local expected_commands=(
    'shellcheck "${files[@]}"'
    'go test plugins/agentic-engineering/scripts/autonomy-contract-go/main.go'
    'bash plugins/agentic-engineering/scripts/assess-autonomy.test.sh'
    'bash scripts/plugin-scorecard.test.sh'
    'go test scripts/gh-json-go/main.go scripts/gh-json-go/main_test.go'
    'go test scripts/mcp-url-go/main.go scripts/mcp-url-go/main_test.go'
    './scripts/check-plugin-version-bump.test.sh || result=1'
    './scripts/bump-plugin-version.test.sh || result=1'
    'bash scripts/plugin-version-boundaries.test.sh || result=1'
    'bash scripts/take-main.test.sh || result=1'
    './scripts/check-instruction-size.sh || result=1'
    'bash scripts/check-instruction-size.test.sh || result=1'
    'bash scripts/install-skills-ref.test.sh'
    'bash scripts/ci-skill-validation-workflow.test.sh'
    'bash scripts/skill-spec-view.test.sh'
    'bash scripts/ci-script-test-sharding-workflow.test.sh'
    'bash scripts/plugin-changelog.test.sh'
    'bash scripts/plugin-changelog-boundaries.test.sh'
    'bash scripts/plugin-changelog-release-boundaries.test.sh'
    'bash scripts/skill-update-scope.test.sh'
    'bash scripts/publish-skill-metadata.test.sh'
    './scripts/validate-manifests.test.sh'
    'bash scripts/mcp-boundaries.test.sh'
    'bash scripts/package-boundaries.test.sh'
    'bash scripts/package-discovery.test.sh'
    'bash scripts/desired-state-boundaries.test.sh'
    'bash scripts/check-skill-licenses.test.sh'
    'bash scripts/check-skill-authoring.test.sh'
    './scripts/refresh-desired-state-digests.test.sh || result=1'
    'bash scripts/digest-declarations.test.sh || result=1'
    'bash scripts/generated-write-safety.test.sh'
    './scripts/guard-bundled-skill-edits.test.sh'
    'bash scripts/local-skill-ownership.test.sh'
    'bash scripts/synced-skill-lint-scope.test.sh'
    './scripts/guard-gh-json-fields.test.sh'
    './scripts/guard-gh-json-fields.sh'
    'bash "$t"'
  )
  local command
  for command in "${expected_commands[@]}"; do
    require_count "command remains present exactly once: $command" "$command" 1 "$combined"
  done

  reject 'test shards must not serialize behind each other' '    needs:' "$combined"
  reject 'test shards must not be conditional' '    if:' "$combined"
  reject 'test failures must not be tolerated' '|| true' "$combined"
  reject 'test failures must not use continue-on-error' 'continue-on-error:' "$combined"

  [ "$failures" -eq 0 ]
}

# Prove that a deliberately damaged workflow is rejected by the contract.
expect_rejected() {
  local label=$1 workflow=$2
  if check_workflow "$workflow" >"$WORK/$label.log" 2>&1; then
    echo "FAIL: negative control was accepted: $label" >&2
    return 1
  fi
  echo "PASS: rejected $label"
}

check_workflow "$WORKFLOW"

sed 's/bash scripts\/package-discovery.test.sh/echo skipped-package-discovery/' \
  "$WORKFLOW" >"$WORK/dropped-command.yaml"
expect_rejected dropped-command "$WORK/dropped-command.yaml"

sed 's/bash scripts\/plugin-scorecard.test.sh/echo skipped-plugin-scorecard/' \
  "$WORKFLOW" >"$WORK/dropped-scorecard.yaml"
expect_rejected dropped-scorecard "$WORK/dropped-scorecard.yaml"

sed 's/bash scripts\/package-boundaries.test.sh/bash scripts\/package-discovery.test.sh/' \
  "$WORKFLOW" >"$WORK/duplicate-command.yaml"
expect_rejected duplicate-command "$WORK/duplicate-command.yaml"

sed 's/bash scripts\/plugin-changelog.test.sh/bash scripts\/plugin-changelog.test.sh || true/' \
  "$WORKFLOW" >"$WORK/tolerated-failure.yaml"
expect_rejected tolerated-failure "$WORK/tolerated-failure.yaml"

for job in lint-scripts test-manifest-guard test-packages test-bundled-helpers; do
  sed "/needs\.$job\.result/d" "$WORKFLOW" >"$WORK/missing-aggregate.yaml"
  expect_rejected "missing-aggregate-$job" "$WORK/missing-aggregate.yaml"
done

awk '{ print } /^  test-bundled-helpers:$/ { print "    if: false" }' \
  "$WORKFLOW" >"$WORK/skipped-shard.yaml"
expect_rejected skipped-shard "$WORK/skipped-shard.yaml"

echo 'PASS: script-test shards are complete, independent, and required'
