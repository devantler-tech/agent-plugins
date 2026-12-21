#!/usr/bin/env bash
# Self-test for refresh-desired-state-digests.sh.
#
# Proves the generator writes exactly the values validate-manifests.sh demands — the
# whole point of the pair, since a generator that disagrees with the gate leaves the
# branch just as unmergeable as having no generator at all. So the coupling is asserted
# against the REAL repository tree and the REAL validator, not against a restatement of
# the hashing rule: a skill change is simulated, the validator is shown to reject it,
# the generator is run, and the validator is shown to accept it. The ablation is the
# same scenario without the refresh, which must still fail.
#
# Also proves the two hashing rules stay distinct (definition files normalize CRLF,
# runtime assets do not), that the pass is idempotent and format-preserving, and that
# every unknown or unresolvable digest fails closed rather than being written wrong.
#
# Self-contained: throwaway copies, the REAL scripts, no network.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
REFRESH="$SCRIPT_DIR/refresh-desired-state-digests.sh"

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

tmp_root=$(mktemp -d)
trap 'rm -rf "$tmp_root"' EXIT
fresh() { mktemp -d "$tmp_root/case.XXXXXX"; }

sha_norm() {
  LC_ALL=C PERL5OPT='' PERL_UNICODE='' PERLIO='' perl -C0 -pe \
    'BEGIN { binmode STDIN, ":raw"; binmode STDOUT, ":raw" } s/\r\n/\n/g' \
    <"$1" | shasum -a 256 | awk '{ print $1 }'
}
sha_raw() { shasum -a 256 "$1" | awk '{ print $1 }'; }

ZERO=0000000000000000000000000000000000000000000000000000000000000000

# A minimal tree carrying only what the generator reads: an entrypoint agent, one role
# definition, one bundled skill, and one runtime asset.
make_fixture() {
  local root="$1"
  mkdir -p "$root/plugins/alpha/agents" \
    "$root/plugins/alpha/skills/agent-improvement" \
    "$root/plugins/alpha/scripts" \
    "$root/plugins/alpha/resources"
  printf -- '---\nname: alpha-entry\n---\nentry body\n' >"$root/plugins/alpha/agents/alpha-entry.agent.md"
  printf -- '---\nname: agent-improver\n---\nimprover body\n' >"$root/plugins/alpha/agents/agent-improver.agent.md"
  printf -- '---\nname: agent-improvement\n---\nskill body\n' >"$root/plugins/alpha/skills/agent-improvement/SKILL.md"
  printf '#!/usr/bin/env bash\necho asset\n' >"$root/plugins/alpha/scripts/asset.sh"
  chmod +x "$root/plugins/alpha/scripts/asset.sh"
  cat >"$root/plugins/alpha/resources/provider-neutral.desired-state.json" <<JSON
{
  "spec": {
    "source": {
      "entrypoint": "alpha-entry",
      "requiredRuntimeAssets": [
        {
          "path": "scripts/asset.sh",
          "sha256": "$ZERO",
          "executable": true
        }
      ],
      "entrypointSha256": "$ZERO"
    },
    "roles": {
      "agent-improver": {
        "definitionSha256": "$ZERO",
        "skillSha256": "$ZERO"
      }
    }
  }
}
JSON
}

field() { jq -r "$2" "$1/plugins/alpha/resources/provider-neutral.desired-state.json"; }

echo "refresh-desired-state-digests.sh self-test"

# --- the generator writes what each digest kind actually pins -------------------------
d=$(fresh)
make_fixture "$d"
(cd "$d" && "$REFRESH" >/dev/null 2>&1)
rc=$?
if [ "$rc" -eq 0 ]; then ok "rewrites a fully stale resource and exits 0"; else ko "rewrites a fully stale resource and exits 0 (got $rc)"; fi

want=$(sha_norm "$d/plugins/alpha/agents/alpha-entry.agent.md")
if [ "$(field "$d" '.spec.source.entrypointSha256')" = "$want" ]; then
  ok "entrypointSha256 is the entrypoint agent's normalized digest"
else ko "entrypointSha256 is the entrypoint agent's normalized digest"; fi

want=$(sha_norm "$d/plugins/alpha/agents/agent-improver.agent.md")
if [ "$(field "$d" '.spec.roles["agent-improver"].definitionSha256')" = "$want" ]; then
  ok "definitionSha256 resolves to agents/<role>.agent.md"
else ko "definitionSha256 resolves to agents/<role>.agent.md"; fi

want=$(sha_norm "$d/plugins/alpha/skills/agent-improvement/SKILL.md")
if [ "$(field "$d" '.spec.roles["agent-improver"].skillSha256')" = "$want" ]; then
  ok "skillSha256 resolves to the bundled agent-improvement skill"
else ko "skillSha256 resolves to the bundled agent-improvement skill"; fi

want=$(sha_raw "$d/plugins/alpha/scripts/asset.sh")
if [ "$(field "$d" '.spec.source.requiredRuntimeAssets[0].sha256')" = "$want" ]; then
  ok "runtime asset digest is the exact bytes"
else ko "runtime asset digest is the exact bytes"; fi

# --- the two hashing rules must stay different ----------------------------------------
# A definition file differing only by CRLF keeps its digest; a runtime asset does not.
# Collapsing the two would silently accept a checkout-only change to an executed script.
d=$(fresh)
make_fixture "$d"
(cd "$d" && "$REFRESH" >/dev/null 2>&1)
before_def=$(field "$d" '.spec.roles["agent-improver"].definitionSha256')
before_asset=$(field "$d" '.spec.source.requiredRuntimeAssets[0].sha256')
perl -pe 's/\n/\r\n/' <"$d/plugins/alpha/agents/agent-improver.agent.md" >"$d/crlf.tmp"
mv "$d/crlf.tmp" "$d/plugins/alpha/agents/agent-improver.agent.md"
perl -pe 's/\n/\r\n/' <"$d/plugins/alpha/scripts/asset.sh" >"$d/crlf2.tmp"
cat "$d/crlf2.tmp" >"$d/plugins/alpha/scripts/asset.sh"
(cd "$d" && "$REFRESH" >/dev/null 2>&1)
if [ "$(field "$d" '.spec.roles["agent-improver"].definitionSha256')" = "$before_def" ]; then
  ok "a CRLF-only change leaves a definition digest unchanged"
else ko "a CRLF-only change leaves a definition digest unchanged"; fi
if [ "$(field "$d" '.spec.source.requiredRuntimeAssets[0].sha256')" != "$before_asset" ]; then
  ok "a CRLF-only change DOES change a runtime asset digest"
else ko "a CRLF-only change DOES change a runtime asset digest"; fi

# --- idempotence and format preservation ---------------------------------------------
d=$(fresh)
make_fixture "$d"
(cd "$d" && "$REFRESH" >/dev/null 2>&1)
cp "$d/plugins/alpha/resources/provider-neutral.desired-state.json" "$d/first.json"
(cd "$d" && "$REFRESH" >/dev/null 2>&1)
rc=$?
if [ "$rc" -eq 0 ] && cmp -s "$d/first.json" "$d/plugins/alpha/resources/provider-neutral.desired-state.json"; then
  ok "a second run over a current tree writes nothing"
else ko "a second run over a current tree writes nothing (rc=$rc)"; fi

# Only the digest values may move: a generator that reformatted the document would make
# every sync PR a whole-file diff that is hard to review.
d=$(fresh)
make_fixture "$d"
cp "$d/plugins/alpha/resources/provider-neutral.desired-state.json" "$d/before.json"
(cd "$d" && "$REFRESH" >/dev/null 2>&1)
changed=$(diff "$d/before.json" "$d/plugins/alpha/resources/provider-neutral.desired-state.json" |
  grep -c '^[<>]')
if [ "$changed" -eq 8 ]; then
  ok "only the four digest lines change (4 removed + 4 added)"
else ko "only the four digest lines change (got $changed changed lines)"; fi

# --- --check reports without writing ---------------------------------------------------
d=$(fresh)
make_fixture "$d"
cp "$d/plugins/alpha/resources/provider-neutral.desired-state.json" "$d/before.json"
(cd "$d" && "$REFRESH" --check >/dev/null 2>&1)
rc=$?
if [ "$rc" -eq 1 ] && cmp -s "$d/before.json" "$d/plugins/alpha/resources/provider-neutral.desired-state.json"; then
  ok "--check reports drift (exit 1) and writes nothing"
else ko "--check reports drift (exit 1) and writes nothing (rc=$rc)"; fi

(cd "$d" && "$REFRESH" >/dev/null 2>&1)
(cd "$d" && "$REFRESH" --check >/dev/null 2>&1)
rc=$?
if [ "$rc" -eq 0 ]; then ok "--check exits 0 on a current tree"; else ko "--check exits 0 on a current tree (got $rc)"; fi

# --- fail closed -----------------------------------------------------------------------
d=$(fresh)
make_fixture "$d"
rm "$d/plugins/alpha/skills/agent-improvement/SKILL.md"
(cd "$d" && "$REFRESH" >"$d/out" 2>&1)
rc=$?
if [ "$rc" -eq 1 ] && grep -q 'pins a file that does not exist' "$d/out"; then
  ok "a digest whose target file is missing fails closed"
else ko "a digest whose target file is missing fails closed (rc=$rc)"; fi

d=$(fresh)
make_fixture "$d"
J="$d/plugins/alpha/resources/provider-neutral.desired-state.json"
jq '.spec.roles["some-other-role"] = {"skillSha256": "'"$ZERO"'"}' "$J" >"$J.tmp" && mv "$J.tmp" "$J"
(cd "$d" && "$REFRESH" >"$d/out" 2>&1)
rc=$?
if [ "$rc" -eq 1 ] && grep -q 'no known source path in this generator' "$d/out"; then
  ok "a skillSha256 on an unmapped role fails closed instead of guessing"
else ko "a skillSha256 on an unmapped role fails closed instead of guessing (rc=$rc)"; fi
if [ "$(jq -r '.spec.roles["some-other-role"].skillSha256' "$J")" = "$ZERO" ]; then
  ok "the unmapped role's digest is left untouched"
else ko "the unmapped role's digest is left untouched"; fi

# A declared digest that nothing resolves must not be silently skipped: exiting 0 there would
# report "every digest is current" over one the generator never examined, which is the same
# shape of failure this generator exists to remove one level up.
d=$(fresh)
make_fixture "$d"
J="$d/plugins/alpha/resources/provider-neutral.desired-state.json"
jq '.spec.source.entrypoint = ""' "$J" >"$J.tmp" && mv "$J.tmp" "$J"
(cd "$d" && "$REFRESH" >"$d/out" 2>&1)
rc=$?
if [ "$rc" -eq 1 ] && grep -q 'entrypointSha256 is declared but entrypoint is empty' "$d/out"; then
  ok "entrypointSha256 with no entrypoint fails closed instead of exiting 0"
else ko "entrypointSha256 with no entrypoint fails closed instead of exiting 0 (rc=$rc)"; fi

d=$(fresh)
make_fixture "$d"
J="$d/plugins/alpha/resources/provider-neutral.desired-state.json"
jq 'del(.spec.source.requiredRuntimeAssets[0].path)' "$J" >"$J.tmp" && mv "$J.tmp" "$J"
(cd "$d" && "$REFRESH" >"$d/out" 2>&1)
rc=$?
if [ "$rc" -eq 1 ] && grep -q 'declares no path' "$d/out"; then
  ok "a runtime asset with a digest but no path fails closed"
else ko "a runtime asset with a digest but no path fails closed (rc=$rc)"; fi

# A missing hasher is an environment failure (exit 2), not a claim that a present file is absent.
d=$(fresh)
make_fixture "$d"
mkdir -p "$d/limited_bin"
for t in bash env jq perl awk find sort cmp dirname; do
  real=$(command -v "$t" 2>/dev/null) && ln -sf "$real" "$d/limited_bin/$t"
done
(cd "$d" && PATH="$d/limited_bin" "$REFRESH" >"$d/out" 2>&1)
rc=$?
if [ "$rc" -eq 2 ] && grep -q 'no SHA-256 program found' "$d/out"; then
  ok "no sha256sum and no shasum exits 2, not a bogus missing-file exit 1"
else ko "no sha256sum and no shasum exits 2, not a bogus missing-file exit 1 (rc=$rc): $(head -1 "$d/out")"; fi

d=$(fresh)
make_fixture "$d"
(cd "$d" && "$REFRESH" --bogus >/dev/null 2>&1)
rc=$?
if [ "$rc" -eq 2 ]; then ok "an unknown flag exits 2"; else ko "an unknown flag exits 2 (got $rc)"; fi
(cd "$d" && "$REFRESH" --check extra >/dev/null 2>&1)
rc=$?
if [ "$rc" -eq 2 ]; then ok "a surplus argument exits 2"; else ko "a surplus argument exits 2 (got $rc)"; fi

# --- the coupling this pair exists for, against the REAL validator ---------------------
# Reproduces the deadlock: a synced skill change the sync workflow cannot follow up on.
d=$(fresh)
tar -cf - -C "$REPO_ROOT" --exclude='./.git' . 2>/dev/null | tar -xf - -C "$d"
SKILL="$d/plugins/agentic-engineering/skills/agent-improvement/SKILL.md"
if [ ! -f "$SKILL" ]; then
  ko "fixture copy carries the bundled agent-improvement skill"
else
  (cd "$d" && ./scripts/validate-manifests.sh >/dev/null 2>&1)
  rc=$?
  if [ "$rc" -eq 0 ]; then ok "the untouched copy validates clean (control)"; else ko "the untouched copy validates clean (control, rc=$rc)"; fi

  # Change valid source without growing a near-budget authored skill.
  perl -pi -e 's/How a meta-engineer/How a test-engineer/' "$SKILL"
  (cd "$d" && ./scripts/validate-manifests.sh >"$d/v1" 2>&1)
  rc=$?
  if [ "$rc" -ne 0 ] && grep -q 'agent-improvement skill digest must match the bundled skill' "$d/v1"; then
    ok "ABLATION: a synced skill change without a refresh still fails the gate"
  else ko "ABLATION: a synced skill change without a refresh still fails the gate (rc=$rc)"; fi

  (cd "$d" && ./scripts/refresh-desired-state-digests.sh >/dev/null 2>&1)
  rc=$?
  if [ "$rc" -eq 0 ]; then ok "the generator refreshes the real resource"; else ko "the generator refreshes the real resource (rc=$rc)"; fi

  if "$REPO_ROOT/node_modules/.bin/prettier" --check --no-config --no-editorconfig --ignore-path /dev/null \
    "$d/plugins/agentic-engineering/resources/provider-neutral.desired-state.json" >/dev/null 2>&1; then
    ok "the generator keeps the refreshed resource in the repository's lint format"
  else
    ko "the refreshed resource should pass Prettier"
  fi

  (cd "$d" && ./scripts/validate-manifests.sh >"$d/v2" 2>&1)
  rc=$?
  if [ "$rc" -eq 0 ]; then
    ok "refresh then validate is clean — the deadlock is resolved without a hand edit"
  else ko "refresh then validate is clean (rc=$rc): $(tail -1 "$d/v2")"; fi
fi

# ---------------------------------------------------------------------------
# Reporting success over a tree it never examined is the exact failure this script
# exists to remove, so it must not commit that failure itself. The enumeration is
# cwd-relative BY DESIGN (the cases above exercise the script against synthetic
# trees), but its `find` runs inside a process substitution whose failure neither
# `set -e` nor the loop's exit status observes. Run where nothing matches, it
# printed "every declared desired-state digest is already current" and exited 0.
# Zero resources is never a clean run.
# ---------------------------------------------------------------------------
d=$(fresh)
out=$(cd "$d" && "$REFRESH" 2>&1)
rc=$?
if [ "$rc" -eq 2 ] && printf '%s' "$out" | grep -Eq 'no \*.desired-state.json resource found|resource inventory failed'; then
  ok "an enumeration matching nothing fails closed instead of reporting success"
else
  ko "an enumeration matching nothing fails closed (rc=$rc): $out"
fi

d=$(fresh)
mkdir -p "$d/plugins"
out=$(cd "$d" && "$REFRESH" --check 2>&1)
rc=$?
if [ "$rc" -eq 2 ]; then
  ok "--check also fails closed on an empty enumeration"
else
  ko "--check also fails closed on an empty enumeration (rc=$rc): $out"
fi

# Complete observations precede every write; a failed valid prefix is not coverage.
real_find=$(command -v find)
real_jq=$(command -v jq)
real_hash=$(command -v shasum)
for boundary in resources roles assets hash declaration; do
  for output in empty partial; do
    d=$(fresh)
    make_fixture "$d"
    cp -R "$d/plugins/alpha" "$d/plugins/beta"
    J="$d/plugins/alpha/resources/provider-neutral.desired-state.json"
    jq '.spec.roles["another-role"]={definitionSha256:.spec.roles["agent-improver"].definitionSha256} |
      .spec.source.requiredRuntimeAssets += [{path:"scripts/another-asset.sh",sha256:.spec.source.requiredRuntimeAssets[0].sha256,executable:true}]' "$J" >"$d/j"
    mv "$d/j" "$J"
    cp "$d/plugins/alpha/agents/agent-improver.agent.md" "$d/plugins/alpha/agents/another-role.agent.md"
    cp "$d/plugins/alpha/scripts/asset.sh" "$d/plugins/alpha/scripts/another-asset.sh"
    # Prove a successful observation has more records than the one-record prefix.
    if [ "$("$real_find" "$d/plugins" -name '*.desired-state.json' | wc -l | tr -d ' ')" != 2 ] ||
      [ "$("$real_jq" '.spec.roles | length' "$J")" != 2 ] ||
      [ "$("$real_jq" '.spec.source.requiredRuntimeAssets | length' "$J")" != 2 ]; then
      ko "failure fixture has two resources, roles and assets"
      continue
    fi
    cp "$J" "$d/before-alpha"
    cp "$d/plugins/beta/resources/provider-neutral.desired-state.json" "$d/before-beta"
    mkdir "$d/bin"
    cat >"$d/bin/find" <<'STUB'
#!/usr/bin/env bash
if [ "$BOUNDARY" = resources ]; then
  if [ "$OUTPUT" = partial ]; then
    case " $* " in *' -print0 '*) printf 'plugins/alpha/resources/provider-neutral.desired-state.json\0' ;; *) printf 'plugins/alpha/resources/provider-neutral.desired-state.json\n' ;; esac | tee "$CAPTURE"
  fi
  exit 7
fi
exec "$REAL_FIND" "$@"
STUB
    cat >"$d/bin/jq" <<'STUB'
#!/usr/bin/env bash
if { [ "$BOUNDARY" = roles ] && [[ "$*" == *to_entries* ]]; } ||
   { [ "$BOUNDARY" = assets ] && [[ "$*" == *'.spec.source.requiredRuntimeAssets[]?'* ]]; } ||
   { [ "$BOUNDARY" = declaration ] && [[ "$*" == *'has("entrypointSha256")'* ]]; }; then
  if [ "$OUTPUT" = partial ]; then
    case " $* " in
      *' -j '*) "$REAL_JQ" "$@" | { IFS= read -r -d '' record || :; printf '%s\0' "$record"; } ;;
      *) "$REAL_JQ" "$@" | { IFS= read -r record || :; printf '%s\n' "$record"; } ;;
    esac | tee "$CAPTURE"
  fi
  exit 7
fi
exec "$REAL_JQ" "$@"
STUB
    cat >"$d/bin/sha256sum" <<'STUB'
#!/usr/bin/env bash
if [ "$BOUNDARY" = hash ] && [ "$#" -gt 0 ] && [[ "$1" == *asset.sh ]]; then
  [ "$OUTPUT" != partial ] || printf '%064d  %s\n' 0 "$1" | tee "$CAPTURE"
  exit 7
fi
exec "$REAL_HASH" -a 256 "$@"
STUB
    chmod +x "$d/bin/"*
    (cd "$d" && PATH="$d/bin:$PATH" BOUNDARY="$boundary" OUTPUT="$output" CAPTURE="$d/prefix" REAL_FIND="$real_find" REAL_JQ="$real_jq" REAL_HASH="$real_hash" "$REFRESH" >"$d/out" 2>&1)
    rc=$?
    prefix_ok=true
    if [ "$output" = partial ]; then
      records=$(tr -cd '\000\n' <"$d/prefix" | wc -c | tr -d ' ')
      [ "$records" = 1 ] || prefix_ok=false
    fi
    if "$prefix_ok" && [ "$rc" -ne 0 ] && cmp -s "$d/before-alpha" "$J" && cmp -s "$d/before-beta" "$d/plugins/beta/resources/provider-neutral.desired-state.json"; then
      ok "failed $boundary $output observation refuses all writes"
    else
      ko "failed $boundary $output observation refused unchanged (rc=$rc)"
    fi
  done
done
for invalid in same-resource later-resource; do
  d=$(fresh)
  make_fixture "$d"
  cp -R "$d/plugins/alpha" "$d/plugins/beta"
  cp "$d/plugins/alpha/resources/provider-neutral.desired-state.json" "$d/before-alpha"
  cp "$d/plugins/beta/resources/provider-neutral.desired-state.json" "$d/before-beta"
  if [ "$invalid" = same-resource ]; then
    rm "$d/plugins/alpha/scripts/asset.sh"
  else
    rm "$d/plugins/beta/scripts/asset.sh"
  fi
  (cd "$d" && "$REFRESH" >"$d/out" 2>&1)
  rc=$?
  if [ "$rc" -ne 0 ] && cmp -s "$d/before-alpha" "$d/plugins/alpha/resources/provider-neutral.desired-state.json" && cmp -s "$d/before-beta" "$d/plugins/beta/resources/provider-neutral.desired-state.json"; then
    ok "invalid $invalid leaves every generated resource unchanged"
  else ko "invalid $invalid leaves every generated resource unchanged (rc=$rc)"; fi
done

# Hyphens and underscores must not collapse distinct role keys onto one jq variable.
d=$(fresh)
make_fixture "$d"
J="$d/plugins/alpha/resources/provider-neutral.desired-state.json"
jq --arg zero "$ZERO" '.spec.roles += {"some-role":{definitionSha256:$zero},"some_role":{definitionSha256:$zero}}' "$J" >"$d/j"
mv "$d/j" "$J"
printf 'hyphen role\n' >"$d/plugins/alpha/agents/some-role.agent.md"
printf 'underscore role\n' >"$d/plugins/alpha/agents/some_role.agent.md"
(cd "$d" && "$REFRESH" >"$d/out" 2>&1)
rc=$?
if [ "$rc" -eq 0 ] &&
  [ "$(field "$d" '.spec.roles["some-role"].definitionSha256')" = "$(sha_norm "$d/plugins/alpha/agents/some-role.agent.md")" ] &&
  [ "$(field "$d" '.spec.roles["some_role"].definitionSha256')" = "$(sha_norm "$d/plugins/alpha/agents/some_role.agent.md")" ]; then
  ok "distinct role keys retain their distinct content digests"
else ko "distinct role keys retain their distinct content digests (rc=$rc)"; fi

# Successful commands still must provide complete NUL framing. A prefix followed
# by an unfinished last record must never authorize any resource write.
for boundary in resources assets; do
  for mode in write check; do
    d=$(fresh)
    make_fixture "$d"
    J="$d/plugins/alpha/resources/provider-neutral.desired-state.json"
    jq '.spec.source.requiredRuntimeAssets += [{path:"scripts/another-asset.sh",sha256:.spec.source.requiredRuntimeAssets[0].sha256,executable:true}]' "$J" >"$d/j"
    mv "$d/j" "$J"
    cp "$d/plugins/alpha/scripts/asset.sh" "$d/plugins/alpha/scripts/another-asset.sh"
    cp -R "$d/plugins/alpha" "$d/plugins/beta"
    cp "$J" "$d/before-alpha"
    cp "$d/plugins/beta/resources/provider-neutral.desired-state.json" "$d/before-beta"
    mkdir "$d/bin"
    cat >"$d/bin/find" <<'STUB'
#!/usr/bin/env bash
if [ "$BOUNDARY" = resources ]; then
  printf 'plugins/alpha/resources/provider-neutral.desired-state.json\0plugins/beta/resources/provider-neutral.desired-state.json'
  exit 0
fi
exec "$REAL_FIND" "$@"
STUB
    cat >"$d/bin/jq" <<'STUB'
#!/usr/bin/env bash
if [ "$BOUNDARY" = assets ] && [[ "$*" == *'.spec.source.requiredRuntimeAssets[]?'* ]]; then
  printf 'scripts/asset.sh\0scripts/another-asset.sh'
  exit 0
fi
exec "$REAL_JQ" "$@"
STUB
    chmod +x "$d/bin/"*
    check_flag=''
    [ "$mode" != check ] || check_flag=--check
    (cd "$d" && PATH="$d/bin:$PATH" BOUNDARY="$boundary" REAL_FIND="$real_find" REAL_JQ="$real_jq" "$REFRESH" ${check_flag:+"$check_flag"} >"$d/out" 2>&1)
    rc=$?
    if [ "$rc" -ne 0 ] && grep -q 'unterminated' "$d/out" &&
      cmp -s "$d/before-alpha" "$J" && cmp -s "$d/before-beta" "$d/plugins/beta/resources/provider-neutral.desired-state.json"; then
      ok "unterminated $boundary $mode inventory refuses every write"
    else
      ko "unterminated $boundary $mode inventory accepted or wrote resources (rc=$rc)"
    fi
  done
done

echo "refresh-desired-state-digests.sh self-test: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
