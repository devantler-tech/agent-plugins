#!/usr/bin/env bash
# Self-test for agent-claim.sh — RED/GREEN coverage of its seventeen traps. Fixtures use a local bare remote + two
# clones; nothing touches a real network remote.
#
# Trap 1 — arbitration works: second non-force push loses; ls-remote shows winner.
# Trap 2 — never judge by push exit status: a piped `push | true` looks like
#          success while verify correctly reports LOST.
# Trap 3 — identical commits collide without a nonce; the helper's nonce makes
#          two acquirers produce distinct shas.
# Trap 4 — unretired claim is a permanent lock; --takeover after lease expiry
#          recovers it, and a third acquirer still loses to the takeover winner.
# Trap 8 — takeover stdout is exactly the acquired SHA; diagnostics stay on stderr.
# Trap 9 — inherited Git dates cannot backdate a fresh claim's lease clock.
# Trap 10 — an uninitialized submodule path must not resolve upward into the
#           parent repository and claim the same-numbered issue there.
# Trap 11 — a failed retire must not report success when its follow-up remote
#           tip query also fails.
# Trap 12 — publication renews ownership with a fresh CAS-protected lease.
# Trap 13 — replacement refs cannot change the tree pushed by a claim commit.
# Trap 14 — production takeover never accepts a lease below two hours.
# Trap 15 — a failed post-push tip query reports UNKNOWN and returns the
#           candidate ownership token for recovery.
# Trap 16 — a commit that lands on a pull request after a stale PR-number tip
#           must not make that tip a permanent lock: takeover names the head the
#           caller re-read, and the helper checks and records it.
# Trap 17 — acquisition, renewal and takeover sign and verify the candidate
#           before any remote mutation; signing failures preserve the prior tip.
set -Eeuo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tool="$script_dir/agent-claim.sh"
chmod +x "$tool"

tmp="$(mktemp -d)"
test_run_finished=0
# bash 3.2 can report a set -e abort inside an EXIT trap as exit 0, so require completion.
# shellcheck disable=SC2317,SC2329 # Invoked indirectly by the EXIT trap.
on_test_exit() {
  local status=$?
  rm -rf "$tmp"
  if [ "${test_run_finished}" != 1 ]; then
    echo "agent-claim.test.sh: aborted before finishing; reporting failure rather than a clean pass" >&2
    [ "${status}" != 0 ] || status=1
    exit "${status}"
  fi
}
trap on_test_exit EXIT

failures=0
pass() { printf 'ok   — %s\n' "$1"; }
fail() {
  printf 'FAIL — %s\n' "$1"
  failures=$((failures + 1))
}

check() {
  local desc="$1" expected="$2" actual="$3"
  if [[ "$expected" == "$actual" ]]; then pass "$desc"; else
    fail "$desc (expected '$expected', got '$actual')"
  fi
}

# ---------------------------------------------------------------------------
# Fixture: bare remote + seed commit, then two clones sharing that remote.
# ---------------------------------------------------------------------------
bare="$tmp/remote.git"
git init --bare --quiet "$bare"

seed="$tmp/seed"
git clone --quiet "$bare" "$seed"
git -C "$seed" config user.email "agent-claim-test@example.com"
git -C "$seed" config user.name "agent-claim-test"
git -C "$seed" config commit.gpgsign false
# One shared parent so trap 3 is reproducible (identical parent + message → same sha).
echo seed >"$seed/README"
git -C "$seed" add README
git -C "$seed" commit --quiet -m "chore: seed"
git -C "$seed" push --quiet origin HEAD:main
# The remote stands in for a forge, which publishes a head for every pull
# request. One is enough for any other number to be shown NOT to be a pull
# request, which a takeover has to establish before it treats a number as an
# issue (trap 16).
git -C "$seed" push --quiet origin HEAD:refs/pull/1/head
git -C "$seed" symbolic-ref HEAD refs/heads/main 2>/dev/null || true
git --git-dir="$bare" symbolic-ref HEAD refs/heads/main

clone_a="$tmp/a"
clone_b="$tmp/b"
clone_c="$tmp/c"
git clone --quiet "$bare" "$clone_a"
git clone --quiet "$bare" "$clone_b"
git clone --quiet "$bare" "$clone_c"
# Disposable SSH signing identity: no host keys, keyring or real remote are used.
ssh-keygen -q -t ed25519 -N '' -C agent-claim-test@example.com -f "$tmp/claim-key"
printf 'agent-claim-test@example.com %s\n' "$(cat "$tmp/claim-key.pub")" >"$tmp/allowed-signers"
for c in "$clone_a" "$clone_b" "$clone_c"; do
  git -C "$c" config user.email "agent-claim-test@example.com"
  git -C "$c" config user.name "agent-claim-test"
  git -C "$c" config commit.gpgsign false
  git -C "$c" config gpg.format ssh
  git -C "$c" config gpg.ssh.program ssh-keygen
  git -C "$c" config user.signingkey "$tmp/claim-key"
  git -C "$c" config gpg.ssh.allowedSignersFile "$tmp/allowed-signers"
done

ISSUE=2302

# ---------------------------------------------------------------------------
# Trap 17 — inspect actual local-remote tips, not the helper's intended flags.
# Removing explicit signing or candidate verification must fail these controls.
# commit.gpgsign=false deliberately remains set: the helper must request signing.
# ---------------------------------------------------------------------------
claim17="$("$tool" acquire 1717 --repo-dir "$clone_a" 2>"$tmp/err-17-acquire")"
tip17="$(git -C "$clone_a" ls-remote origin refs/heads/agent-claim/1717 | awk '{print $1}')"
check "trap17: acquisition publishes its exact candidate" "$claim17" "$tip17"
rc17=0
git -C "$clone_a" verify-commit "$tip17" >/dev/null 2>&1 || rc17=$?
check "trap17: acquired remote tip has a valid signature" 0 "$rc17"
renew17="$("$tool" renew 1717 "$claim17" --repo-dir "$clone_a" 2>"$tmp/err-17-renew")"
tip17="$(git -C "$clone_a" ls-remote origin refs/heads/agent-claim/1717 | awk '{print $1}')"
check "trap17: renewal publishes its exact candidate" "$renew17" "$tip17"
rc17=0
git -C "$clone_a" verify-commit "$tip17" >/dev/null 2>&1 || rc17=$?
check "trap17: renewed remote tip has a valid signature" 0 "$rc17"
"$tool" retire 1717 "$renew17" --repo-dir "$clone_a" >/dev/null 2>&1

printf '' >"$tmp/no-allowed-signers"
cat >"$tmp/invalid-signer" <<'SIGNER'
#!/usr/bin/env bash
for last in "$@"; do :; done
printf 'invalid signature\n' >"$last.sig"
SIGNER
chmod +x "$tmp/invalid-signer"
failure_issue=1718
for failure_mode in missing-key signer-failure untrusted-signature invalid-signature; do
  git -C "$clone_b" config user.signingkey "$tmp/claim-key"
  git -C "$clone_b" config gpg.ssh.program ssh-keygen
  git -C "$clone_b" config gpg.ssh.allowedSignersFile "$tmp/allowed-signers"
  case "$failure_mode" in
  missing-key) git -C "$clone_b" config user.signingkey "$tmp/absent-key" ;;
  signer-failure) git -C "$clone_b" config gpg.ssh.program /usr/bin/false ;;
  untrusted-signature) git -C "$clone_b" config gpg.ssh.allowedSignersFile "$tmp/no-allowed-signers" ;;
  invalid-signature) git -C "$clone_b" config gpg.ssh.program "$tmp/invalid-signer" ;;
  esac
  rc17=0
  "$tool" acquire "$failure_issue" --repo-dir "$clone_b" >"$tmp/out-17-failure" 2>"$tmp/err-17-failure" || rc17=$?
  check "trap17: $failure_mode acquisition fails closed" 2 "$rc17"
  check "trap17: $failure_mode publishes no candidate token" '' "$(cat "$tmp/out-17-failure")"
  failed_tip="$(git -C "$clone_b" ls-remote origin "refs/heads/agent-claim/$failure_issue" | awk '{print $1}')"
  check "trap17: $failure_mode leaves the remote absent" '' "$failed_tip"
  # Remove only a RED fixture's exact tip through the production retirement path.
  if [[ -n "$failed_tip" ]]; then
    "$tool" retire "$failure_issue" "$failed_tip" --repo-dir "$clone_b" >/dev/null 2>&1
  fi
  failure_issue=$((failure_issue + 1))
done
git -C "$clone_b" config user.signingkey "$tmp/claim-key"
git -C "$clone_b" config gpg.ssh.program ssh-keygen
git -C "$clone_b" config gpg.ssh.allowedSignersFile "$tmp/allowed-signers"

held17="$("$tool" acquire 1722 --repo-dir "$clone_b" 2>"$tmp/err-17-held")"
for failure_mode in missing-key untrusted-signature; do
  git -C "$clone_b" config user.signingkey "$tmp/claim-key"
  git -C "$clone_b" config gpg.ssh.allowedSignersFile "$tmp/allowed-signers"
  case "$failure_mode" in
  missing-key) git -C "$clone_b" config user.signingkey "$tmp/absent-key" ;;
  untrusted-signature) git -C "$clone_b" config gpg.ssh.allowedSignersFile "$tmp/no-allowed-signers" ;;
  esac
  rc17=0
  "$tool" renew 1722 "$held17" --repo-dir "$clone_b" >"$tmp/out-17-renew-failure" 2>"$tmp/err-17-renew-failure" || rc17=$?
  check "trap17: $failure_mode renewal exits 2" 2 "$rc17"
  check "trap17: $failure_mode renewal emits no replacement token" '' "$(cat "$tmp/out-17-renew-failure")"
  tip17="$(git -C "$clone_b" ls-remote origin refs/heads/agent-claim/1722 | awk '{print $1}')"
  check "trap17: $failure_mode renewal preserves the held tip" "$held17" "$tip17"
done
"$tool" retire 1722 "$tip17" --repo-dir "$clone_b" >/dev/null 2>&1

parent17="$(git -C "$clone_b" rev-parse origin/main)"
stale17="$(GIT_AUTHOR_DATE=2000-01-01T00:00:00Z GIT_COMMITTER_DATE=2000-01-01T00:00:00Z \
  git -C "$clone_b" commit-tree "$parent17^{tree}" -p "$parent17" -m 'chore: stale local fixture')"
git -C "$clone_b" push --quiet origin "$stale17:refs/heads/agent-claim/1723"
for failure_mode in missing-key untrusted-signature; do
  git -C "$clone_b" config user.signingkey "$tmp/claim-key"
  git -C "$clone_b" config gpg.ssh.allowedSignersFile "$tmp/allowed-signers"
  case "$failure_mode" in
  missing-key) git -C "$clone_b" config user.signingkey "$tmp/absent-key" ;;
  untrusted-signature) git -C "$clone_b" config gpg.ssh.allowedSignersFile "$tmp/no-allowed-signers" ;;
  esac
  rc17=0
  "$tool" acquire 1723 --takeover --repo-dir "$clone_b" >"$tmp/out-17-takeover-failure" 2>"$tmp/err-17-takeover-failure" || rc17=$?
  check "trap17: $failure_mode takeover exits 2" 2 "$rc17"
  check "trap17: $failure_mode takeover emits no candidate token" '' "$(cat "$tmp/out-17-takeover-failure")"
  tip17="$(git -C "$clone_b" ls-remote origin refs/heads/agent-claim/1723 | awk '{print $1}')"
  check "trap17: $failure_mode takeover preserves the stale tip" "$stale17" "$tip17"
done
"$tool" retire 1723 "$tip17" --repo-dir "$clone_b" >/dev/null 2>&1
git -C "$clone_b" config user.signingkey "$tmp/claim-key"
git -C "$clone_b" config gpg.ssh.allowedSignersFile "$tmp/allowed-signers"

# ---------------------------------------------------------------------------
# --unsigned — a team that does not sign commits. No signing key, no signing
# program and no allowed signers: exactly what a default git setup looks like.
# ---------------------------------------------------------------------------
clone_u="$tmp/u"
git clone --quiet "$bare" "$clone_u"
git -C "$clone_u" config user.email "agent-claim-test@example.com"
git -C "$clone_u" config user.name "agent-claim-test"
git -C "$clone_u" config gpg.program /usr/bin/false
rcu=0
"$tool" acquire 1730 --repo-dir "$clone_u" >"$tmp/out-u" 2>"$tmp/err-u" || rcu=$?
check "unsigned: without the option, a missing signature stops the claim" "2 " "$rcu $(cat "$tmp/out-u")"
check "unsigned: the refusal names the option" 1 "$(grep -c -- '--unsigned' "$tmp/err-u")"
claimu="$("$tool" acquire 1730 --unsigned --repo-dir "$clone_u" 2>/dev/null)"
tipu="$(git -C "$clone_u" ls-remote origin refs/heads/agent-claim/1730 | awk '{print $1}')"
check "unsigned: acquisition publishes its candidate" "${claimu:-none}" "$tipu"
check "unsigned: the claim commit carries no signature" 0 \
  "$(git -C "$clone_u" cat-file commit "$tipu" | grep -c '^gpgsig')"
# commit.gpgsign=true signs `git commit`, but the option must win over it here.
git -C "$clone_u" config commit.gpgsign true
rcu=0
"$tool" acquire 1730 --unsigned --repo-dir "$clone_u" >/dev/null 2>&1 || rcu=$?
check "unsigned: a second claim still loses" 1 "$rcu"
rcu=0
"$tool" acquire 1730 --repo-dir "$clone_b" >/dev/null 2>&1 || rcu=$?
check "unsigned: a signed claim loses to an unsigned one" 1 "$rcu"
rcu=0
"$tool" renew 1730 "$claimu" --repo-dir "$clone_u" >"$tmp/out-u" 2>/dev/null || rcu=$?
check "unsigned: renewal needs the option too" "2 " "$rcu $(cat "$tmp/out-u")"
renewu="$("$tool" renew 1730 "$claimu" --unsigned --repo-dir "$clone_u" 2>/dev/null)"
tipu="$(git -C "$clone_u" ls-remote origin refs/heads/agent-claim/1730 | awk '{print $1}')"
check "unsigned: renewal publishes its candidate" "${renewu:-none}" "$tipu"
"$tool" retire 1730 "$renewu" --repo-dir "$clone_u" >/dev/null 2>&1
check "unsigned: retirement removes the claim" "" \
  "$(git -C "$clone_u" ls-remote origin refs/heads/agent-claim/1730)"
for args in "tip 1730" "verify 1730 $claimu" "retire 1730 $claimu" "is-stale 1730"; do
  rcu=0
  # shellcheck disable=SC2086 # Word splitting builds the argument list.
  "$tool" $args --unsigned --repo-dir "$clone_u" >/dev/null 2>&1 || rcu=$?
  check "unsigned: refused with '${args%% *}', which signs nothing" 2 "$rcu"
done

# ---------------------------------------------------------------------------
# Trap 10 — --repo-dir must identify that exact repository root.
#
# Git's -C lookup walks upward from an ordinary directory. An uninitialized
# submodule is such a directory, so without an explicit boundary check the
# helper silently operates on the parent repository and claims the wrong issue.
# ---------------------------------------------------------------------------
ISSUE10=1010
uninitialized_submodule="$clone_a/applications/uninitialized"
mkdir -p "$uninitialized_submodule"
rc_uninitialized=0
"$tool" acquire "$ISSUE10" --repo-dir "$uninitialized_submodule" --remote origin \
  >"$tmp/out-uninitialized" 2>"$tmp/err-uninitialized" || rc_uninitialized=$?
check "trap10: uninitialized submodule path exits 2" "2" "$rc_uninitialized"
parent_claim="$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE10}" | awk '{print $1}')"
check "trap10: uninitialized submodule path leaves parent remote untouched" "" "$parent_claim"
# RED cleanup: before the boundary fix, the helper creates this wrong ref.
if [[ -n "$parent_claim" ]]; then
  git -C "$clone_a" push --quiet --delete origin "agent-claim/${ISSUE10}" >/dev/null 2>&1 || true
fi

# ---------------------------------------------------------------------------
# Trap 1 — A wins, B loses. Tip equals A's sha.
# ---------------------------------------------------------------------------
out_a="$tmp/out-a"
rc_a=0
"$tool" acquire "$ISSUE" --repo-dir "$clone_a" --remote origin >"$out_a" 2>"$tmp/err-a" || rc_a=$?
sha_a="$(tail -n1 "$out_a")"
check "trap1: A acquire exits 0" "0" "$rc_a"
if [[ "$sha_a" =~ ^[0-9a-f]{40}$ ]]; then
  pass "trap1: A printed a full sha"
else
  fail "trap1: A sha missing ($sha_a)"
fi
check "trap1: stdout is exactly the acquired sha" "$sha_a" "$(cat "$out_a")"

rc_b=0
"$tool" acquire "$ISSUE" --repo-dir "$clone_b" --remote origin >"$tmp/out-b" 2>"$tmp/err-b" || rc_b=$?
check "trap1: B acquire exits 1 (lost)" "1" "$rc_b"

tip="$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE}" | awk '{print $1}')"
check "trap1: remote tip equals A's sha" "$sha_a" "$tip"

rc_v=0
"$tool" verify "$ISSUE" "$sha_a" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1 || rc_v=$?
check "trap1: A verify exits 0" "0" "$rc_v"

rc_vb=0
"$tool" verify "$ISSUE" "deadbeefdeadbeefdeadbeefdeadbeefdeadbeef" --repo-dir "$clone_b" --remote origin >/dev/null 2>&1 || rc_vb=$?
check "trap1: B verify of foreign sha exits 1" "1" "$rc_vb"

# ---------------------------------------------------------------------------
# Trap 2 — never judge by push exit status. Simulate the classic
# `git push … | true` shape: the pipeline exits 0 even when the push is a
# no-op / rejection, but verify against B's hoped-for sha still says LOST.
# ---------------------------------------------------------------------------
# B crafts its own claim commit and "pushes" through a pipe that swallows
# the rejection, then checks the tip — the only safe signal.
nonce_b="trap2-fixed-nonce-should-lose"
parent="$(git -C "$clone_b" ls-remote origin HEAD | awk '{print $1}')"
sha_b="$(git -C "$clone_b" commit-tree "${parent}^{tree}" -p "$parent" \
  -m "chore: agent-claim #${ISSUE} nonce=${nonce_b}")"
# Push through a pipe ending in `true`. Temporarily disable only pipefail so
# errexit remains active while the final `true` makes the pipeline itself 0.
set +o pipefail
git -C "$clone_b" push origin "${sha_b}:refs/heads/agent-claim/${ISSUE}" 2>/dev/null | true
pipe_status=("${PIPESTATUS[@]}")
set -o pipefail
push_rc="${pipe_status[0]}"
sink_rc="${pipe_status[1]}"
if ((push_rc != 0)); then
  pass "trap2: rejected push status is nonzero"
else
  fail "trap2: rejected push status is nonzero"
fi
check "trap2: final pipeline command succeeds" "0" "$sink_rc"
# The pipeline as a whole looked successful; assert the tip check is what
# matters, not either status.
rc_trap2=0
"$tool" verify "$ISSUE" "$sha_b" --repo-dir "$clone_b" --remote origin >/dev/null 2>&1 || rc_trap2=$?
check "trap2: verify rejects B's sha even after a pipe-masked push" "1" "$rc_trap2"
tip_after="$(git -C "$clone_b" ls-remote origin "refs/heads/agent-claim/${ISSUE}" | awk '{print $1}')"
check "trap2: tip still A's (pipe push did not steal the claim)" "$sha_a" "$tip_after"
# Sanity: document that a bare push status alone is not the verdict we use.
pass "trap2: push_rc_observed=${push_rc} (ignored by protocol; tip compare is authoritative)"

# ---------------------------------------------------------------------------
# Trap 3 — without a nonce, identical commits collide. Prove the collision
# first (RED), then prove the helper's nonce avoids it (GREEN).
# ---------------------------------------------------------------------------
# Fresh issue number so we start from an empty claim ref.
ISSUE3=9303
parent3="$(git -C "$clone_a" ls-remote origin HEAD | awk '{print $1}')"
# Same author, same message, same parent, same second → identical sha.
export GIT_AUTHOR_NAME="agent-claim-test"
export GIT_AUTHOR_EMAIL="agent-claim-test@example.com"
export GIT_COMMITTER_NAME="agent-claim-test"
export GIT_COMMITTER_EMAIL="agent-claim-test@example.com"
export GIT_AUTHOR_DATE="2026-07-20T12:00:00Z"
export GIT_COMMITTER_DATE="2026-07-20T12:00:00Z"
fixed_msg="chore: agent-claim #${ISSUE3}"
sha_left="$(git -C "$clone_a" commit-tree "${parent3}^{tree}" -p "$parent3" -m "$fixed_msg")"
sha_right="$(git -C "$clone_b" commit-tree "${parent3}^{tree}" -p "$parent3" -m "$fixed_msg")"
check "trap3 RED: identical inputs produce identical sha" "$sha_left" "$sha_right"
# Both pushes of the SAME sha succeed (fast-forward / identical update) — the
# silent double-win that made arbitration between agents fail.
git -C "$clone_a" push --quiet origin "${sha_left}:refs/heads/agent-claim/${ISSUE3}"
git -C "$clone_b" push --quiet origin "${sha_right}:refs/heads/agent-claim/${ISSUE3}"
tip3="$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE3}" | awk '{print $1}')"
check "trap3 RED: both writers see the tip as 'theirs'" "$sha_left" "$tip3"
# Clean up the RED fixture before the GREEN run.
git -C "$clone_a" push --quiet origin ":agent-claim/${ISSUE3}"

# GREEN: helper acquire twice with the same issue, parent, author and timestamp
# still produces distinct SHAs because the helper supplies fresh entropy.
export GIT_AUTHOR_DATE="2026-07-20T12:00:00Z"
export GIT_COMMITTER_DATE="2026-07-20T12:00:00Z"
ISSUE3G=9304
rc_a3=0
out_a3="$tmp/out-a3"
"$tool" acquire "$ISSUE3G" --repo-dir "$clone_a" --remote origin >"$out_a3" 2>"$tmp/err-a3" || rc_a3=$?
sha_a3="$(tail -n1 "$out_a3")"
check "trap3 GREEN: first acquire exits 0" "0" "$rc_a3"
rc_b3=0
"$tool" acquire "$ISSUE3G" --repo-dir "$clone_b" --remote origin >"$tmp/out-b3" 2>"$tmp/err-b3" || rc_b3=$?
check "trap3 GREEN: second acquire exits 1" "1" "$rc_b3"
check "trap3 GREEN: winner tip stable at first sha" "$sha_a3" \
  "$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE3G}" | awk '{print $1}')"
"$tool" retire "$ISSUE3G" "$sha_a3" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1
rc_a3_again=0
sha_a3_again="$("$tool" acquire "$ISSUE3G" --repo-dir "$clone_a" --remote origin 2>/dev/null)" || rc_a3_again=$?
check "trap3 GREEN: same helper claim reacquires successfully" "0" "$rc_a3_again"
if [[ "$sha_a3_again" != "$sha_a3" ]]; then
  pass "trap3 GREEN: helper entropy changes the claim sha under fixed metadata"
else
  fail "trap3 GREEN: helper reused a claim sha under fixed metadata"
fi
"$tool" retire "$ISSUE3G" "$sha_a3_again" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1
unset GIT_AUTHOR_DATE GIT_COMMITTER_DATE

# A caller's inherited Git dates must not backdate the helper's fresh lease
# commit. Otherwise a winner can look stale while it is still actively building.
ISSUE9=9306
export GIT_AUTHOR_DATE="2020-01-01T00:00:00Z"
export GIT_COMMITTER_DATE="2020-01-01T00:00:00Z"
sha_9="$("$tool" acquire "$ISSUE9" --repo-dir "$clone_a" --remote origin 2>/dev/null)"
rc_9=0
"$tool" is-stale "$ISSUE9" --repo-dir "$clone_a" --remote origin --lease-hours 2 \
  >/dev/null 2>&1 || rc_9=$?
check "trap9: inherited Git dates do not make a fresh claim stale" "1" "$rc_9"
"$tool" retire "$ISSUE9" "$sha_9" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1
unset GIT_AUTHOR_DATE GIT_COMMITTER_DATE

# A controlled entropy-tool failure reaches nonce generation and must fail
# closed with the helper's usage/safety exit, leaving no claim ref behind.
entropy_shim="$tmp/entropy-shim"
mkdir -p "$entropy_shim"
cat >"$entropy_shim/od" <<'SHIM'
#!/usr/bin/env bash
exit 1
SHIM
chmod +x "$entropy_shim/od"
ISSUE3E=9305
rc_entropy=0
PATH="$entropy_shim:$PATH" "$tool" acquire "$ISSUE3E" --repo-dir "$clone_a" --remote origin \
  >"$tmp/out-entropy" 2>"$tmp/err-entropy" || rc_entropy=$?
check "trap3 GREEN: unavailable entropy exits 2" "2" "$rc_entropy"
check "trap3 GREEN: unavailable entropy leaves no claim" "" \
  "$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE3E}" | awk '{print $1}')"

# ---------------------------------------------------------------------------
# Trap 4 — unretired claim locks forever; stale takeover recovers; third loses.
# ---------------------------------------------------------------------------
ISSUE4=9404
# A acquires then "crashes" (no retire).
rc_a4=0
out_a4="$tmp/out-a4"
"$tool" acquire "$ISSUE4" --repo-dir "$clone_a" --remote origin >"$out_a4" 2>"$tmp/err-a4" || rc_a4=$?
sha_a4="$(tail -n1 "$out_a4")"
check "trap4: A acquire exits 0" "0" "$rc_a4"

# B tries immediately — refused (live lease).
rc_b4=0
"$tool" acquire "$ISSUE4" --repo-dir "$clone_b" --remote origin --takeover --lease-hours 2 \
  >"$tmp/out-b4" 2>"$tmp/err-b4" || rc_b4=$?
check "trap4: B takeover within lease exits 1" "1" "$rc_b4"
check "trap4: tip still A's after refused takeover" "$sha_a4" \
  "$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE4}" | awk '{print $1}')"

# Production must not expose the zero-hour shortcut the old fixture used.
rc_lease0=0
"$tool" acquire "$ISSUE4" --repo-dir "$clone_b" --remote origin --takeover --lease-hours 0 \
  >"$tmp/out-lease0" 2>"$tmp/err-lease0" || rc_lease0=$?
check "trap14: zero-hour production takeover exits 2" "2" "$rc_lease0"
check "trap14: rejected lease override leaves the live holder intact" "$sha_a4" \
  "$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE4}" | awk '{print $1}')"

# Reset the fixture and install a genuinely old claim commit. This tests the
# production two-hour path without an unsafe test-only CLI bypass.
git -C "$clone_a" push --quiet --delete origin "agent-claim/${ISSUE4}" >/dev/null 2>&1 || true
if old_claim_time="$(date -u -v-3H '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null)"; then
  :
else
  old_claim_time="$(date -u -d '3 hours ago' '+%Y-%m-%dT%H:%M:%SZ')"
fi
parent4="$(git -C "$clone_a" rev-parse HEAD)"
sha_a4="$(GIT_AUTHOR_DATE="$old_claim_time" GIT_COMMITTER_DATE="$old_claim_time" \
  git -C "$clone_a" commit-tree "${parent4}^{tree}" -p "$parent4" \
  -m "chore: stale agent-claim #${ISSUE4}")"
git -C "$clone_a" push --quiet origin "${sha_a4}:refs/heads/agent-claim/${ISSUE4}"

# B takes over the genuinely expired tip with the fixed production lease.
rc_b4b=0
out_b4b="$tmp/out-b4b"
"$tool" acquire "$ISSUE4" --repo-dir "$clone_b" --remote origin --takeover --lease-hours 2 \
  >"$out_b4b" 2>"$tmp/err-b4b" || rc_b4b=$?
sha_b4="$(tail -n1 "$out_b4b")"
check "trap4: B stale takeover exits 0" "0" "$rc_b4b"
check "trap8: takeover stdout is exactly the acquired sha" "$sha_b4" "$(cat "$out_b4b")"
check "trap4: tip equals B after takeover" "$sha_b4" \
  "$(git -C "$clone_b" ls-remote origin "refs/heads/agent-claim/${ISSUE4}" | awk '{print $1}')"
if [[ "$sha_b4" != "$sha_a4" ]]; then
  pass "trap4: takeover sha differs from crashed A's"
else
  fail "trap4: takeover reused A's sha"
fi

# C still loses to B.
rc_c4=0
"$tool" acquire "$ISSUE4" --repo-dir "$clone_c" --remote origin >"$tmp/out-c4" 2>"$tmp/err-c4" || rc_c4=$?
check "trap4: C acquire exits 1 (lost to B)" "1" "$rc_c4"
check "trap4: tip still B's after C loses" "$sha_b4" \
  "$(git -C "$clone_c" ls-remote origin "refs/heads/agent-claim/${ISSUE4}" | awk '{print $1}')"

# A stale holder must not be able to retire B's replacement claim. Retirement
# is ownership-sensitive: the acquired SHA, not merely the currently observed
# remote tip, is the authority to delete.
rc_stale_r=0
"$tool" retire "$ISSUE4" "$sha_a4" --repo-dir "$clone_a" --remote origin \
  >"$tmp/out-stale-r4" 2>"$tmp/err-stale-r4" || rc_stale_r=$?
check "trap4: stale holder retire exits 1 (lost ownership)" "1" "$rc_stale_r"
check "trap4: stale holder cannot erase takeover winner" "$sha_b4" \
  "$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE4}" | awk '{print $1}')"

# The actual holder can retire when it supplies the SHA returned by acquire.
rc_owned_r=0
"$tool" retire "$ISSUE4" "$sha_b4" --repo-dir "$clone_b" --remote origin \
  >"$tmp/out-owned-r4" 2>"$tmp/err-owned-r4" || rc_owned_r=$?
check "trap4: holder retire with acquired sha exits 0" "0" "$rc_owned_r"
check "trap4: holder retire removes its own claim" "" \
  "$(git -C "$clone_b" ls-remote origin "refs/heads/agent-claim/${ISSUE4}" | awk '{print $1}')"

# Retire is idempotent and clears the lock.
rc_r=0
"$tool" retire "$ISSUE4" "$sha_b4" --repo-dir "$clone_b" --remote origin >/dev/null 2>&1 || rc_r=$?
check "trap4: retire exits 0" "0" "$rc_r"
tip_gone="$(git -C "$clone_b" ls-remote origin "refs/heads/agent-claim/${ISSUE4}" | awk '{print $1}')"
check "trap4: tip absent after retire" "" "$tip_gone"
rc_r2=0
"$tool" retire "$ISSUE4" "$sha_b4" --repo-dir "$clone_b" --remote origin >/dev/null 2>&1 || rc_r2=$?
check "trap4: retire is idempotent" "0" "$rc_r2"

# ---------------------------------------------------------------------------
# Entropy fail-closed: if /dev/urandom were unreadable the helper must exit 2.
# We cannot unmount /dev/urandom here; instead assert the nonce function's
# contract by checking the script refuses a non-integer issue (usage fail-closed).
# ---------------------------------------------------------------------------
# --help prints the usage block and exits 0 on BSD userlands too: a GNU-only
# `head -n -1` made it print nothing and exit 1 on macOS under pipefail.
rc_help=0
out_help="$tmp/out-help"
"$tool" --help >"$out_help" 2>&1 || rc_help=$?
check "usage: --help exits 0" "0" "$rc_help"
check "usage: --help prints the acquire synopsis" "1" \
  "$(grep -c '^  agent-claim.sh acquire <issue>' "$out_help" || true)"
check "usage: --help stops before the exit codes" "0" \
  "$(grep -c 'Exit codes:' "$out_help" || true)"
rc_bad=0
"$tool" acquire not-a-number --repo-dir "$clone_a" --remote origin >/dev/null 2>&1 || rc_bad=$?
check "usage: non-integer issue exits 2" "2" "$rc_bad"
rc_zero=0
out_zero="$tmp/out-zero"
"$tool" acquire 0 --repo-dir "$clone_a" --remote origin >"$out_zero" 2>"$tmp/err-zero" || rc_zero=$?
check "usage: zero issue exits 2" "2" "$rc_zero"
zero_sha="$(tail -n1 "$out_zero")"
if [[ "$zero_sha" =~ ^[0-9a-f]{40}$ ]]; then
  "$tool" retire 0 "$zero_sha" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1 || true
fi

# ---------------------------------------------------------------------------
# Trap 5 — a delete must be a COMPARE-and-delete.
#
# Between observing a tip and deleting it, a rival can retire and reacquire the
# claim. An unconditional delete erases that fresh holder, so both agents come
# away believing they hold it — the exact double-win the ref exists to prevent.
# ---------------------------------------------------------------------------
ISSUE5=5005
claim5="refs/heads/agent-claim/${ISSUE5}"

sha_a5="$("$tool" acquire "$ISSUE5" --repo-dir "$clone_a" --remote origin 2>/dev/null | tail -1)"
check "trap5: first acquire wins" "$sha_a5" "$(git -C "$clone_a" ls-remote origin "$claim5" | awk '{print $1}')"

# The rival retires and immediately reacquires — a legitimate, fresh claim.
"$tool" retire "$ISSUE5" "$sha_a5" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1
sha_b5="$("$tool" acquire "$ISSUE5" --repo-dir "$clone_b" --remote origin 2>/dev/null | tail -1)"
check "trap5: rival reacquires after retire" "$sha_b5" "$(git -C "$clone_b" ls-remote origin "$claim5" | awk '{print $1}')"

# Now a takeover that observed the ORIGINAL tip tries to delete. Its expectation
# is stale, so it must fail closed and leave the rival's claim standing.
git -C "$clone_a" fetch --quiet origin 2>/dev/null || true
rc_cas=0
git -C "$clone_a" push --quiet --force-with-lease="agent-claim/${ISSUE5}:${sha_a5}" \
  origin ":agent-claim/${ISSUE5}" >/dev/null 2>&1 || rc_cas=$?
if ((rc_cas != 0)); then
  pass "trap5: compare-and-delete against a stale tip is refused"
else
  fail "trap5: compare-and-delete against a stale tip is refused (it succeeded)"
fi
check "trap5: rival's claim survives the stale delete" "$sha_b5" \
  "$(git -C "$clone_b" ls-remote origin "$claim5" | awk '{print $1}')"

# The holder's own retire observes the current tip, so it still succeeds.
rc_r5=0
"$tool" retire "$ISSUE5" "$sha_b5" --repo-dir "$clone_b" --remote origin >/dev/null 2>&1 || rc_r5=$?
check "trap5: the real holder can still retire" "0" "$rc_r5"
check "trap5: claim is gone after the holder's retire" "" \
  "$(git -C "$clone_b" ls-remote origin "$claim5" | awk '{print $1}')"

# ---------------------------------------------------------------------------
# Trap 5b — the same guard, exercised THROUGH THE TOOL.
#
# Trap 5 above proves git's compare-and-delete primitive; it does not prove the
# helper uses it. A `git` shim races a rival tip into place at the exact moment
# the helper issues its delete, which is the interleaving the fix defends and
# the one no fixture can produce by ordering alone.
# ---------------------------------------------------------------------------
ISSUE5B=5015
claim5b="refs/heads/agent-claim/${ISSUE5B}"
real_git="$(command -v git)"

sha_a5b="$("$tool" acquire "$ISSUE5B" --repo-dir "$clone_a" --remote origin 2>/dev/null | tail -1)"
rival5b="$(git -C "$clone_b" commit-tree "HEAD^{tree}" -p HEAD -m "chore: rival reacquire ${ISSUE5B}")"

shim_dir="$tmp/shim"
mkdir -p "$shim_dir"
retire_tmp="$tmp/retire-tmp"
mkdir -p "$retire_tmp"
cat >"$shim_dir/git" <<SHIM
#!/usr/bin/env bash
# Delegates to real git, but the first time it sees the claim delete it lets a
# rival replace the tip first — simulating a retire+reacquire landing inside the
# helper's observe→delete window.
raced=0
for a in "\$@"; do
  case "\$a" in ":agent-claim/${ISSUE5B}"|":${claim5b}") raced=1 ;; esac
done
if [[ "\$raced" -eq 1 && ! -f "$tmp/shim.fired" ]]; then
  if compgen -G "$retire_tmp/agent-claim-retire.*" >/dev/null; then
    : > "$tmp/retire-tmp-seen"
  fi
  : > "$tmp/shim.fired"
  "$real_git" -C "$clone_b" push --quiet --force origin "${rival5b}:${claim5b}" >/dev/null 2>&1
fi
exec "$real_git" "\$@"
SHIM
chmod +x "$shim_dir/git"

rc_race=0
TMPDIR="$retire_tmp" PATH="$shim_dir:$PATH" "$tool" retire "$ISSUE5B" "$sha_a5b" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1 || rc_race=$?
if [[ -f "$tmp/shim.fired" ]]; then
  pass "trap5b: fixture — the race actually fired inside the helper"
else
  fail "trap5b: fixture — the race never fired (shim did not intercept the delete)"
fi
if ((rc_race != 0)); then
  pass "trap5b: helper's delete fails closed when the tip moved under it"
else
  fail "trap5b: helper's delete fails closed when the tip moved under it (it succeeded)"
fi
check "trap5b: the rival's fresh claim survives" "$rival5b" \
  "$(git -C "$clone_b" ls-remote origin "$claim5b" | awk '{print $1}')"
if [[ -f "$tmp/retire-tmp-seen" ]]; then
  pass "trap5b: retire stderr uses a private mktemp file"
else
  fail "trap5b: retire stderr uses a private mktemp file"
fi
check "trap5b: retire temp file is removed after failure" "" \
  "$(find "$retire_tmp" -type f -name 'agent-claim-retire.*' -print -quit)"
git -C "$clone_b" push --quiet --delete origin "$claim5b" >/dev/null 2>&1 || true
unset sha_a5b

# ---------------------------------------------------------------------------
# Trap 6 — the claim parent must be a LOCAL object.
#
# The remote default advances independently of this checkout (routine for a
# pinned submodule). Naming a SHA this clone has never fetched makes
# `commit-tree -p` exit 128 with `not a valid object`, so acquisition becomes
# impossible exactly when the remote is busiest.
# ---------------------------------------------------------------------------
ISSUE6=6006
# clone_b pushes a commit clone_a has never seen.
echo "remote-only change" >>"$clone_b/README"
git -C "$clone_b" add README
git -C "$clone_b" commit --quiet -m "chore: remote-only advance"
git -C "$clone_b" push --quiet origin HEAD:main

remote_head="$(git -C "$clone_a" ls-remote origin HEAD | awk '{print $1; exit}')"
if git -C "$clone_a" cat-file -e "${remote_head}^{commit}" 2>/dev/null; then
  fail "trap6: fixture invalid — clone_a already has the remote-only commit"
else
  pass "trap6: fixture — remote tip is absent locally"
fi

rc_acq6=0
sha_a6="$("$tool" acquire "$ISSUE6" --repo-dir "$clone_a" --remote origin 2>/dev/null | tail -1)" || rc_acq6=$?
check "trap6: acquire succeeds against an unfetched remote tip" "0" "$rc_acq6"
check "trap6: the claim tip is ours" "$sha_a6" \
  "$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE6}" | awk '{print $1}')"
"$tool" retire "$ISSUE6" "$sha_a6" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1 || true

# ---------------------------------------------------------------------------
# Trap 7 — a rejected create with no competing tip is a capability/service
# failure, not a lost race. A pre-receive hook rejects only this issue ref so
# the real push and remote-tip behavior remain under test.
# ---------------------------------------------------------------------------
ISSUE7=7007
hook="$bare/hooks/pre-receive"
cat >"$hook" <<'HOOK'
#!/usr/bin/env bash
while read -r _old _new ref; do
  if [[ "$ref" == "refs/heads/agent-claim/7007" ]]; then
    echo "claim namespace denied" >&2
    exit 1
  fi
done
exit 0
HOOK
chmod +x "$hook"

rc_denied=0
"$tool" acquire "$ISSUE7" --repo-dir "$clone_a" --remote origin \
  >"$tmp/out-denied7" 2>"$tmp/err-denied7" || rc_denied=$?
check "trap7: rejected push with no winner exits 2" "2" "$rc_denied"
if grep -q "FAILED" "$tmp/err-denied7"; then
  pass "trap7: rejected push is reported as capability/service failure"
else
  fail "trap7: rejected push is reported as capability/service failure"
fi
check "trap7: rejected push leaves no competing claim tip" "" \
  "$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE7}" | awk '{print $1}')"
rm -f "$hook"

# ---------------------------------------------------------------------------
# Trap 11 — failed delete + failed confirmation is UNKNOWN, never retired.
#
# A transient transport failure can reject the compare-and-delete and then make
# the follow-up ls-remote fail too. Empty output from that failed query does not
# prove absence; the helper must fail closed so the caller retries cleanup.
# ---------------------------------------------------------------------------
ISSUE11=1111
sha_11="$("$tool" acquire "$ISSUE11" --repo-dir "$clone_a" --remote origin 2>/dev/null)"
shim_dir_11="$tmp/shim-11"
mkdir -p "$shim_dir_11"
real_git_11="$(command -v git)"
cat >"$shim_dir_11/git" <<SHIM
#!/usr/bin/env bash
for arg in "\$@"; do
  if [[ "\$arg" == ":agent-claim/${ISSUE11}" || "\$arg" == ":refs/heads/agent-claim/${ISSUE11}" ]]; then
    : > "$tmp/trap11-delete-failed"
    echo "simulated delete transport failure" >&2
    exit 1
  fi
done
if [[ -f "$tmp/trap11-delete-failed" ]]; then
  for arg in "\$@"; do
    if [[ "\$arg" == "ls-remote" ]]; then
      echo "simulated tip query transport failure" >&2
      exit 1
    fi
  done
fi
exec "$real_git_11" "\$@"
SHIM
chmod +x "$shim_dir_11/git"

rc_11=0
PATH="$shim_dir_11:$PATH" "$tool" retire "$ISSUE11" "$sha_11" \
  --repo-dir "$clone_a" --remote origin >"$tmp/out-11" 2>"$tmp/err-11" || rc_11=$?
check "trap11: failed delete plus failed tip query exits 2" "2" "$rc_11"
check "trap11: unknown retirement leaves the claim intact" "$sha_11" \
  "$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE11}" | awk '{print $1}')"
"$tool" retire "$ISSUE11" "$sha_11" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1

# ---------------------------------------------------------------------------
# Trap 12 — renew atomically refreshes an expired ownership token.
# ---------------------------------------------------------------------------
ISSUE12=1212
parent12="$(git -C "$clone_a" rev-parse HEAD)"
sha_old12="$(GIT_AUTHOR_DATE="$old_claim_time" GIT_COMMITTER_DATE="$old_claim_time" \
  git -C "$clone_a" commit-tree "${parent12}^{tree}" -p "$parent12" \
  -m "chore: stale agent-claim #${ISSUE12}")"
git -C "$clone_a" push --quiet origin "${sha_old12}:refs/heads/agent-claim/${ISSUE12}"
rc_renew12=0
out_renew12="$tmp/out-renew12"
"$tool" renew "$ISSUE12" "$sha_old12" --repo-dir "$clone_a" --remote origin \
  >"$out_renew12" 2>"$tmp/err-renew12" || rc_renew12=$?
sha_new12="$(tail -n1 "$out_renew12")"
check "trap12: expired holder renew exits 0" "0" "$rc_renew12"
if [[ "$sha_new12" =~ ^[0-9a-f]{40}$ && "$sha_new12" != "$sha_old12" ]]; then
  pass "trap12: renew returns a fresh full ownership sha"
else
  fail "trap12: renew returns a fresh full ownership sha"
fi
check "trap12: renewed sha is the remote tip" "$sha_new12" \
  "$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE12}" | awk '{print $1}')"
rc_stale12=0
"$tool" is-stale "$ISSUE12" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1 || rc_stale12=$?
check "trap12: renewed lease is live" "1" "$rc_stale12"
rc_old12=0
"$tool" retire "$ISSUE12" "$sha_old12" --repo-dir "$clone_a" --remote origin \
  >/dev/null 2>&1 || rc_old12=$?
check "trap12: pre-renew token cannot retire the renewed claim" "1" "$rc_old12"
if [[ "$sha_new12" =~ ^[0-9a-f]{40}$ ]]; then
  "$tool" retire "$ISSUE12" "$sha_new12" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1 || true
else
  git -C "$clone_a" push --quiet --delete origin "agent-claim/${ISSUE12}" >/dev/null 2>&1 || true
fi

# ---------------------------------------------------------------------------
# Trap 13 — local replacement refs cannot alter coordination commit bytes.
# ---------------------------------------------------------------------------
ISSUE13=1313
git -C "$clone_a" fetch --quiet origin HEAD
parent13="$(git -C "$clone_a" --no-replace-objects rev-parse FETCH_HEAD)"
parent_tree13="$(git -C "$clone_a" --no-replace-objects rev-parse "${parent13}^{tree}")"
secret_blob13="$(printf 'must-not-be-pushed\n' | git -C "$clone_a" hash-object -w --stdin)"
secret_tree13="$(printf '100644 blob %s\tSECRET\n' "$secret_blob13" | git -C "$clone_a" mktree)"
replacement13="$(git -C "$clone_a" commit-tree "$secret_tree13" -p "$parent13" \
  -m 'chore: local replacement trap')"
git -C "$clone_a" replace "$parent13" "$replacement13"
sha_13="$("$tool" acquire "$ISSUE13" --repo-dir "$clone_a" --remote origin 2>/dev/null)"
claim_tree13="$(git -C "$clone_a" --no-replace-objects rev-parse "${sha_13}^{tree}")"
check "trap13: claim tree ignores the local replacement" "$parent_tree13" "$claim_tree13"
check "trap13: replacement-only secret is absent from claim tree" "" \
  "$(git -C "$clone_a" --no-replace-objects ls-tree -r --name-only "$sha_13" | grep -Fx 'SECRET' || true)"
if git --git-dir="$bare" cat-file -e "$secret_blob13" 2>/dev/null; then
  fail "trap13: replacement-only secret object was uploaded to the remote"
else
  pass "trap13: replacement-only secret object was not uploaded to the remote"
fi
"$tool" retire "$ISSUE13" "$sha_13" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1
git -C "$clone_a" replace -d "$parent13" >/dev/null

# ---------------------------------------------------------------------------
# Trap 15 — a post-push query outage preserves the candidate token.
# ---------------------------------------------------------------------------
ISSUE15=1515
shim_dir_15="$tmp/shim-15"
mkdir -p "$shim_dir_15"
real_git_15="$(command -v git)"
cat >"$shim_dir_15/git" <<SHIM
#!/usr/bin/env bash
is_claim_create=0
for arg in "\$@"; do
  if [[ "\$arg" =~ ^[0-9a-f]{40}:refs/heads/agent-claim/${ISSUE15}$ ]]; then
    is_claim_create=1
  fi
done
if [[ "\$is_claim_create" -eq 1 ]]; then
  "$real_git_15" "\$@"
  rc=\$?
  if [[ "\$rc" -eq 0 ]]; then : > "$tmp/trap15-pushed"; fi
  exit "\$rc"
fi
if [[ -f "$tmp/trap15-pushed" ]]; then
  for arg in "\$@"; do
    if [[ "\$arg" == "ls-remote" ]]; then
      echo "simulated post-push tip query failure" >&2
      exit 1
    fi
  done
fi
exec "$real_git_15" "\$@"
SHIM
chmod +x "$shim_dir_15/git"

rc_15=0
PATH="$shim_dir_15:$PATH" "$tool" acquire "$ISSUE15" --repo-dir "$clone_a" --remote origin \
  >"$tmp/out-15" 2>"$tmp/err-15" || rc_15=$?
candidate_15="$(tail -n1 "$tmp/out-15")"
check "trap15: post-push tip query failure exits 2" "2" "$rc_15"
if [[ "$candidate_15" =~ ^[0-9a-f]{40}$ ]]; then
  pass "trap15: UNKNOWN returns the candidate ownership token"
else
  fail "trap15: UNKNOWN returns the candidate ownership token"
fi
actual_15="$(git -C "$clone_a" ls-remote origin "refs/heads/agent-claim/${ISSUE15}" | awk '{print $1}')"
check "trap15: candidate token can recover the live remote claim" "$actual_15" "$candidate_15"
if grep -q 'UNKNOWN' "$tmp/err-15"; then
  pass "trap15: post-push outage has an explicit UNKNOWN diagnostic"
else
  fail "trap15: post-push outage has an explicit UNKNOWN diagnostic"
fi
if [[ "$actual_15" =~ ^[0-9a-f]{40}$ ]]; then
  "$tool" retire "$ISSUE15" "$actual_15" --repo-dir "$clone_a" --remote origin >/dev/null 2>&1
fi

# ---------------------------------------------------------------------------
# Trap 16 — a commit on the pull request after a stale PR-number tip must not
# make that tip a permanent lock.
#
# Claim protocol rule 6 used to allow takeover of an `agent-claim/<pr-number>`
# tip only while no commit on the pull request was newer than the tip, reading
# a newer commit as "the holder delivered and only failed to retire". A commit
# the holder never made — an "Update branch" merge of the base — satisfied that
# too, and then nothing could take the tip over or clear it until the pull
# request closed. Takeover of a pull-request number is now gated on the caller
# naming the head it re-read: the helper compares it with the remote's
# refs/pull/<n>/head, which is how the forge publishes a pull request's head,
# and records it in the claim commit.
# ---------------------------------------------------------------------------
ISSUE16=1616
claim16="refs/heads/agent-claim/${ISSUE16}"
pull16="refs/pull/${ISSUE16}/head"
tip16() { git -C "$clone_c" ls-remote origin "$claim16" | awk '{print $1}'; }

if older_time="$(date -u -v-4H '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null)"; then
  :
else
  older_time="$(date -u -d '4 hours ago' '+%Y-%m-%dT%H:%M:%SZ')"
fi
base16="$(git -C "$clone_b" rev-parse HEAD)"
# The pull request's head as the holder last saw it, older than the claim.
head16_v1="$(GIT_AUTHOR_DATE="$older_time" GIT_COMMITTER_DATE="$older_time" \
  git -C "$clone_b" commit-tree "${base16}^{tree}" -p "$base16" -m "feat: the pull request's work")"
git -C "$clone_b" push --quiet origin "${head16_v1}:${pull16}"
# The holder claimed the pull request three hours ago and never retired.
stale16="$(GIT_AUTHOR_DATE="$old_claim_time" GIT_COMMITTER_DATE="$old_claim_time" \
  git -C "$clone_b" commit-tree "${base16}^{tree}" -p "$base16" \
  -m "chore: stale agent-claim #${ISSUE16}")"
git -C "$clone_b" push --quiet origin "${stale16}:${claim16}"
# Afterwards a commit the holder did not make lands on the pull request.
head16_v2="$(git -C "$clone_b" commit-tree "${base16}^{tree}" -p "$head16_v1" -p "$base16" \
  -m "Merge branch 'main' into the pull request")"
git -C "$clone_b" push --quiet origin "${head16_v2}:${pull16}"

if (($(git -C "$clone_b" log -1 --format=%ct "$head16_v2") > $(git -C "$clone_b" log -1 --format=%ct "$stale16"))); then
  pass "trap16: fixture — a commit landed on the pull request after the stale tip"
else
  fail "trap16: fixture — a commit landed on the pull request after the stale tip"
fi
rc_16_stale=0
"$tool" is-stale "$ISSUE16" --repo-dir "$clone_c" --remote origin >/dev/null 2>&1 || rc_16_stale=$?
check "trap16: fixture — the tip is past its lease" "0" "$rc_16_stale"
rc_16_plain=0
"$tool" acquire "$ISSUE16" --repo-dir "$clone_c" --remote origin >/dev/null 2>&1 || rc_16_plain=$?
check "trap16: a plain acquire still loses to the leftover tip" "1" "$rc_16_plain"

# Takeover of a pull-request number must name the head the caller re-read.
rc_16_nohead=0
"$tool" acquire "$ISSUE16" --repo-dir "$clone_c" --remote origin --takeover \
  >"$tmp/out-16-nohead" 2>"$tmp/err-16-nohead" || rc_16_nohead=$?
check "trap16: takeover of a pull-request number without --pr-head exits 2" "2" "$rc_16_nohead"
check "trap16: takeover without --pr-head leaves the tip in place" "$stale16" "$(tip16)"
if grep -q 'is a pull request' "$tmp/err-16-nohead" && grep -q -- '--pr-head' "$tmp/err-16-nohead"; then
  pass "trap16: the refusal asks for the head that was re-read"
else
  fail "trap16: the refusal asks for the head that was re-read"
fi

# A head read before the newer commit is not the current head: the caller has
# not seen what landed, which is exactly what the retired date gate stood for.
rc_16_old=0
"$tool" acquire "$ISSUE16" --repo-dir "$clone_c" --remote origin --takeover --pr-head "$head16_v1" \
  >"$tmp/out-16-old" 2>"$tmp/err-16-old" || rc_16_old=$?
check "trap16: takeover naming a head that has since moved exits 1" "1" "$rc_16_old"
check "trap16: takeover naming a moved head leaves the tip in place" "$stale16" "$(tip16)"
if grep -q 'REFUSED takeover' "$tmp/err-16-old" && grep -q 'not the head you re-read' "$tmp/err-16-old"; then
  pass "trap16: a moved head is refused as a moved head"
else
  fail "trap16: a moved head is refused as a moved head"
fi
# The current head must come from the caller's own read of the pull request,
# so neither refusal hands it out.
check "trap16: no refusal prints the current head" "0" \
  "$(cat "$tmp/err-16-nohead" "$tmp/out-16-nohead" "$tmp/err-16-old" "$tmp/out-16-old" | grep -c "$head16_v2" || true)"

# Whether a number is a pull request is read from the remote's whole ref
# listing, asked for with no pattern. The shim answers that one read falsely,
# as TRAP16_READS says, and passes every other git call through: `fail` fails
# it, `no-pulls` leaves out every pull-request head and `omit-claim` leaves out
# the claim tips.
shim_dir_16="$tmp/shim-16"
mkdir -p "$shim_dir_16"
real_git_16="$(command -v git)"
cat >"$shim_dir_16/git" <<SHIM
#!/usr/bin/env bash
listing=0
patterned=0
for arg in "\$@"; do
  if [[ "\$arg" == "ls-remote" ]]; then listing=1; fi
  if [[ "\$arg" == refs/* || "\$arg" == HEAD ]]; then patterned=1; fi
done
if [[ "\$listing" -eq 1 && "\$patterned" -eq 0 && -n "\${TRAP16_READS:-}" ]]; then
  : > "$tmp/trap16-read-\${TRAP16_READS}"
  case "\${TRAP16_READS}" in
    fail)
      echo "simulated ref listing failure" >&2
      exit 1
      ;;
    no-pulls) drop='refs/pull/' ;;
    omit-claim) drop='refs/heads/agent-claim/' ;;
    *) exit 1 ;;
  esac
  rows="\$("$real_git_16" "\$@")" || exit 1
  awk -v drop="\$drop" 'index(\$2, drop) != 1' <<<"\$rows"
  exit 0
fi
exec "$real_git_16" "\$@"
SHIM
chmod +x "$shim_dir_16/git"
# A listing that cannot be read is UNKNOWN, never "this is an issue".
rc_16_unknown=0
TRAP16_READS=fail PATH="$shim_dir_16:$PATH" "$tool" acquire "$ISSUE16" --repo-dir "$clone_c" --remote origin \
  --takeover --pr-head "$head16_v2" >"$tmp/out-16-unknown" 2>"$tmp/err-16-unknown" || rc_16_unknown=$?
if [[ -f "$tmp/trap16-read-fail" ]]; then
  pass "trap16: fixture — the pull-request head read actually failed"
else
  fail "trap16: fixture — the pull-request head read never ran"
fi
check "trap16: an unreadable pull-request head exits 2" "2" "$rc_16_unknown"
check "trap16: an unreadable pull-request head leaves the tip in place" "$stale16" "$(tip16)"
if grep -q 'UNKNOWN' "$tmp/err-16-unknown" && grep -q 'could not list the refs' "$tmp/err-16-unknown"; then
  pass "trap16: an unreadable pull-request head is reported as UNKNOWN, as a failed read"
else
  fail "trap16: an unreadable pull-request head is reported as UNKNOWN, as a failed read"
fi
# The same outage without --pr-head is the fail-open to rule out: a failed read
# taken for "no pull request here" would let the takeover through unchecked.
rc_16_unknown_bare=0
TRAP16_READS=fail PATH="$shim_dir_16:$PATH" "$tool" acquire "$ISSUE16" --repo-dir "$clone_c" --remote origin \
  --takeover >/dev/null 2>"$tmp/err-16-unknown-bare" || rc_16_unknown_bare=$?
check "trap16: an unreadable pull-request head without --pr-head exits 2" "2" "$rc_16_unknown_bare"
check "trap16: an unreadable pull-request head never reads as an issue" "$stale16" "$(tip16)"

# A listing that READS but leaves refs out is not proof of an issue either. The
# only thing that can show a listing is whole is that it holds what is known to
# be there, so one that does not show the claim tip just read proves nothing
# about the pull-request head.
rc_16_partial=0
TRAP16_READS=omit-claim PATH="$shim_dir_16:$PATH" "$tool" acquire "$ISSUE16" --repo-dir "$clone_c" \
  --remote origin --takeover >/dev/null 2>"$tmp/err-16-partial" || rc_16_partial=$?
if [[ -f "$tmp/trap16-read-omit-claim" ]]; then
  pass "trap16: fixture — the listing left out the claim tip"
else
  fail "trap16: fixture — the listing was never read"
fi
check "trap16: a listing that leaves out the claim tip exits 2" "2" "$rc_16_partial"
check "trap16: a listing that leaves out the claim tip leaves it in place" "$stale16" "$(tip16)"
if grep -q 'UNKNOWN' "$tmp/err-16-partial" && grep -q 'do not show the claim tip' "$tmp/err-16-partial"; then
  pass "trap16: a listing that leaves out the claim tip is reported as UNKNOWN"
else
  fail "trap16: a listing that leaves out the claim tip is reported as UNKNOWN"
fi
# With every pull-request head left out, this pull request reads like an issue
# to a helper that trusts an empty answer.
rc_16_hidden=0
TRAP16_READS=no-pulls PATH="$shim_dir_16:$PATH" "$tool" acquire "$ISSUE16" --repo-dir "$clone_c" \
  --remote origin --takeover >/dev/null 2>"$tmp/err-16-hidden" || rc_16_hidden=$?
if [[ -f "$tmp/trap16-read-no-pulls" ]]; then
  pass "trap16: fixture — the listing left out every pull-request head"
else
  fail "trap16: fixture — the listing was never read"
fi
check "trap16: a pull request whose head the listing leaves out exits 2" "2" "$rc_16_hidden"
check "trap16: a pull request whose head the listing leaves out is not taken over as an issue" \
  "$stale16" "$(tip16)"

# Naming the current head takes the tip over although a commit landed after it.
rc_16_take=0
"$tool" acquire "$ISSUE16" --repo-dir "$clone_c" --remote origin --takeover --pr-head "$head16_v2" \
  >"$tmp/out-16-take" 2>"$tmp/err-16-take" || rc_16_take=$?
sha_16="$(tail -n1 "$tmp/out-16-take")"
check "trap16: takeover naming the current head exits 0" "0" "$rc_16_take"
check "trap16: takeover stdout is exactly the acquired sha" "$sha_16" "$(cat "$tmp/out-16-take")"
check "trap16: the tip is the takeover's" "$sha_16" "$(tip16)"
subject_16=""
if [[ "$sha_16" =~ ^[0-9a-f]{40}$ ]]; then
  git -C "$clone_b" fetch --quiet origin "+${claim16}:refs/trap16/claim"
  subject_16="$(git -C "$clone_b" log -1 --format=%s refs/trap16/claim)"
fi
case "$subject_16" in
*" takeover-pr-head=${head16_v2}") pass "trap16: the claim commit records the head that was re-read" ;;
*) fail "trap16: the claim commit records the head that was re-read (subject '$subject_16')" ;;
esac

# Naming the head never replaces the lease: the fresh takeover is a live claim.
rc_16_live=0
"$tool" acquire "$ISSUE16" --repo-dir "$clone_a" --remote origin --takeover --pr-head "$head16_v2" \
  >/dev/null 2>"$tmp/err-16-live" || rc_16_live=$?
check "trap16: the current head does not take over a live claim" "1" "$rc_16_live"
check "trap16: the live claim survives" "$sha_16" "$(tip16)"

# The defined path to clear a leftover tip: take it over, then retire it.
if [[ "$sha_16" =~ ^[0-9a-f]{40}$ ]]; then
  "$tool" retire "$ISSUE16" "$sha_16" --repo-dir "$clone_c" --remote origin >/dev/null 2>&1 || true
fi
check "trap16: retiring the takeover clears the lock" "" "$(tip16)"

# The head is checked and recorded whether or not a tip is still there: the
# holder may retire between the caller's staleness read and its takeover.
rc_16_gone_old=0
"$tool" acquire "$ISSUE16" --repo-dir "$clone_c" --remote origin --takeover --pr-head "$head16_v1" \
  >/dev/null 2>&1 || rc_16_gone_old=$?
check "trap16: with no tip left, a head that has moved is still refused" "1" "$rc_16_gone_old"
check "trap16: the refused takeover of a free number creates no claim" "" "$(tip16)"
rc_16_gone=0
sha_16_gone="$("$tool" acquire "$ISSUE16" --repo-dir "$clone_c" --remote origin --takeover \
  --pr-head "$head16_v2" 2>/dev/null)" || rc_16_gone=$?
check "trap16: with no tip left, the current head acquires the claim" "0" "$rc_16_gone"
subject_16_gone=""
if [[ "$sha_16_gone" =~ ^[0-9a-f]{40}$ ]]; then
  subject_16_gone="$(git -C "$clone_c" log -1 --format=%s "$sha_16_gone")"
  "$tool" retire "$ISSUE16" "$sha_16_gone" --repo-dir "$clone_c" --remote origin >/dev/null 2>&1 || true
fi
case "$subject_16_gone" in
*" takeover-pr-head=${head16_v2}") pass "trap16: that claim records the head too" ;;
*) fail "trap16: that claim records the head too (subject '$subject_16_gone')" ;;
esac

# An issue number has no pull-request head, so --pr-head is a mistake there and
# never a way to skip the gate. A branch whose name merely ends in the pull ref
# matches the same ls-remote pattern and must not read as a pull request.
ISSUE16I=1617
claim16i="refs/heads/agent-claim/${ISSUE16I}"
tip16i() { git -C "$clone_c" ls-remote origin "$claim16i" | awk '{print $1}'; }
stale16i="$(GIT_AUTHOR_DATE="$old_claim_time" GIT_COMMITTER_DATE="$old_claim_time" \
  git -C "$clone_b" commit-tree "${base16}^{tree}" -p "$base16" \
  -m "chore: stale agent-claim #${ISSUE16I}")"
git -C "$clone_b" push --quiet origin "${stale16i}:${claim16i}"
git -C "$clone_b" push --quiet origin "${head16_v2}:refs/heads/decoy/refs/pull/${ISSUE16I}/head"
check "trap16: fixture — a decoy branch matches the pull-ref pattern" "1" \
  "$(git -C "$clone_c" ls-remote origin "refs/pull/${ISSUE16I}/head" | grep -c . || true)"
rc_16_issue=0
"$tool" acquire "$ISSUE16I" --repo-dir "$clone_c" --remote origin --takeover --pr-head "$head16_v2" \
  >/dev/null 2>"$tmp/err-16-issue" || rc_16_issue=$?
check "trap16: --pr-head on an issue number exits 2" "2" "$rc_16_issue"
check "trap16: --pr-head on an issue number leaves the tip in place" "$stale16i" "$(tip16i)"
if grep -q 'not a pull request' "$tmp/err-16-issue"; then
  pass "trap16: --pr-head on an issue number is refused as not a pull request"
else
  fail "trap16: --pr-head on an issue number is refused as not a pull request"
fi
# A number is taken for an issue only when the remote shows pull-request heads
# and this is not one of them. A remote that shows none proves nothing, and
# neither does a listing that cannot be read.
rm -f "$tmp/trap16-read-no-pulls" "$tmp/trap16-read-fail"
rc_16_none=0
TRAP16_READS=no-pulls PATH="$shim_dir_16:$PATH" "$tool" acquire "$ISSUE16I" --repo-dir "$clone_c" \
  --remote origin --takeover >/dev/null 2>"$tmp/err-16-none" || rc_16_none=$?
if [[ -f "$tmp/trap16-read-no-pulls" ]]; then
  pass "trap16: fixture — the listing showed no pull-request head"
else
  fail "trap16: fixture — the listing was never read"
fi
check "trap16: a remote that shows no pull-request head exits 2" "2" "$rc_16_none"
check "trap16: a remote that shows no pull-request head leaves the tip in place" "$stale16i" "$(tip16i)"
if grep -q 'UNKNOWN' "$tmp/err-16-none" && grep -q 'no pull-request head for any number' "$tmp/err-16-none"; then
  pass "trap16: a remote that shows no pull-request head is reported as UNKNOWN"
else
  fail "trap16: a remote that shows no pull-request head is reported as UNKNOWN"
fi
rc_16_listfail=0
TRAP16_READS=fail PATH="$shim_dir_16:$PATH" "$tool" acquire "$ISSUE16I" --repo-dir "$clone_c" \
  --remote origin --takeover >/dev/null 2>&1 || rc_16_listfail=$?
if [[ -f "$tmp/trap16-read-fail" ]]; then
  pass "trap16: fixture — the listing failed for an issue number"
else
  fail "trap16: fixture — the listing was never read for an issue number"
fi
check "trap16: an unreadable listing exits 2 for an issue number" "2" "$rc_16_listfail"
check "trap16: an unreadable listing leaves an issue number's tip in place" "$stale16i" "$(tip16i)"

rc_16_issue_take=0
sha_16i="$("$tool" acquire "$ISSUE16I" --repo-dir "$clone_c" --remote origin --takeover 2>/dev/null)" ||
  rc_16_issue_take=$?
check "trap16: an issue-number takeover needs no head" "0" "$rc_16_issue_take"
check "trap16: the issue-number tip is the takeover's" "$sha_16i" "$(tip16i)"
if [[ "$sha_16i" =~ ^[0-9a-f]{40}$ ]]; then
  "$tool" retire "$ISSUE16I" "$sha_16i" --repo-dir "$clone_c" --remote origin >/dev/null 2>&1 || true
fi
git -C "$clone_b" push --quiet --delete origin "decoy/refs/pull/${ISSUE16I}/head" >/dev/null 2>&1 || true

# --pr-head is a takeover argument and a full SHA: anything else is a usage
# error that creates no claim.
ISSUE16U=1618
tip16u() { git -C "$clone_c" ls-remote origin "refs/heads/agent-claim/${ISSUE16U}" | awk '{print $1}'; }
rc_16_notake=0
"$tool" acquire "$ISSUE16U" --repo-dir "$clone_c" --remote origin --pr-head "$head16_v2" \
  >/dev/null 2>&1 || rc_16_notake=$?
check "trap16: --pr-head without --takeover exits 2" "2" "$rc_16_notake"
rc_16_short=0
"$tool" acquire "$ISSUE16U" --repo-dir "$clone_c" --remote origin --takeover --pr-head "${head16_v2:0:12}" \
  >/dev/null 2>&1 || rc_16_short=$?
check "trap16: an abbreviated --pr-head exits 2" "2" "$rc_16_short"
rc_16_empty=0
"$tool" acquire "$ISSUE16U" --repo-dir "$clone_c" --remote origin --takeover --pr-head \
  >/dev/null 2>&1 || rc_16_empty=$?
check "trap16: --pr-head without a value exits 2" "2" "$rc_16_empty"
check "trap16: no usage error creates a claim" "" "$(tip16u)"

# ---------------------------------------------------------------------------
# API transport — every trap again, through `--transport api`.
#
# A fake `gh` models what GitHub was measured to do on 2026-11-29 against a
# throwaway branch, on the same bare repository the git fixtures use, so the
# two transports also arbitrate against each other here:
#   - updateRefs compares `beforeOid` atomically (a real `git update-ref` CAS);
#     zeros mean absent, zeros after mean delete, and no `beforeOid` means no
#     comparison at all.
#   - A lost compare-and-swap is answered with the same untyped error as a
#     server failure, and `zeros -> zeros` on an absent ref answers success.
#   - A swap from a value to itself is compared like any other.
#   - A read can show what the ref held a moment before.
#   - A commit created with no author, committer and signature is signed and
#     verified; one that names any of them is not.
#   - A renamed repository answers to its old name with its new one, and a name
#     resolves in any letter case.
# The fault switches below break exactly one answer each. `git` and `sleep` are
# shimmed too: this transport must run no git at all, and a test need not wait.
# ---------------------------------------------------------------------------
API_REPO="example-org/api-fixture"
api_dir="$tmp/api"
api_shim="$tmp/api-shim"
real_git_api="$(command -v git)"
mkdir -p "$api_dir" "$api_shim"
cat >"$api_shim/git" <<SHIM
#!/usr/bin/env bash
echo "\$*" >> "$api_dir/git-calls"
exit 98
SHIM
cat >"$api_shim/sleep" <<SHIM
#!/usr/bin/env bash
echo "\$*" >> "$api_dir/sleeps"
exit "\${FAKE_SLEEP_RC:-0}"
SHIM
cat >"$api_shim/gh" <<'FAKE'
#!/usr/bin/env bash
# Fault switches (environment):
#   FAKE_READ_FILTER   jq program applied to a state answer (FAKE_READ_WHEN: pre, post or always)
#   FAKE_READ_RAW      printed instead of a state answer, with FAKE_READ_RC
#   FAKE_READ_AT       the one state read of the call that the two above apply to
#   FAKE_STALE_READS   how many state reads after a move still show the tip before it
#   FAKE_STALE_TIP     what those reads show instead: a sha, or absent
#   FAKE_STALE_WHEN    always: the reads before a move are late too
#   FAKE_ERRORS_RC     gh's exit status for a lost compare-and-swap (default 1)
#   FAKE_LIE_RC        gh's exit status for a lie (default 0)
#   FAKE_POST_FILTER / FAKE_POST_RAW / FAKE_POST_RC    the created-commit answer
#   FAKE_BACK_FILTER / FAKE_BACK_RAW / FAKE_BACK_RC    the commit read back
#   FAKE_UNSIGNED      GitHub does not sign (a personal token)
#   FAKE_DATE          the server clock, in unix seconds
#   FAKE_MOVE          fail-before, fail-after, lie, refuse or garble-after
#   FAKE_MOVE_RAW      what a lie answers
#   FAKE_MOVE_ONCE     FAKE_MOVE applies to the first move of the call only
#   FAKE_BEFORE_MOVE / FAKE_AFTER_MOVE   a script run once around the move
#   FAKE_SECOND_READ   a script run before the second state read answers
#   FAKE_SLEEP_RC      sleep's exit status
#   FAKE_BARRIER       wait at the move until this many callers have arrived
set -uo pipefail
zero=0000000000000000000000000000000000000000
g() { "$FAKE_GIT" --git-dir="$FAKE_BARE" "$@"; }
unexpected() { echo "$*" >> "$FAKE_DIR/unexpected"; echo "fake gh: unexpected call: $*" >&2; exit 97; }
answer() { printf '%s\n' "$1"; exit "${2:-0}"; }
# What GitHub answers to a lost compare-and-swap AND to its own failure.
went_wrong() {
  echo "gh: Something went wrong while executing your query" >&2
  answer '{"errors":[{"message":"Something went wrong while executing your query on 2026-11-29T14:29:10Z. Please include `C6FC` when reporting this issue."}]}' "${FAKE_ERRORS_RC:-1}"
}
not_found() { answer '{"data":{"repository":null},"errors":[{"type":"NOT_FOUND","path":["repository"],"message":"Could not resolve to a Repository"}]}' 1; }
refused() { answer "{\"data\":{\"updateRefs\":null},\"errors\":[{\"type\":\"UNPROCESSABLE\",\"path\":[\"updateRefs\"],\"message\":\"$1\"}]}" 1; }

[[ "${1-} ${2-} ${3-}" == "api --hostname github.com" ]] || unexpected "$*"
shift 3
# gh sends POST when --input gives it a body and no method is named.
method="" path="" body="" implied=GET
while (($#)); do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    --input) [[ "$2" == "-" ]] || unexpected "input $2"; body="$(cat)"; implied=POST; shift 2 ;;
    -*) unexpected "flag $1" ;;
    *) [[ -z "$path" ]] || unexpected "second path $1"; path="$1"; shift ;;
  esac
done
method="${method:-$implied}"
echo "$method $path" >> "$FAKE_DIR/calls"

commit_json() { # <sha>
  local sha="$1" tree parents when verified=false reason=unsigned
  read -r tree when parents < <(g log -1 --format='%T %ct %P' "$sha")
  if [[ -f "$FAKE_DIR/signed-$sha" ]]; then verified=true reason=valid; fi
  jq -cn --arg sha "$sha" --arg tree "$tree" --arg parents "$parents" --argjson when "$when" \
    --arg message "$(g log -1 --format=%B "$sha")" --argjson verified "$verified" --arg reason "$reason" '
    {sha: $sha, message: $message, tree: {sha: $tree},
     parents: ($parents | split(" ") | map(select(. != "") | {sha: .})),
     committer: {name: "GitHub", date: ($when | todate)},
     verification: {verified: $verified, reason: $reason}}'
}

case "$method $path" in
  "POST repos/example-org/api-fixture/git/commits")
    printf '%s\n' "$body" >> "$FAKE_DIR/posts"
    [[ -z "${FAKE_POST_RAW+set}" ]] || answer "$FAKE_POST_RAW" "${FAKE_POST_RC:-0}"
    when="${FAKE_DATE:-$(date -u +%s)}"
    sha="$(GIT_AUTHOR_NAME=app GIT_AUTHOR_EMAIL=app@example.com GIT_COMMITTER_NAME=GitHub \
      GIT_COMMITTER_EMAIL=noreply@example.com GIT_AUTHOR_DATE="@$when +0000" GIT_COMMITTER_DATE="@$when +0000" \
      g commit-tree "$(jq -r .tree <<<"$body")" -p "$(jq -r '.parents[0]' <<<"$body")" \
      -m "$(jq -r .message <<<"$body")")" || answer '{"message":"Validation Failed","status":"422"}' 1
    if [[ -z "${FAKE_UNSIGNED:-}" ]] &&
      jq -e '[has("author", "committer", "signature")] | any | not' <<<"$body" >/dev/null; then
      : > "$FAKE_DIR/signed-$sha"
    fi
    commit_json "$sha" | jq -c "${FAKE_POST_FILTER:-.}"
    exit "${FAKE_POST_RC:-0}"
    ;;
  "GET repos/example-org/api-fixture/git/commits/"*)
    [[ -z "${FAKE_BACK_RAW+set}" ]] || answer "$FAKE_BACK_RAW" "${FAKE_BACK_RC:-0}"
    commit_json "${path##*/}" | jq -c "${FAKE_BACK_FILTER:-.}"
    exit "${FAKE_BACK_RC:-0}"
    ;;
  "POST graphql") ;;
  *) unexpected "$method $path" ;;
esac

if jq -e '.query | startswith("mutation")' <<<"$body" >/dev/null; then
  IFS=$'\t' read -r id ref before after force count < <(jq -r '.variables.input
    | [.repositoryId, .refUpdates[0].name, (.refUpdates[0].beforeOid // "none"), .refUpdates[0].afterOid,
       (.refUpdates[0].force // false), (.refUpdates | length)] | @tsv' <<<"$body")
  [[ "$count" == 1 && "$ref" == refs/heads/agent-claim/* ]] || unexpected "move $body"
  echo "$ref $before $after $force" >> "$FAKE_DIR/moves"
  if [[ -n "${FAKE_BARRIER:-}" ]]; then
    : > "$FAKE_DIR/barrier-$$"
    for ((i = 0; i < 400; i++)); do
      arrived=("$FAKE_DIR"/barrier-*)
      [[ "${#arrived[@]}" -lt "$FAKE_BARRIER" ]] || break
      /bin/sleep 0.05
    done
    [[ "${#arrived[@]}" -ge "$FAKE_BARRIER" ]] || unexpected "barrier"
  fi
  if [[ -n "${FAKE_BEFORE_MOVE:-}" && ! -f "$FAKE_DIR/hooked" ]]; then
    : > "$FAKE_DIR/hooked"
    bash "$FAKE_BEFORE_MOVE"
  fi
  old="$(g rev-parse -q --verify "$ref" || echo "$zero")"
  [[ -f "$FAKE_DIR/moved-from" ]] || echo "$old" > "$FAKE_DIR/moved-from"
  [[ "$id" == R_fixture ]] || not_found
  if [[ -n "${FAKE_MOVE_ONCE:-}" ]] && (( $(grep -c . "$FAKE_DIR/moves") > 1 )); then
    FAKE_MOVE=""
  fi
  case "${FAKE_MOVE:-}" in
    fail-before) echo "gh: HTTP 502" >&2; answer '<html>502 Bad Gateway</html>' 1 ;;
    lie)
      accepted='{"data":{"updateRefs":{"clientMutationId":null}}}'
      answer "${FAKE_MOVE_RAW:-$accepted}" "${FAKE_LIE_RC:-0}"
      ;;
    refuse) refused "Resource not accessible by integration" ;;
  esac
  [[ "$before" == none || "$before" == "$old" ]] || went_wrong
  if [[ "$after" == "$zero" ]]; then
    if [[ "$old" != "$zero" ]]; then g update-ref -d "$ref" "$old" 2>/dev/null || went_wrong; fi
  else
    g cat-file -e "$after^{commit}" 2>/dev/null || refused "twirp error not_found: missing"
    if [[ "$old" != "$zero" && "$force" != true ]] && ! g merge-base --is-ancestor "$old" "$after"; then
      refused "rejecting non-fast forward update"
    fi
    g update-ref "$ref" "$after" "$old" 2>/dev/null || went_wrong
  fi
  [[ -z "${FAKE_AFTER_MOVE:-}" ]] || bash "$FAKE_AFTER_MOVE"
  case "${FAKE_MOVE:-}" in
    fail-after) echo "gh: HTTP 502" >&2; answer '<html>502 Bad Gateway</html>' 1 ;;
    garble-after) answer '{"data":{"updateRefs":' ;;
  esac
  answer '{"data":{"updateRefs":{"clientMutationId":null}}}'
fi

printf '%s\n' "$body" >> "$FAKE_DIR/reads"
if [[ -n "${FAKE_SECOND_READ:-}" ]] && (( $(grep -c . "$FAKE_DIR/reads") == 2 )); then
  bash "$FAKE_SECOND_READ"
fi
when=pre
[[ ! -f "$FAKE_DIR/moved-from" ]] || when=post
asked="$(jq -r '.variables.owner + "/" + .variables.name' <<<"$body" | tr '[:upper:]' '[:lower:]')"
case "$asked" in
  example-org/api-fixture | example-org/old-name) ;;
  *) not_found ;;
esac
ref="$(jq -r .variables.ref <<<"$body")"
number="$(jq -r .variables.number <<<"$body")"
main="$(g for-each-ref --format='%(objectname) %(tree)' refs/heads/main)"
tip="$(g for-each-ref --format='%(objectname) %(tree) %(committerdate:unix)' "$ref")"
if [[ -n "${FAKE_STALE_READS:-}" ]] && [[ "$when" == post || "${FAKE_STALE_WHEN:-}" == always ]]; then
  echo x >> "$FAKE_DIR/stale-reads"
  if (( $(grep -c . "$FAKE_DIR/stale-reads") <= FAKE_STALE_READS )); then
    old="${FAKE_STALE_TIP:-$(cat "$FAKE_DIR/moved-from")}"
    [[ "$old" != absent ]] || old="$zero"
    tip=""
    [[ "$old" == "$zero" ]] || tip="$(g log -1 --format='%H %T %ct' "$old")"
  fi
fi
pull=""
[[ ! -f "$FAKE_DIR/pull-$number" ]] || pull="$(cat "$FAKE_DIR/pull-$number")"
state="$(jq -cn --arg main "$main" --arg tip "$tip" --arg ref "$ref" --arg pull "$pull" --argjson number "$number" \
  --argjson subject "$(jq .variables.subject <<<"$body")" '
  ($main | split(" ")) as $m | ($tip | split(" ")) as $t
  | {data: {repository: ({id: "R_fixture", nameWithOwner: "example-org/api-fixture",
      defaultBranchRef: {target: {__typename: "Commit", oid: $m[0], tree: {oid: $m[1]}}},
      ref: (if $tip == "" then null else {name: ($ref | ltrimstr("refs/heads/")), prefix: "refs/heads/",
        target: {__typename: "Commit", oid: $t[0], committedDate: ($t[2] | tonumber | todate), tree: {oid: $t[1]}}} end)}
      + (if $subject then {issueOrPullRequest: (if $pull == "" then {__typename: "Issue", number: $number}
          else {__typename: "PullRequest", number: $number, headRefOid: $pull} end)} else {} end))}}')"
if [[ "${FAKE_READ_WHEN:-always}" == always || "${FAKE_READ_WHEN:-always}" == "$when" ]] &&
  (( ${FAKE_READ_AT:-0} == 0 || $(grep -c . "$FAKE_DIR/reads") == ${FAKE_READ_AT:-0} )); then
  [[ -z "${FAKE_READ_RAW+set}" ]] || answer "$FAKE_READ_RAW" "${FAKE_READ_RC:-0}"
  state="$(jq -c "${FAKE_READ_FILTER:-.}" <<<"$state")"
  answer "$state" "${FAKE_READ_RC:-0}"
fi
answer "$state"
FAKE
chmod +x "$api_shim/git" "$api_shim/sleep" "$api_shim/gh"

# api <args...> — the helper on the API transport. Sets rc, out and err; the
# fault switches are whatever the caller put in the environment. Each call
# starts from empty logs, so the assertions below are about that call alone.
rc="" out="" err=""
api() {
  rm -f "$api_dir/calls" "$api_dir/moves" "$api_dir/posts" "$api_dir/reads" "$api_dir/hooked" \
    "$api_dir/moved-from" "$api_dir/stale-reads" "$api_dir/sleeps"
  rc=0
  FAKE_GIT="$real_git_api" FAKE_BARE="$bare" FAKE_DIR="$api_dir" PATH="$api_shim:$PATH" \
    "$tool" "$@" --transport api --repo "$API_REPO" >"$tmp/api-out" 2>"$tmp/api-err" || rc=$?
  out="$(cat "$tmp/api-out")" err="$(cat "$tmp/api-err")"
}
tip_of() { git --git-dir="$bare" for-each-ref --format='%(objectname)' "refs/heads/agent-claim/$1"; }
reads() { if [[ -f "$api_dir/reads" ]]; then grep -c . "$api_dir/reads"; else echo 0; fi; }
swap() { sed -n "${1}p" "$api_dir/moves" | cut -d' ' -f2-; } # the <n>th move: before, after, force
zero_sha=0000000000000000000000000000000000000000
moves() { if [[ -f "$api_dir/moves" ]]; then grep -c . "$api_dir/moves"; else echo 0; fi; }
posts() { if [[ -f "$api_dir/posts" ]]; then grep -c . "$api_dir/posts"; else echo 0; fi; }
says() { # <description> <text>
  if [[ "$err" == *"$2"* ]]; then pass "$1"; else fail "$1 (stderr: $err)"; fi
}
silent_on() { # <description> <text>
  if [[ "$err" == *"$2"* ]]; then fail "$1 (stderr: $err)"; else pass "$1"; fi
}
is_sha() { if [[ "$2" =~ ^[0-9a-f]{40}$ ]]; then pass "$1"; else fail "$1 (got '$2')"; fi; }
main_tree="$(git --git-dir="$bare" rev-parse 'main^{tree}')"
main_tip="$(git --git-dir="$bare" rev-parse main)"
# plant <issue> <age in seconds> — a claim tip of that age, on the remote only.
plant() {
  local when sha
  when=$(($(date -u +%s) - $2))
  sha="$(GIT_AUTHOR_DATE="@$when +0000" GIT_COMMITTER_DATE="@$when +0000" git --git-dir="$bare" \
    commit-tree "$main_tree" -p "$main_tip" -m "chore: planted agent-claim #$1")"
  git --git-dir="$bare" update-ref "refs/heads/agent-claim/$1" "$sha"
  printf '%s\n' "$sha"
}
drop() { git --git-dir="$bare" update-ref -d "refs/heads/agent-claim/$1"; }
rival_tip() { # <label> — a commit nobody has published
  git --git-dir="$bare" commit-tree "$main_tree" -p "$main_tip" -m "chore: rival $1"
}
# rival_hook <issue> <sha|absent> — the script that puts a rival there.
rival_hook() {
  if [[ "$2" == absent ]]; then
    printf '"%s" --git-dir="%s" update-ref -d refs/heads/agent-claim/%s\n' "$real_git_api" "$bare" "$1"
  else
    printf '"%s" --git-dir="%s" update-ref refs/heads/agent-claim/%s %s\n' "$real_git_api" "$bare" "$1" "$2"
  fi >"$tmp/rival-hook"
}

# --- The life of one claim (traps 1, 5, 8, 12 and 17). ------------------------
api acquire 7101
a1="$out"
check "api: acquire exits 0" 0 "$rc"
is_sha "api trap8: acquire stdout is exactly one full sha" "$a1"
check "api trap1: the remote tip is the acquired sha" "$a1" "$(tip_of 7101)"
check "api trap17: the candidate asks for nothing but message, parents and tree" "message parents tree" \
  "$(jq -r 'keys | join(" ")' "$api_dir/posts")"
check "api trap6: the claim's parent is the remote default tip" "$main_tip" "$(jq -r '.parents[0]' "$api_dir/posts")"
check "api trap13: the claim carries its parent's tree" "$main_tree" "$(jq -r .tree "$api_dir/posts")"
check "api: the create swaps from absent, without force" \
  "refs/heads/agent-claim/7101 0000000000000000000000000000000000000000 $a1 false" "$(cat "$api_dir/moves")"
message="$(jq -r .message "$api_dir/posts")"
if [[ "$message" =~ ^chore:\ agent-claim\ \#7101\ nonce=[0-9a-f]{32}$ ]]; then
  pass "api trap3: the message carries a nonce"
else
  fail "api trap3: the message carries a nonce (got '$message')"
fi
api verify 7101 "$a1"
check "api: verify exits 0 for the holder" "0 $a1" "$rc $out"
api verify 7101 "${a1:0:10}"
check "api: verify accepts an abbreviation of the tip" "0 $a1" "$rc $out"
api verify 7101 deadbeefdeadbeefdeadbeefdeadbeefdeadbeef
check "api: verify of a foreign sha exits 1" "1 " "$rc $out"
api tip 7101
check "api: tip prints the tip" "0 $a1" "$rc $out"
api is-stale 7101
check "api: a fresh claim is live" 1 "$rc"
says "api: a live claim says so" "LIVE — tip $a1"
api acquire 7101
check "api trap1: a second acquire loses, with nothing on stdout" "1 " "$rc $out"
says "api trap1: the loss is reported as a loss" "LOST"
check "api trap1: a lost acquire creates and moves nothing, after five reads" "0 0 5" "$(posts) $(moves) $(reads)"
api renew 7101 "$a1"
a2="$out"
check "api trap12: renew exits 0" 0 "$rc"
is_sha "api trap12: renew stdout is exactly one full sha" "$a2"
check "api trap12: the renewed sha is a new one and the tip" "new $a2" \
  "$([[ "$a2" != "$a1" ]] && echo new) $(tip_of 7101)"
check "api trap12: renew swaps from the held sha, without force" \
  "refs/heads/agent-claim/7101 $a1 $a2 false" "$(cat "$api_dir/moves")"
check "api trap12: the renewed claim descends from the held one" "$a1" "$(jq -r '.parents[0]' "$api_dir/posts")"
api renew 7101 "$a1"
check "api trap5: a replaced token cannot renew" "1 " "$rc $out"
api retire 7101 "$a1"
check "api trap5: a replaced token cannot retire" 1 "$rc"
check "api trap5: the replaced token moved nothing" "$a2" "$(tip_of 7101)"
api retire 7101 "${a2:0:12}"
check "api trap5: retire refuses an abbreviated token" "2 $a2" "$rc $(tip_of 7101)"
api renew 7101 "${a2:0:12}"
check "api trap5: renew refuses an abbreviated token" "2 $a2" "$rc $(tip_of 7101)"
api retire 7101 "$a2"
check "api: the holder retires" 0 "$rc"
check "api trap5: retire is a compare-and-delete" \
  "refs/heads/agent-claim/7101 $a2 0000000000000000000000000000000000000000 false" "$(cat "$api_dir/moves")"
check "api: the claim is gone" "" "$(tip_of 7101)"
api retire 7101 "$a2"
check "api: retire is idempotent" "0 $a2 $zero_sha false" "$rc $(swap 1)"
check "api trap11: an absent tip that no delete accounts for is read five times" 6 "$(reads)"
for command in verify renew; do
  api "$command" 7101 "$a2"
  check "api: $command of an absent claim exits 1" "1 " "$rc $out"
done
for command in tip is-stale; do
  api "$command" 7101
  check "api: $command of an absent claim exits 1" "1 " "$rc $out"
done

# --- Trap 3 — identical candidates are one commit; only the nonce parts them. ---
same_body="$(jq -cn --arg t "$main_tree" --arg p "$main_tip" '{message: "chore: agent-claim #7103", tree: $t, parents: [$p]}')"
fake_post() {
  FAKE_GIT="$real_git_api" FAKE_BARE="$bare" FAKE_DIR="$api_dir" FAKE_DATE=1795953600 \
    "$api_shim/gh" api --hostname github.com -X POST "repos/$API_REPO/git/commits" --input - <<<"$same_body" | jq -r .sha
}
# Two failed requests would compare equal as well, so each must have made a commit.
same_left="$(fake_post)" || same_left="failed"
same_right="$(fake_post)" || same_right="failed"
is_sha "api trap3 RED: fixture — the first request made a commit" "$same_left"
is_sha "api trap3 RED: fixture — the second request made a commit" "$same_right"
check "api trap3 RED: the same request in the same second is the same commit" "$same_left" "$same_right"
export FAKE_DATE
FAKE_DATE="$(date -u +%s)"
api acquire 7103
first3="$out"
drop 7103
api acquire 7103
check "api trap3 GREEN: the same claim in the same second is another commit" "0 other" \
  "$rc $([[ "$out" != "$first3" ]] && echo other)"
drop 7103
unset FAKE_DATE
PATH="$entropy_shim:$PATH" api acquire 7103
check "api trap3: unavailable entropy exits 2 and creates nothing" "2  0 " "$rc $out $(posts) $(tip_of 7103)"

# --- Two claimants meet at the swap: exactly one wins (traps 1 and 2). ---------
for round in 1 2 3; do
  rm -f "$api_dir"/barrier-*
  export FAKE_DATE FAKE_BARRIER=2
  FAKE_DATE="$(date -u +%s)"
  for who in left right; do
    (
      api_rc=0
      FAKE_GIT="$real_git_api" FAKE_BARE="$bare" FAKE_DIR="$api_dir" PATH="$api_shim:$PATH" \
        "$tool" acquire 7102 --transport api --repo "$API_REPO" >"$tmp/race-$who" 2>"$tmp/race-err-$who" || api_rc=$?
      echo "$api_rc" >"$tmp/race-rc-$who"
    ) &
  done
  wait
  unset FAKE_DATE FAKE_BARRIER
  check "api race $round: one claimant wins and the other loses" "0 1" \
    "$(sort "$tmp/race-rc-left" "$tmp/race-rc-right" | tr '\n' ' ' | sed 's/ $//')"
  winner="$(cat "$tmp/race-left" "$tmp/race-right")"
  is_sha "api race $round: only the winner prints a token" "$winner"
  check "api race $round: the tip is the winner's" "$winner" "$(tip_of 7102)"
  drop 7102
done
rm -f "$api_dir"/barrier-*

# --- A rival lands between the read and the swap (traps 2 and 5). --------------
rival="$(rival_tip acquire)"
rival_hook 7104 "$rival"
FAKE_BEFORE_MOVE="$tmp/rival-hook" api acquire 7104
check "api trap5: an acquire beaten to the swap loses" "1 " "$rc $out"
says "api trap5: it names the tip that won" "LOST — tip $rival is not ours"
check "api trap5: the rival's claim survives the acquire" "$rival" "$(tip_of 7104)"
check "api trap5: the loss was read twice and confirmed by a swap that changes nothing" "3 $rival $rival false" \
  "$(reads) $(swap 2)"
drop 7104
rival_hook 7104 "$rival"
FAKE_BEFORE_MOVE="$tmp/rival-hook" FAKE_MOVE=fail-before api acquire 7104
check "api trap7: a loss that cannot be confirmed is UNKNOWN" "2 $rival" "$rc $(tip_of 7104)"
is_sha "api trap15: and returns the candidate token" "$out"
drop 7104
held="$(plant 7104 60)"
rival="$(rival_tip renew)"
rival_hook 7104 "$rival"
FAKE_BEFORE_MOVE="$tmp/rival-hook" api renew 7104 "$held"
check "api trap5: a renew beaten to the swap loses" "1 " "$rc $out"
check "api trap5: the rival's claim survives the renew" "$rival" "$(tip_of 7104)"
held="$(plant 7104 60)"
rival="$(rival_tip retire)"
rival_hook 7104 "$rival"
FAKE_BEFORE_MOVE="$tmp/rival-hook" api retire 7104 "$held"
check "api trap5: a retire beaten to the swap loses" 1 "$rc"
check "api trap5: the rival's claim survives the retire" "$rival" "$(tip_of 7104)"
held="$(plant 7104 60)"
rival_hook 7104 "$rival"
FAKE_BEFORE_MOVE="$tmp/rival-hook" FAKE_ERRORS_RC=0 api retire 7104 "$held"
check "api trap2: an answer with errors is no success, whatever gh's status" "1 $rival" "$rc $(tip_of 7104)"
held="$(plant 7104 60)"
rival_hook 7104 "$rival"
FAKE_BEFORE_MOVE="$tmp/rival-hook" FAKE_MOVE=lie FAKE_LIE_RC=1 api retire 7104 "$held"
check "api trap2: a failing status is no success, whatever the answer" "2 $rival" "$rc $(tip_of 7104)"
held="$(plant 7104 10800)"
renewed="$(git --git-dir="$bare" commit-tree "$main_tree" -p "$held" -m "chore: the holder renews")"
rival_hook 7104 "$renewed"
FAKE_BEFORE_MOVE="$tmp/rival-hook" api acquire 7104 --takeover
check "api trap5: a takeover loses to the holder's own renewal" "1 " "$rc $out"
check "api trap5: the renewed claim survives the takeover" "$renewed" "$(tip_of 7104)"
held="$(plant 7104 10800)"
rival_hook 7104 absent
FAKE_BEFORE_MOVE="$tmp/rival-hook" api acquire 7104 --takeover
check "api trap7: a takeover of a claim retired meanwhile is UNKNOWN, not lost" 2 "$rc"
check "api trap7: and it creates no claim the swap did not allow" "" "$(tip_of 7104)"
is_sha "api trap15: it returns the candidate token" "$out"
# A swap is pinned to the tip that was judged, never to a fresher read of it: a
# rival that lands before any second read has to survive.
for command in renew retire takeover; do
  held="$(plant 7104 10800)"
  rival="$(rival_tip "before a second read, $command")"
  rival_hook 7104 "$rival"
  case "$command" in
  takeover) FAKE_SECOND_READ="$tmp/rival-hook" api acquire 7104 --takeover ;;
  *) FAKE_SECOND_READ="$tmp/rival-hook" api "$command" 7104 "$held" ;;
  esac
  check "api trap5: $command swaps only from the tip it judged" "$rival $held" \
    "$(tip_of 7104) $(swap 1 | cut -d' ' -f1)"
  drop 7104
done
# The other order: the swap lands, and somebody else has claimed it again before
# the retire is read back.
held="$(plant 7104 60)"
rival="$(rival_tip again)"
rival_hook 7104 "$rival"
FAKE_AFTER_MOVE="$tmp/rival-hook" api retire 7104 "$held"
check "api: a retired claim that was claimed again still counts as retired" "0 $rival" "$rc $(tip_of 7104)"
drop 7104

# --- The answer to the swap never decides; the tip does (traps 2, 7 and 11). ---
for fault in fail-before lie refuse; do
  FAKE_MOVE="$fault" api acquire 7105
  check "api trap7: acquire with the swap answered '$fault' exits 2" 2 "$rc"
  says "api trap7: acquire '$fault' is UNKNOWN" "UNKNOWN"
  silent_on "api trap7: acquire '$fault' is never a lost race" "LOST"
  is_sha "api trap15: acquire '$fault' returns the candidate token" "$out"
  check "api trap7: acquire '$fault' leaves no claim" "" "$(tip_of 7105)"
  held="$(plant 7105 60)"
  FAKE_MOVE="$fault" api renew 7105 "$held"
  check "api trap12: renew with the swap answered '$fault' exits 2 and keeps the held tip" "2 $held" "$rc $(tip_of 7105)"
  silent_on "api trap12: renew '$fault' is never a lost race" "LOST"
  is_sha "api trap15: renew '$fault' returns the candidate token" "$out"
  FAKE_MOVE="$fault" api retire 7105 "$held"
  check "api trap11: retire with the swap answered '$fault' exits 2 and keeps the tip" "2  $held" "$rc $out $(tip_of 7105)"
  drop 7105
  held="$(plant 7105 10800)"
  FAKE_MOVE="$fault" api acquire 7105 --takeover
  check "api trap4: takeover with the swap answered '$fault' exits 2 and keeps the stale tip" "2 $held" "$rc $(tip_of 7105)"
  silent_on "api trap4: takeover '$fault' is never a lost race" "LOST"
  drop 7105
done
for fault in fail-after garble-after; do
  FAKE_MOVE="$fault" api acquire 7106
  check "api trap2: acquire wins by its tip when the answer was '$fault'" "0 $(tip_of 7106)" "$rc $out"
  is_sha "api trap2: and that tip is a claim" "$out"
  held="$out"
  FAKE_MOVE="$fault" api renew 7106 "$held"
  check "api trap2: renew holds by its tip when the answer was '$fault'" "0 $(tip_of 7106)" "$rc $out"
  FAKE_MOVE="$fault" api retire 7106 "$out"
  check "api trap2: retire is done when the tip is gone and the answer was '$fault'" "0 " "$rc $(tip_of 7106)"
done

# --- A tip that cannot be read after the swap (traps 11 and 15). ---------------
FAKE_READ_WHEN=post FAKE_READ_RAW='{"message":"502"}' FAKE_READ_RC=1 api acquire 7107
check "api trap15: an unreadable tip after the swap exits 2" 2 "$rc"
says "api trap15: it is UNKNOWN" "UNKNOWN — the claim may have been published"
check "api trap15: it returns the token that is in fact live" "$(tip_of 7107)" "$out"
is_sha "api trap15: which is a claim" "$out"
check "api trap15: the tip was read five times before giving up" "5 4" \
  "$(($(grep -c . "$api_dir/reads") - 1)) $(grep -c . "$api_dir/sleeps")"
held="$out"
FAKE_READ_WHEN=post FAKE_READ_RAW='' FAKE_READ_RC=0 api renew 7107 "$held"
check "api trap15: renew with an empty answer after the swap exits 2 with the live token" "2 $(tip_of 7107)" "$rc $out"
check "api trap15: renew did publish" other "$([[ "$out" != "$held" ]] && echo other)"
says "api trap15: renew says that it may have" "UNKNOWN — renew may have updated agent-claim/7107"
held="$out"
FAKE_READ_WHEN=post FAKE_READ_RAW='' FAKE_READ_RC=0 FAKE_MOVE=fail-before api retire 7107 "$held"
check "api trap11: a failed delete whose tip cannot be read is UNKNOWN" "2  $held" "$rc $out $(tip_of 7107)"
FAKE_READ_WHEN=post FAKE_READ_FILTER='del(.data.repository.ref)' api retire 7107 "$held"
check "api trap11: a delete whose tip cannot be read is UNKNOWN too" "2 " "$rc $out"
says "api trap11: it says so" "UNKNOWN — retire of agent-claim/7107 could not be confirmed"
api retire 7107 "$held"
check "api trap11: the retry settles it" "0 " "$rc $(tip_of 7107)"
# GitHub can show the previous value for a moment: that is not a verdict.
FAKE_STALE_READS=3 api acquire 7108
check "api trap2: late reads of 'absent' do not hide a won claim" "0 $(tip_of 7108)" "$rc $out"
is_sha "api trap2: which is a claim" "$out"
held="$out"
FAKE_STALE_READS=3 api renew 7108 "$held"
check "api trap2: late reads of the old tip do not hide a renewal" "0 $(tip_of 7108)" "$rc $out"
FAKE_STALE_READS=3 api retire 7108 "$out"
check "api trap2: late reads of the old tip do not hide a retirement" "0 " "$rc $(tip_of 7108)"
# Even a late read that shows a claim retired before ours is not a lost race
# while GitHub says the swap was made.
FAKE_STALE_READS=2 FAKE_STALE_TIP="$held" api acquire 7108
check "api trap2: late reads of an earlier claim do not hide a won one" "0 $(tip_of 7108)" "$rc $out"
held="$out"
FAKE_STALE_READS=2 FAKE_MOVE=fail-after api renew 7108 "$held"
check "api trap2: nor do late reads of the old tip when the answer was a failure" "0 $(tip_of 7108)" "$rc $out"
drop 7108
held="$(plant 7108 10800)"
FAKE_STALE_READS=4 api acquire 7108 --takeover
check "api trap2: late reads of the stale tip do not hide a takeover" "0 $(tip_of 7108)" "$rc $out"
drop 7108

# --- A late read shows what the ref held a moment before (traps 2, 7 and 11). ---
# No single read that is not the wanted one is believed, whatever was answered.
earlier="$(rival_tip "an earlier claim, retired before ours")"
for late in absent "$earlier"; do
  name=earlier
  [[ "$late" != absent ]] || name=absent
  export FAKE_STALE_WHEN=always FAKE_STALE_TIP="$late"
  held="$(plant 7120 60)"
  for count in 1 4; do
    FAKE_STALE_READS="$count" api verify 7120 "$held"
    check "api late ($name): verify reads past $count late reads" "0 $held" "$rc $out"
  done
  FAKE_STALE_READS=4 api renew 7120 "$held"
  check "api late ($name): renew reads past four late reads before it" "0 $(tip_of 7120)" "$rc $out"
  is_sha "api late ($name): and its tip is a claim" "$out"
  held="$out"
  FAKE_STALE_READS=1 api retire 7120 "$held"
  check "api late ($name): retire deletes the claim that one late read hides" "0 " "$rc $(tip_of 7120)"
  held="$(plant 7120 60)"
  for count in 1 2 3 5; do
    FAKE_STALE_READS="$count" FAKE_MOVE=fail-before api retire 7120 "$held"
    check "api late ($name): a failed delete and $count late reads are UNKNOWN" "2  $held" "$rc $out $(tip_of 7120)"
    silent_on "api late ($name): a failed delete and $count late reads are no loss" "LOST"
  done
  FAKE_STALE_READS=6 FAKE_MOVE=fail-before FAKE_MOVE_ONCE=1 api retire 7120 "$held"
  if [[ "$name" == earlier ]]; then
    check "api late ($name): six late reads of it are no loss and no retirement either" "2 $held" "$rc $(tip_of 7120)"
  fi
  drop 7120
  unset FAKE_STALE_WHEN

  for count in 1 4; do
    FAKE_STALE_READS="$count" FAKE_MOVE=fail-after FAKE_MOVE_ONCE=1 api acquire 7120
    check "api late ($name): acquire wins past $count late reads behind a failure" "0 $(tip_of 7120)" "$rc $out"
    is_sha "api late ($name): and that tip is a claim" "$out"
    drop 7120
  done
  for fault in fail-after none; do
    FAKE_STALE_READS=5 FAKE_MOVE="$fault" FAKE_MOVE_ONCE=1 api acquire 7120
    check "api late ($name): five late reads after acquire ($fault) are UNKNOWN, with the live token" \
      "2 $(tip_of 7120)" "$rc $out"
    is_sha "api late ($name): which is a claim ($fault)" "$out"
    silent_on "api late ($name): and no loss ($fault)" "LOST"
    drop 7120
    held="$(plant 7120 60)"
    FAKE_STALE_READS=1 FAKE_MOVE="$fault" FAKE_MOVE_ONCE=1 api renew 7120 "$held"
    check "api late ($name): renew holds past one late read ($fault)" "0 $(tip_of 7120)" "$rc $out"
    held="$out"
    FAKE_STALE_READS=5 FAKE_MOVE="$fault" FAKE_MOVE_ONCE=1 api renew 7120 "$held"
    check "api late ($name): five late reads after renew ($fault) are UNKNOWN, with the live token" \
      "2 $(tip_of 7120)" "$rc $out"
    says "api late ($name): and both tokens are named ($fault)" "candidate-sha=$out, previous $held"
    silent_on "api late ($name): renew is no loss ($fault)" "LOST"
    drop 7120
  done
  unset FAKE_STALE_TIP
done
# Before its swap, acquire reads a held number five times: it may be free.
for count in 1 4; do
  FAKE_STALE_WHEN=always FAKE_STALE_TIP="$earlier" FAKE_STALE_READS="$count" api acquire 7122
  check "api late: acquire wins a number that $count late reads show as held" "0 $(tip_of 7122)" "$rc $out"
  is_sha "api late: and its tip is a claim ($count)" "$out"
  check "api late: having swapped from absent ($count)" "$zero_sha $out false" "$(swap 1)"
  drop 7122
done
held="$(plant 7122 60)"
FAKE_STALE_WHEN=always FAKE_STALE_TIP=absent FAKE_STALE_READS=1 api acquire 7122
check "api late: a late absent read does not win a held number" "1  $held" "$rc $out $(tip_of 7122)"
FAKE_READ_AT=2 FAKE_READ_RAW='{"data":' api acquire 7122
check "api late: acquire that cannot read again is UNKNOWN" "2  0 $held" "$rc $out $(posts) $(tip_of 7122)"
silent_on "api late: and it claims no loss" "LOST"
drop 7122

# A failing sleep may not end a run that has sent its swap: exit 1 and no token
# would read as a lost race for a claim that is live.
export FAKE_SLEEP_RC=1
FAKE_STALE_READS=5 api acquire 7123
check "api settle: acquire survives a failing sleep, with the live token" "2 $(tip_of 7123)" "$rc $out"
is_sha "api settle: which is a claim" "$out"
drop 7123
FAKE_STALE_READS=2 api acquire 7123
check "api settle: acquire wins past late reads and a failing sleep" "0 $(tip_of 7123)" "$rc $out"
held="$out"
FAKE_STALE_READS=5 api renew 7123 "$held"
check "api settle: renew survives a failing sleep, with the live token" "2 $(tip_of 7123)" "$rc $out"
held="$out"
FAKE_STALE_WHEN=always FAKE_STALE_TIP=absent FAKE_STALE_READS=2 api verify 7123 "$held"
check "api settle: verify survives a failing sleep" "0 $held" "$rc $out"
FAKE_MOVE=fail-before api retire 7123 "$held"
check "api settle: an unconfirmed retire survives a failing sleep" "2 $held" "$rc $(tip_of 7123)"
FAKE_MOVE=fail-after api retire 7123 "$held"
check "api settle: a confirmed retire survives a failing sleep" "0 " "$rc $(tip_of 7123)"
unset FAKE_SLEEP_RC

# Nothing read after an accepted swap makes it a loss, not even a confirmed tip.
rival="$(rival_tip "after an accepted swap")"
rival_hook 7120 "$rival"
FAKE_AFTER_MOVE="$tmp/rival-hook" api acquire 7120
check "api late: another tip after an accepted acquire is UNKNOWN" "2 $rival" "$rc $(tip_of 7120)"
is_sha "api late: and returns the token of the accepted swap" "$out"
held="$(plant 7120 60)"
FAKE_AFTER_MOVE="$tmp/rival-hook" api renew 7120 "$held"
check "api late: another tip after an accepted renew is UNKNOWN" "2 $rival" "$rc $(tip_of 7120)"
is_sha "api late: and returns the token of the accepted renewal" "$out"
# The tip the swap started from is never another holder's.
held="$(plant 7120 10800)"
FAKE_MOVE=fail-before FAKE_MOVE_ONCE=1 api acquire 7120 --takeover
check "api late: a takeover that left the judged tip in place is UNKNOWN" "2 $held" "$rc $(tip_of 7120)"
FAKE_MOVE=fail-before FAKE_MOVE_ONCE=1 api renew 7120 "$held"
check "api late: a renew that left the held tip in place is UNKNOWN" "2 $held" "$rc $(tip_of 7120)"
FAKE_MOVE=fail-before FAKE_MOVE_ONCE=1 api retire 7120 "$held"
check "api late: a delete that left the held tip in place is UNKNOWN" "2 $held" "$rc $(tip_of 7120)"
# An answer that only resembles success is none: with it, one late "absent"
# read would report a claim retired while it is live.
while IFS='|' read -r name raw; do
  FAKE_STALE_READS=1 FAKE_STALE_TIP=absent FAKE_MOVE=lie FAKE_MOVE_RAW="$raw" api retire 7120 "$held"
  check "api late: $name is no success" "2 $held" "$rc $(tip_of 7120)"
done <<'ROWS'
an answer with data and errors|{"data":{"updateRefs":{"clientMutationId":null}},"errors":[{"message":"Something went wrong"}]}
two answers|{"data":{"updateRefs":{"clientMutationId":null}}} {"data":{"updateRefs":{"clientMutationId":null}}}
a null answer|{"data":{"updateRefs":null}}
no answer to the mutation|{"data":{}}
an answer without the field that was asked for|{"data":{"updateRefs":{}}}
ROWS
drop 7120
# Five absent reads count only in a row, and a read that fails is not one.
FAKE_READ_AT=4 FAKE_READ_RAW='{"data":' api retire 7120 "$held"
check "api late: absent reads around one that failed prove nothing" "2 " "$rc $(tip_of 7120)"
some_tip=".data.repository.ref = {name: \"agent-claim/7120\", prefix: \"refs/heads/\", target: {__typename: \"Commit\",
  oid: \"$earlier\", committedDate: \"2026-11-29T14:00:00Z\", tree: {oid: \"$main_tree\"}}}"
FAKE_READ_AT=2 FAKE_READ_FILTER="$some_tip" api retire 7120 "$held"
check "api late: four absent reads after another tip prove nothing" "2 " "$rc $(tip_of 7120)"
rival="$(rival_tip "behind one late read")"
rival_hook 7120 "$rival"
FAKE_BEFORE_MOVE="$tmp/rival-hook" FAKE_STALE_READS=1 FAKE_STALE_TIP=absent api acquire 7120
check "api late: another tip is read twice, whatever was read before it" "1 4 $rival" "$rc $(reads) $(tip_of 7120)"
drop 7120
held="$(plant 7120 60)"
FAKE_STALE_WHEN=always FAKE_STALE_READS=1 FAKE_STALE_TIP=absent FAKE_READ_AT=2 FAKE_READ_RAW='{"data":' api verify 7120 "$held"
check "api late: verify that cannot read again is UNKNOWN" "2 " "$rc $out"
silent_on "api late: and no loss" "LOST"
FAKE_STALE_WHEN=always FAKE_STALE_READS=1 FAKE_STALE_TIP=absent FAKE_READ_AT=2 FAKE_READ_RAW='{"data":' api renew 7120 "$held"
check "api late: renew that cannot read again is UNKNOWN" "2  $held" "$rc $out $(tip_of 7120)"
silent_on "api late: and it is no loss either" "LOST"
drop 7120
api verify 7120 "$held"
check "api late: a claim that is gone is lost after five reads" "1 5" "$rc $(reads)"
# A retired holder really is told so: another tip, confirmed.
rival="$(rival_tip "the holder that followed")"
rival_hook 7120 "$rival"
bash "$tmp/rival-hook"
api retire 7120 "$held"
check "api trap5: retire of another holder's claim loses and leaves it" "1 $rival" "$rc $(tip_of 7120)"
check "api trap5: having sent only a delete of its own sha" "$held $zero_sha false" "$(swap 1)"
FAKE_MOVE=fail-before api retire 7120 "$held"
check "api trap5: without an answer it is UNKNOWN" "2 $rival" "$rc $(tip_of 7120)"
drop 7120

# --- A renewal keeps its own tree, however far the default branch has moved. ----
held="$(plant 7121 60)"
grown_tree="$(printf '100644 blob %s\tGROWN\n' "$(printf 'grown\n' | git --git-dir="$bare" hash-object -w --stdin)" |
  git --git-dir="$bare" mktree)"
git --git-dir="$bare" update-ref refs/heads/main \
  "$(git --git-dir="$bare" commit-tree "$grown_tree" -p "$main_tip" -m "chore: the default branch moves")" "$main_tip"
api renew 7121 "$held"
check "api trap13: renew carries the held claim's tree" "0 $main_tree" "$rc $(jq -r .tree "$api_dir/posts")"
check "api trap13: fixture — the default branch has another tree" other \
  "$([[ "$(git --git-dir="$bare" rev-parse 'main^{tree}')" != "$main_tree" ]] && echo other)"
git --git-dir="$bare" update-ref refs/heads/main "$main_tip"
drop 7121

# --- An answer that cannot be read is never "absent" and never a lost race. ----
held="$(plant 7109 10800)"
unreadable=0
while IFS= read -r row; do
  [[ -n "$row" ]] || continue
  unreadable=$((unreadable + 1))
  name="${row%%|*}"
  filter="${row#*|}"
  # Every command reads through the same function, so each command meets the
  # first two rows, and every row meets the two commands that could do damage.
  commands="retire takeover"
  [[ "$unreadable" -gt 2 ]] || commands="tip verify is-stale renew retire acquire takeover"
  for command in $commands; do
    case "$command" in
    tip | is-stale | acquire) set -- "$command" 7109 ;;
    verify | renew | retire) set -- "$command" 7109 "$held" ;;
    takeover) set -- acquire 7109 --takeover ;;
    esac
    case "$name" in
    raw-*) FAKE_READ_RAW="$filter" api "$@" ;;
    failed-*) FAKE_READ_RAW="$filter" FAKE_READ_RC=1 api "$@" ;;
    status-*) FAKE_READ_FILTER="$filter" FAKE_READ_RC=1 api "$@" ;;
    *) FAKE_READ_FILTER="$filter" api "$@" ;;
    esac
    check "api unreadable ($name): $command exits 2, says nothing on stdout and changes nothing" "2  0 0 $held" \
      "$rc $out $(posts) $(moves) $(tip_of 7109)"
    silent_on "api unreadable ($name): $command claims neither a loss nor an absence" "LOST"
    silent_on "api unreadable ($name): $command is not told there is nothing there" "nothing to"
  done
  # A fault in anything but the claim itself is just as unreadable when no claim
  # is there, and that is where it could be taken for "absent".
  case "$name" in
  another-ref | another-prefix | tip-* | short-tip | zero-tip | no-tip* | no-date | odd-date | date-*) continue ;;
  raw-*) FAKE_READ_RAW="$filter" api retire 7119 "$held" ;;
  failed-*) FAKE_READ_RAW="$filter" FAKE_READ_RC=1 api retire 7119 "$held" ;;
  status-*) FAKE_READ_FILTER="$filter" FAKE_READ_RC=1 api retire 7119 "$held" ;;
  *) FAKE_READ_FILTER="$filter" api retire 7119 "$held" ;;
  esac
  check "api unreadable ($name): an absent claim is UNKNOWN too" "2  0" "$rc $out $(moves)"
done <<'ROWS'
no-ref-field|del(.data.repository.ref)
failed-5xx|{"message":"Bad gateway"}
status-only|.
raw-empty|
raw-truncated|{"data":{"repository":
raw-html|<html>502</html>
raw-list|[]
raw-null|null
raw-null-data|{"data":null}
failed-null-repository|{"data":{"repository":null},"errors":[{"type":"NOT_FOUND"}]}
errors-beside-data|.errors = [{"message": "Something went wrong"}]
two-answers|., .
null-repository|.data.repository = null
no-id|del(.data.repository.id)
odd-id|.data.repository.id = "R x"
no-name|del(.data.repository.nameWithOwner)
another-repository|.data.repository.nameWithOwner = "example-org/another"
no-default|.data.repository.defaultBranchRef = null
short-default|.data.repository.defaultBranchRef.target.oid = "abc123"
no-default-tree|del(.data.repository.defaultBranchRef.target.tree)
default-not-a-commit|.data.repository.defaultBranchRef.target.__typename = "Tag"
another-ref|.data.repository.ref.name = "agent-claim/71090"
another-prefix|.data.repository.ref.prefix = "refs/tags/"
tip-not-a-commit|.data.repository.ref.target.__typename = "Tag"
short-tip|.data.repository.ref.target.oid |= .[0:12]
zero-tip|.data.repository.ref.target.oid = "0000000000000000000000000000000000000000"
no-tip|del(.data.repository.ref.target.oid)
no-tip-tree|del(.data.repository.ref.target.tree)
no-date|del(.data.repository.ref.target.committedDate)
odd-date|.data.repository.ref.target.committedDate = "yesterday"
date-before-1970|.data.repository.ref.target.committedDate = "1960-01-01T00:00:00Z"
ROWS
check "api unreadable: fixture — every row ran" 31 "$unreadable"
drop 7109

# --- A candidate GitHub did not create, sign or keep (traps 13, 17 and 9). -----
candidate_fault() { # <name> [every] — the switch is in the environment
  local name="$1" held
  api acquire 7110
  check "api candidate ($name): acquire exits 2, publishes nothing and prints no token" "2  0 " \
    "$rc $out $(moves) $(tip_of 7110)"
  # Renewal and takeover build their candidate with the same function.
  [[ "${2-}" == every ]] || return 0
  held="$(plant 7110 60)"
  api renew 7110 "$held"
  check "api candidate ($name): renew exits 2 and keeps the held tip" "2  0 $held" \
    "$rc $out $(moves) $(tip_of 7110)"
  held="$(plant 7110 10800)"
  api acquire 7110 --takeover
  check "api candidate ($name): takeover exits 2 and keeps the stale tip" "2  0 $held" \
    "$rc $out $(moves) $(tip_of 7110)"
  drop 7110
}
FAKE_UNSIGNED=1 candidate_fault "not signed, as for a personal token" every
FAKE_POST_RAW='{"message":"Bad gateway"}' FAKE_POST_RC=1 candidate_fault "create failed"
FAKE_POST_RC=1 candidate_fault "create answered whole, with a failure status"
FAKE_BACK_RC=1 candidate_fault "read-back whole, with a failure status"
FAKE_POST_RAW='{"sha":' candidate_fault "create answer truncated"
FAKE_POST_RAW='' candidate_fault "create answer empty"
FAKE_POST_FILTER='del(.sha)' candidate_fault "create answer without a sha"
FAKE_POST_FILTER='.sha |= .[0:12]' candidate_fault "create answer with a short sha"
FAKE_POST_FILTER='., .' candidate_fault "two create answers"
FAKE_BACK_RAW='{"message":"Bad gateway"}' FAKE_BACK_RC=1 candidate_fault "read-back failed" every
FAKE_BACK_RAW='' candidate_fault "read-back empty"
FAKE_BACK_RAW='{"sha":' candidate_fault "read-back truncated"
FAKE_BACK_FILTER='., .' candidate_fault "two read-backs"
while IFS='|' read -r name filter; do
  FAKE_BACK_FILTER="$filter" candidate_fault "$name"
done <<'ROWS'
no verification|del(.verification)
verified is not a boolean|.verification.verified = "true"
another reason than valid|.verification.reason = "unknown_key"
no reason|del(.verification.reason)
another sha|.sha = "1111111111111111111111111111111111111111"
another tree|.tree.sha = "1111111111111111111111111111111111111111"
another parent|.parents[0].sha = "1111111111111111111111111111111111111111"
a second parent|.parents += [{"sha": "1111111111111111111111111111111111111111"}]
no parents|.parents = []
another message|.message = "chore: agent-claim"
no committer date|del(.committer.date)
ROWS
FAKE_POST_FILTER='.sha = "../../../../user"' candidate_fault "create answer that is a path"
check "api candidate: a sha that is a path is never requested" "POST graphql POST repos/$API_REPO/git/commits" \
  "$(tr '\n' ' ' <"$api_dir/calls" | sed 's/ $//')"
FAKE_UNSIGNED=1 api acquire 7110
says "api trap17: an unsigned candidate is named as such" "did not sign and verify the claim candidate"
FAKE_DATE=$(($(date -u +%s) - 1200)) candidate_fault "a lease clock twenty minutes behind" every
FAKE_DATE=$(($(date -u +%s) + 1200)) candidate_fault "a lease clock twenty minutes ahead"
export GIT_AUTHOR_DATE="2020-01-01T00:00:00Z" GIT_COMMITTER_DATE="2020-01-01T00:00:00Z"
api acquire 7110
unset GIT_AUTHOR_DATE GIT_COMMITTER_DATE
check "api trap9: inherited Git dates do not reach the claim" "0 message parents tree" \
  "$rc $(jq -r 'keys | join(" ")' "$api_dir/posts")"
api is-stale 7110
check "api trap9: the claim's lease is fresh" 1 "$rc"
drop 7110

# --- Takeover: the lease and the swap (traps 4, 5 and 14). ---------------------
held="$(plant 7111 60)"
api acquire 7111 --takeover
check "api trap4: takeover of a live claim is refused" "1  0 $held" "$rc $out $(moves) $(tip_of 7111)"
says "api trap4: the refusal names the lease" "REFUSED takeover — claim is still within the 2h lease"
held="$(plant 7111 7100)"
api acquire 7111 --takeover
check "api trap4: takeover just inside the lease is refused" "1 $held" "$rc $(tip_of 7111)"
api is-stale 7111
check "api trap4: a claim just inside the lease is live" 1 "$rc"
held="$(plant 7111 -7200)"
api acquire 7111 --takeover
check "api trap4: a claim dated ahead of this host is live" "1 $held" "$rc $(tip_of 7111)"
held="$(plant 7111 7260)"
api is-stale 7111
check "api trap4: a claim just past the lease is stale" 0 "$rc"
api acquire 7111
check "api trap4: a stale claim is still held without --takeover" "1  $held" "$rc $out $(tip_of 7111)"
for lease in 0 1; do
  api acquire 7111 --takeover --lease-hours "$lease"
  check "api trap14: a ${lease}h lease is refused before any call" "2 $held absent" \
    "$rc $(tip_of 7111) $([[ -f "$api_dir/calls" ]] && echo called || echo absent)"
done
api acquire 7111 --takeover --lease-hours 3
check "api trap4: a longer lease is respected" "1 $held" "$rc $(tip_of 7111)"
api acquire 7111 --takeover
check "api trap4: takeover past the lease exits 0" "0 $(tip_of 7111)" "$rc $out"
is_sha "api trap8: takeover stdout is exactly one full sha" "$out"
check "api trap4: takeover is ONE swap from the judged tip, so the ref is never absent in between" \
  "refs/heads/agent-claim/7111 $held $out true" "$(cat "$api_dir/moves")"
api acquire 7111 --takeover
check "api trap4: a third claimant loses to the takeover" 1 "$rc"
drop 7111
api acquire 7111 --takeover
check "api trap4: takeover of a free number is an ordinary create" \
  "0 refs/heads/agent-claim/7111 0000000000000000000000000000000000000000 $out false" "$rc $(cat "$api_dir/moves")"
drop 7111

# --- Trap 16 — a pull-request number needs the head that was re-read. ----------
head1="$(rival_tip head-1)"
head2="$(rival_tip head-2)"
held="$(plant 7112 10800)"
echo "$head2" >"$api_dir/pull-7112"
api acquire 7112 --takeover
check "api trap16: takeover without --pr-head exits 2" "2  0 $held" "$rc $out $(posts) $(tip_of 7112)"
says "api trap16: the refusal asks for the head that was re-read" "is a pull request"
silent_on "api trap16: the refusal does not print the current head" "$head2"
api acquire 7112 --takeover --pr-head "$head1"
check "api trap16: takeover naming a head that moved exits 1" "1  0 $held" "$rc $out $(posts) $(tip_of 7112)"
says "api trap16: a moved head is refused as a moved head" "not the head you re-read"
silent_on "api trap16: that refusal does not print the current head either" "$head2"
while IFS='|' read -r name filter; do
  for given in none current; do
    set -- acquire 7112 --takeover
    [[ "$given" == none ]] || set -- "$@" --pr-head "$head2"
    FAKE_READ_FILTER="$filter" api "$@"
    check "api trap16: $name is UNKNOWN (--pr-head: $given)" "2  0 $held" "$rc $out $(posts) $(tip_of 7112)"
    silent_on "api trap16: $name is not read as an issue (--pr-head: $given)" "is not a pull request"
  done
done <<'ROWS'
a missing subject|del(.data.repository.issueOrPullRequest)
a null subject|.data.repository.issueOrPullRequest = null
another number|.data.repository.issueOrPullRequest.number = 1
another kind|.data.repository.issueOrPullRequest.__typename = "Discussion"
a missing kind|del(.data.repository.issueOrPullRequest.__typename)
a missing head|del(.data.repository.issueOrPullRequest.headRefOid)
a short head|.data.repository.issueOrPullRequest.headRefOid |= .[0:12]
ROWS
api acquire 7112 --takeover --pr-head "$head2"
check "api trap16: takeover naming the current head exits 0" "0 $(tip_of 7112)" "$rc $out"
case "$(jq -r .message "$api_dir/posts")" in
*" takeover-pr-head=$head2") pass "api trap16: the claim commit records the head" ;;
*) fail "api trap16: the claim commit records the head" ;;
esac
api acquire 7112 --takeover --pr-head "$head2"
check "api trap16: the current head does not take over a live claim" 1 "$rc"
drop 7112
api acquire 7112 --takeover --pr-head "$head1"
check "api trap16: with no tip left, a moved head is still refused" "1 " "$rc $(tip_of 7112)"
api acquire 7112 --takeover
check "api trap16: with no tip left, the head is still required" "2 " "$rc $(tip_of 7112)"
api acquire 7112
check "api trap16: a plain acquire of a free pull-request number needs no head" 0 "$rc"
drop 7112
held="$(plant 7113 10800)"
api acquire 7113 --takeover --pr-head "$head2"
check "api trap16: --pr-head on an issue number exits 2" "2 $held" "$rc $(tip_of 7113)"
says "api trap16: it is refused as not a pull request" "is not a pull request"
api acquire 7113 --takeover
check "api trap16: an issue-number takeover needs no head" 0 "$rc"
drop 7113

# --- Trap 10 — the repository is named, and answers by exactly that name. ------
api_usage() { # <description> <args...>
  local description="$1"
  shift
  rm -f "$api_dir/calls"
  rc=0
  FAKE_GIT="$real_git_api" FAKE_BARE="$bare" FAKE_DIR="$api_dir" PATH="$api_shim:$PATH" \
    "$tool" "$@" >"$tmp/api-out" 2>"$tmp/api-err" || rc=$?
  check "api trap10: $description exits 2 before any call" "2 none" \
    "$rc $([[ -f "$api_dir/calls" ]] && echo called || echo none)"
}
api_usage "no repository" tip 7114 --transport api
api_usage "an empty repository" tip 7114 --transport api --repo ""
api_usage "a bare name" tip 7114 --transport api --repo api-fixture
api_usage "a path" tip 7114 --transport api --repo ../api-fixture
api_usage "a parent directory as the name" tip 7114 --transport api --repo example-org/..
api_usage "three segments" tip 7114 --transport api --repo example-org/api-fixture/x
api_usage "--unsigned, which only the git transport has" acquire 7114 --unsigned --transport api --repo example-org/api-fixture
api_usage "a query string" tip 7114 --transport api --repo 'example-org/api-fixture?x=1'
api_usage "--repo-dir beside --repo" tip 7114 --transport api --repo "$API_REPO" --repo-dir "$clone_a"
api_usage "--remote beside --repo" tip 7114 --transport api --repo "$API_REPO" --remote origin
api_usage "--repo without --transport api" tip 7114 --repo "$API_REPO" --repo-dir "$clone_a"
api_usage "an unknown transport" tip 7114 --transport ssh --repo "$API_REPO"
api_usage "an empty transport" tip 7114 --transport "" --repo "$API_REPO"
api_usage "a number that is not one" acquire 0 --transport api --repo "$API_REPO"
api_usage "renew without a token" renew 7114 --transport api --repo "$API_REPO"
api_usage "verify without a token" verify 7114 --transport api --repo "$API_REPO"
api_usage "retire without a token" retire 7114 --transport api --repo "$API_REPO"
held="$(plant 7114 60)"
for other in example-org/old-name example-org/API-fixture example-org/absent; do
  API_REPO="$other" api retire 7114 "$held"
  check "api trap10: $other is refused as UNKNOWN" "2  0 $held" "$rc $out $(moves) $(tip_of 7114)"
done
drop 7114
empty_path="$tmp/empty-path"
mkdir -p "$empty_path"
ln -s "$(command -v bash)" "$empty_path/bash"
ln -s /usr/bin/env "$empty_path/env"
for missing in gh jq; do
  rm -f "$empty_path/gh" "$empty_path/jq"
  if [[ "$missing" == gh ]]; then ln -s "$(command -v jq)" "$empty_path/jq"; else ln -s "$api_shim/gh" "$empty_path/gh"; fi
  rc=0
  PATH="$empty_path" "$tool" tip 7114 --transport api --repo "$API_REPO" >"$tmp/api-out" 2>"$tmp/api-err" || rc=$?
  check "api: without $missing the transport exits 2 and says so" "2 1" \
    "$rc $(grep -c "needs $missing" "$tmp/api-err" || true)"
done

# --- The two transports arbitrate on the same ref. -----------------------------
api acquire 7115
held="$out"
rc_git=0
"$tool" acquire 7115 --repo-dir "$clone_a" >/dev/null 2>&1 || rc_git=$?
check "api and git: git loses to an API claim" "1 $held" "$rc_git $(tip_of 7115)"
check "api and git: git verifies an API claim" "$held" "$("$tool" verify 7115 "$held" --repo-dir "$clone_a" 2>/dev/null)"
rc_git=0
"$tool" is-stale 7115 --repo-dir "$clone_a" >/dev/null 2>&1 || rc_git=$?
check "api and git: git reads an API claim's lease" 1 "$rc_git"
api renew 7115 "$held"
"$tool" retire 7115 "$out" --transport git --repo-dir "$clone_a" >/dev/null 2>&1
check "api and git: git retires a renewed API claim" "" "$(tip_of 7115)"
held="$("$tool" acquire 7115 --repo-dir "$clone_a" 2>/dev/null)"
api acquire 7115
check "api and git: the API loses to a git claim" "1  $held" "$rc $out $(tip_of 7115)"
api verify 7115 "$held"
check "api and git: the API verifies a git claim" "0 $held" "$rc $out"
api retire 7115 "$held"
check "api and git: the API retires a git claim" "0 " "$rc $(tip_of 7115)"
check "api: no call left the modelled endpoints or the github.com host" none \
  "$([[ -f "$api_dir/unexpected" ]] && cat "$api_dir/unexpected" || echo none)"
check "api: the API transport ran no git" none "$([[ -f "$api_dir/git-calls" ]] && cat "$api_dir/git-calls" || echo none)"

# ---------------------------------------------------------------------------
test_run_finished=1
if ((failures > 0)); then
  printf '\n%d failure(s)\n' "$failures" >&2
  exit 1
fi
printf '\nall agent-claim traps passed\n'
exit 0
