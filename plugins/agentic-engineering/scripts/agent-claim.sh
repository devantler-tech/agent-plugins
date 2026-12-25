#!/usr/bin/env bash
#
# agent-claim.sh — let one agent at a time hold an issue, so that no two agents
# build the same thing.
#
# Agents usually push work branches with names of their own, so a race settled on
# the branch name is never settled between them. This helper pushes a SINGLE shared ref
# `agent-claim/<issue>` that every instance derives from the issue number
# alone, BEFORE creating its own work branch. The push decides the
# race; the tip comparison (never the push's exit status) decides the winner.
#
# Seventeen traps, proven by the delivery, its review rounds and later runs — do not regress them:
#   1. Second non-force push is refused; ls-remote returns the winner's sha.
#   2. `git push … | tail` exits 0 on a REJECTED push — only the tip compare
#      is safe (never judge by exit status, never through a pipe).
#   3. Identical claim commits collide: every instance may commit as the same
#      login with the same message on the same parent in the same second,
#      yielding a byte-identical sha so BOTH pushes succeed. A portable nonce
#      in the message makes the commits distinct; fail closed when no entropy
#      source is available.
#   4. An unretired claim ref is a permanent lock (nothing sweeps
#      `agent-claim/*`). Retire on PR open; stale takeover needs BOTH evidence
#      gates (no open PR for the issue AND tip older than the lease).
#   5. Retirement must bind to the acquired SHA and compare-and-delete it; a
#      stale holder or observe/delete race must not erase a successor.
#   6. The remote default parent may not exist locally; fetch it before
#      constructing the empty claim commit.
#   7. A rejected create with no competing tip is a capability/service failure,
#      not a lost race.
#   8. Acquire stdout is the SHA only, including takeover; callers retain that
#      exact value as the ownership token used by retire.
#   9. Inherited Git dates must not backdate a new claim and expire its lease.
#  10. --repo-dir must resolve to that exact repository root; an uninitialized
#      submodule directory must never walk upward into the parent repository.
#  11. A failed delete followed by a failed tip query is unknown, not proof
#      that retirement succeeded.
#  12. Publication renews ownership with a fresh CAS-protected lease.
#  13. Replacement refs cannot change the tree pushed by a claim commit.
#  14. Production takeover never accepts a lease below two hours.
#  15. A failed post-push tip query reports UNKNOWN and returns the candidate
#      ownership token for recovery.
#  16. A commit that lands on a pull request after a stale PR-number tip must
#      not make that tip a permanent lock. Takeover of a pull-request number
#      names the head the caller re-read (--pr-head); the helper compares it
#      with the remote's refs/pull/<n>/head and records it in the claim commit.
#  17. A claim commit is signed and verified before any remote mutation, for
#      acquisition, renewal and takeover alike; a signing failure leaves the
#      previous tip untouched. `--unsigned` is the caller's explicit choice for
#      a repository that does not use signed commits; nothing else turns it off.
#
# The claim travels by git by default. An agent that can neither push a commit
# with git nor sign one locally names the API transport instead;
# every trap above holds there too, and the section that implements it says how.
# Both transports move the same ref, so they arbitrate against each other.
#
# Usage:
#   agent-claim.sh acquire <issue> [--remote NAME] [--repo-dir DIR]
#                                [--lease-hours N] [--takeover [--pr-head SHA]]
#                                [--unsigned]
#   agent-claim.sh renew   <issue> <acquired-sha> [--remote NAME] [--repo-dir DIR]
#                                [--unsigned]
#   agent-claim.sh verify  <issue> <expected-sha> [--remote NAME] [--repo-dir DIR]
#   agent-claim.sh tip     <issue> [--remote NAME] [--repo-dir DIR]
#   agent-claim.sh retire  <issue> <acquired-sha> [--remote NAME] [--repo-dir DIR]
#   agent-claim.sh is-stale <issue> [--remote NAME] [--repo-dir DIR]
#                                 [--lease-hours N]
#
# Every command takes --transport api --repo <owner>/<repo> in place of
# --remote and --repo-dir: it then claims through GitHub's API with the gh
# token, which must be a GitHub App's, and reads no local repository.
#
# acquire and renew sign the claim commit and check the signature, so git needs a
# signing key and a way to verify it. Pass --unsigned to both when the repository
# does not use signed commits.
#
# <issue> may also be a pull-request number: issues and PRs share one number
# sequence per repository, so finding-fix work on an existing PR is claimed as
# agent-claim/<pr-number> without colliding with any issue claim.
# Taking over a pull-request number needs --pr-head <full-sha>: the head at which
# the caller re-read the pull request's findings and checks. It is required when
# the remote publishes refs/pull/<issue>/head, refused when it does not, and
# must equal that ref. Any takeover is refused as UNKNOWN when
# the remote cannot show whether the number is a pull request.
#
# An exit 2 that prints a SHA means the claim may have been published: keep that
# token and retry verify/retire with it. After a renew, keep the previous token
# too, because the printed one may never have been published.
#
# Exit codes:
#   0  success (acquired / renewed / tip matches / retired / is stale)
#   1  lost the race / tip mismatch / not stale / the pull request's head moved
#   2  usage error / missing entropy / unsafe arguments / a failed remote read
set -Eeuo pipefail

DEFAULT_REMOTE="origin"
DEFAULT_LEASE_HOURS=2
REF_PREFIX="refs/heads/agent-claim"
UNSIGNED_HINT="set up commit signing, or pass --unsigned if this repository does not use signed commits"

fail() {
  echo "agent-claim: $*" >&2
  exit 2
}

usage() {
  sed -n '/^# Usage:/,/^# Exit codes:/p' "$0" | sed 's/^# \{0,1\}//' | sed '$d'
}

# Portable entropy — fail closed when none is available (trap 3). Prefer
# /dev/urandom (Linux + macOS); never soft-fail back to a fixed message.
claim_nonce() {
  [[ -r /dev/urandom ]] ||
    fail "no portable entropy source (/dev/urandom unreadable); refusing to claim with a fixed message (trap 3)"
  # 16 bytes hex, no whitespace. `od` is POSIX; tr strips the spaces od
  # inserts between bytes on some platforms. A pipeline failure or malformed
  # result is unavailable entropy, never an empty/fixed nonce.
  local nonce
  nonce="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')" ||
    fail "portable entropy read failed; refusing to claim with a fixed message (trap 3)"
  [[ "$nonce" =~ ^[0-9a-f]{32}$ ]] ||
    fail "portable entropy read returned malformed data; refusing to claim with a fixed message (trap 3)"
  printf '%s\n' "$nonce"
}

# Resolve the claim ref name for an issue number. Caller must already have
# validated the issue via require_issue — this only formats.
claim_ref() {
  printf '%s/%s' "$REF_PREFIX" "$1"
}

# Short name used by git push (heads/… without refs/).
claim_branch() {
  printf 'agent-claim/%s' "$1"
}

# Validate issue BEFORE any command substitution — `exit` inside $(…) only
# kills the subshell, so a bad issue would otherwise soft-fail into exit 1.
require_issue() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]] || fail "issue must be a positive integer (got '$1')"
}

# `git -C <ordinary-directory>` searches parent directories for a repository.
# That convenience is unsafe here: an uninitialized submodule is an ordinary
# directory inside its parent repository, so a missed initialization would otherwise
# claim the same-numbered issue against the parent remote. Require --repo-dir
# to name the exact physical repository root before any remote operation.
validate_repo_dir() {
  [[ -n "$REPO_DIR" ]] || return 0
  [[ -d "$REPO_DIR" ]] || fail "--repo-dir is not a directory: '$REPO_DIR'"

  local requested_root resolved_root
  requested_root="$(cd -P -- "$REPO_DIR" 2>/dev/null && pwd)" ||
    fail "could not resolve --repo-dir: '$REPO_DIR'"
  resolved_root="$(git -C "$REPO_DIR" rev-parse --show-toplevel 2>/dev/null)" ||
    fail "--repo-dir is not an initialized git repository: '$REPO_DIR'"
  resolved_root="$(cd -P -- "$resolved_root" 2>/dev/null && pwd)" ||
    fail "could not resolve repository root for --repo-dir: '$REPO_DIR'"

  [[ "$resolved_root" == "$requested_root" ]] ||
    fail "--repo-dir must name the repository root exactly (requested '$requested_root', resolved '$resolved_root'); initialize the submodule first"
  REPO_DIR="$requested_root"
}

# git wrapper scoped to --repo-dir when set.
git_c() {
  if [[ -n "${REPO_DIR}" ]]; then
    git -C "$REPO_DIR" "$@"
  else
    git "$@"
  fi
}

# Object reads and writes must ignore shared refs/replace entries. A replacement
# can otherwise make `<parent>^{tree}` resolve to unrelated local bytes while
# the commit still records the original parent SHA, uploading those bytes when
# the coordination ref is pushed (trap 13).
git_c_no_replace() {
  if [[ -n "${REPO_DIR}" ]]; then
    git --no-replace-objects -C "$REPO_DIR" "$@"
  else
    git --no-replace-objects "$@"
  fi
}

# Read the remote tip of the claim ref. Empty string when the ref is absent.
remote_tip() {
  local issue="$1"
  local ref
  ref="$(claim_ref "$issue")"
  # Match exact ref; awk prints the sha only. No pipe after push elsewhere.
  git_c ls-remote "$REMOTE" "$ref" | awk '{print $1; exit}'
}

# Head of pull request <n> as the remote publishes it: the forge keeps
# refs/pull/<n>/head for every pull request, open or closed, and for no issue.
# remote_pull_head <n> <claim-tip> prints the head, or nothing once the number
# is SHOWN not to be a pull request.
#
# It reads every ref the remote advertises, with no pattern, and picks the ref
# out here by its exact name. Asking the remote for the one ref, or for
# `refs/pull/*/head`, is a filtered read: ls-remote exits 0 when nothing
# matches, so an answer that left the ref out would read exactly like an issue
# number and skip the gate below. A pattern also matches the TAIL of a ref, so
# a branch named `x/refs/pull/<n>/head` would read as a pull request.
#
# Absence counts only when the same listing shows what is known to be there:
# the claim tip the caller just read, when there is one, and at least one
# pull-request head. Returns 1 when the read fails, 3 when the remote shows no
# pull-request head for any number (nothing there can then be shown to be an
# issue) and 4 when the listing does not show the claim tip. One assumption is
# left, and no question a client can ask removes it: that a listing asked for
# without a pattern, and answered with success, is everything the remote
# advertises.
remote_pull_head() {
  local all
  all="$(git_c ls-remote "$REMOTE")" || return 1
  awk -v ref="refs/pull/$1/head" -v claim="$(claim_ref "$1")" -v tip="${2-}" '
    $2 == claim && $1 == tip { shown = 1 }
    $2 ~ /^refs\/pull\/[1-9][0-9]*\/head$/ { seen = 1; if ($2 == ref) head = $1 }
    END {
      if (tip != "" && !shown) exit 4
      if (!seen) exit 3
      if (head != "") print head
    }
  ' <<<"$all"
}

# Trap 16 — the takeover gate for a pull-request number.
#
# An issue's takeover is gated on "no open PR" (the caller's read) plus the
# lease. A pull-request number has no such gate — the PR is open by definition
# — and the gate that used to stand in for it, "no commit on the PR newer than
# the tip", turned any later commit into a permanent lock, including one the
# holder never made. What that gate protected was rebuilding a fix that had
# already landed, and a re-read of the pull request at its current head
# protects the same thing without the deadlock. So the caller names the head
# it re-read and this refuses any other: a head read before the newest commit
# is not the current head.
#
# Neither refusal prints the current head. It has to come from the caller's own
# read of the pull request, or naming it would prove nothing.
require_pr_head_for_takeover() {
  local issue="$1" claim_tip="${2-}" live read_rc=0
  live="$(remote_pull_head "$issue" "$claim_tip")" || read_rc=$?
  case "$read_rc" in
  0) ;;
  3) fail "UNKNOWN — ${REMOTE} shows no pull-request head for any number, so #${issue} cannot be shown to be an issue; refusing takeover" ;;
  4) fail "UNKNOWN — the refs ${REMOTE} listed do not show the claim tip ${claim_tip} that was just read, so the listing cannot show #${issue} is an issue either; refusing takeover" ;;
  *) fail "UNKNOWN — could not list the refs of ${REMOTE}; refusing takeover" ;;
  esac
  if [[ -z "$live" ]]; then
    [[ -z "$PR_HEAD" ]] ||
      fail "--pr-head was given, but ${REMOTE} publishes no refs/pull/${issue}/head: #${issue} is not a pull request there"
    return 0
  fi
  [[ "$live" =~ ^[0-9a-f]{40}$ ]] ||
    fail "UNKNOWN — refs/pull/${issue}/head on ${REMOTE} is not a full SHA; refusing takeover"
  [[ -n "$PR_HEAD" ]] ||
    fail "#${issue} is a pull request: re-read its findings and checks at its current head, then pass --pr-head <full-sha> with --takeover"
  if [[ "$PR_HEAD" != "$live" ]]; then
    echo "agent-claim: REFUSED takeover — pull request #${issue} is not at ${PR_HEAD}, so that is not the head you re-read; read it again at its current head" >&2
    exit 1
  fi
}

# Committer unix time of a remote tip, via a local fetch of that single ref.
# Used only for the stale-takeover evidence gate (trap 4).
tip_committer_unix() {
  local issue="$1"
  local tip="$2"
  local tmp_ref="refs/agent-claim-probe/${issue}-$$"
  # Fetch the tip into a throwaway local ref so we can read its committer date
  # without checking it out. Clean up either way.
  if ! git_c fetch --quiet "$REMOTE" "+${tip}:${tmp_ref}" 2>/dev/null; then
    git_c update-ref -d "$tmp_ref" 2>/dev/null || true
    return 1
  fi
  local ts
  ts="$(git_c_no_replace log -1 --format=%ct "$tmp_ref" 2>/dev/null || true)"
  git_c update-ref -d "$tmp_ref" 2>/dev/null || true
  [[ -n "$ts" ]] || return 1
  printf '%s' "$ts"
}

cmd_tip() {
  local issue="$1"
  require_issue "$issue"
  local tip
  if ! tip="$(remote_tip "$issue")"; then
    fail "UNKNOWN — could not query $(claim_branch "$issue")"
  fi
  if [[ -z "$tip" ]]; then
    echo "agent-claim: no tip for $(claim_branch "$issue")" >&2
    exit 1
  fi
  printf '%s\n' "$tip"
}

cmd_verify() {
  local issue="$1"
  local expected="$2"
  require_issue "$issue"
  [[ "$expected" =~ ^[0-9a-f]{7,40}$ ]] || fail "expected-sha looks invalid: '$expected'"
  local tip
  if ! tip="$(remote_tip "$issue")"; then
    fail "UNKNOWN — could not verify $(claim_branch "$issue"); retain $expected and retry"
  fi
  if [[ -z "$tip" ]]; then
    echo "agent-claim: LOST — $(claim_branch "$issue") is absent (expected $expected)" >&2
    exit 1
  fi
  # Accept exact match or unambiguous prefix (abbreviated expected vs full tip).
  if [[ "$tip" == "$expected" || "$tip" == "$expected"* ]]; then
    printf '%s\n' "$tip"
    exit 0
  fi
  echo "agent-claim: LOST — tip $tip is not yours (expected $expected)" >&2
  exit 1
}

# Returns 0 when the tip is past the lease, 1 when live/absent. Does not exit
# the process — callers that need a CLI exit use cmd_is_stale.
claim_is_stale() {
  local issue="$1"
  local tip
  tip="$(remote_tip "$issue")" || return 2
  [[ -n "$tip" ]] || return 1
  local ts now age_hours
  ts="$(tip_committer_unix "$issue" "$tip")" || return 2
  now="$(date -u +%s)"
  age_hours=$(((now - ts) / 3600))
  ((age_hours >= LEASE_HOURS))
}

cmd_is_stale() {
  local issue="$1"
  require_issue "$issue"
  local tip
  if ! tip="$(remote_tip "$issue")"; then
    fail "UNKNOWN — could not query $(claim_branch "$issue") for staleness"
  fi
  if [[ -z "$tip" ]]; then
    echo "agent-claim: no claim tip — nothing to judge stale" >&2
    exit 1
  fi
  local ts now age_hours
  ts="$(tip_committer_unix "$issue" "$tip")" || fail "could not read committer date for tip $tip"
  now="$(date -u +%s)"
  age_hours=$(((now - ts) / 3600))
  if ((age_hours >= LEASE_HOURS)); then
    echo "agent-claim: STALE — tip $tip age=${age_hours}h lease=${LEASE_HOURS}h"
    exit 0
  fi
  echo "agent-claim: LIVE — tip $tip age=${age_hours}h lease=${LEASE_HOURS}h" >&2
  exit 1
}

cmd_retire() {
  local issue="$1"
  local expected="$2"
  require_issue "$issue"
  [[ "$expected" =~ ^[0-9a-f]{40}$ ]] || fail "acquired-sha must be the full SHA returned by acquire/renew (got '$expected')"
  local branch
  branch="$(claim_branch "$issue")"
  local tip
  if ! tip="$(remote_tip "$issue")"; then
    fail "UNKNOWN — could not query ${branch} before retire; retain $expected and retry"
  fi
  if [[ -z "$tip" ]]; then
    echo "agent-claim: nothing to retire — ${branch} absent"
    exit 0
  fi
  # Ownership comes from the SHA returned by acquire, never from whichever tip
  # happens to be present when retire runs. A stale holder may wake after a
  # takeover; observing the successor's tip does not authorize deleting it.
  if [[ "$tip" != "$expected" ]]; then
    echo "agent-claim: LOST — cannot retire ${branch}; tip $tip is not the acquired tip $expected" >&2
    exit 1
  fi
  # Compare-and-delete against the acquired tip. This also closes the later
  # observe→delete race: a rival retirement/reacquire makes the lease fail.
  local err_file
  err_file="$(mktemp "${TMPDIR:-/tmp}/agent-claim-retire.XXXXXX")" ||
    fail "could not create private stderr capture for retire"
  if ! git_c push --quiet --force-with-lease="refs/heads/${branch}:${expected}" \
    "$REMOTE" ":${branch}" 2>"$err_file"; then
    local err remaining
    err="$(<"$err_file")"
    rm -f "$err_file"
    if ! remaining="$(remote_tip "$issue")"; then
      fail "retire of ${branch} failed and the remote tip could not be confirmed: ${err:-unknown error}"
    fi
    if [[ -z "$remaining" ]]; then
      echo "agent-claim: retired ${branch} (already absent)"
      exit 0
    fi
    fail "retire of ${branch} failed: ${err:-unknown error}"
  fi
  rm -f "$err_file"
  echo "agent-claim: retired ${branch} (was $tip)"
}

# Create a fresh empty claim commit on a caller-selected parent. Ignore both
# inherited Git dates (trap 9) and local replacement refs (trap 13). An optional
# third argument is appended to the subject as the claim's record — the head a
# pull-request takeover re-read (trap 16). Explicitly sign and verify the
# candidate before returning it: commit-tree does not honor commit.gpgsign,
# and no acquisition, renewal or takeover may mutate a remote with an
# unsigned or unverifiable candidate unless the caller chose --unsigned (trap 17).
new_claim_commit() {
  local issue="$1"
  local parent="$2"
  local record="${3-}"
  local nonce claim_time sha sign=-S
  [[ "$UNSIGNED" -eq 0 ]] || sign=--no-gpg-sign
  if ! nonce="$(claim_nonce)"; then
    fail "portable entropy is unavailable; refusing to create a fixed claim commit"
  fi
  claim_time="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  if ! sha="$(GIT_AUTHOR_DATE="$claim_time" GIT_COMMITTER_DATE="$claim_time" \
    git_c_no_replace commit-tree "$sign" "${parent}^{tree}" -p "$parent" \
    -m "chore: agent-claim #${issue} nonce=${nonce}${record:+ ${record}}")"; then
    [[ "$UNSIGNED" -eq 0 ]] || fail "could not create the claim candidate; refusing any remote mutation"
    fail "could not sign the claim candidate; refusing any remote mutation (${UNSIGNED_HINT})"
  fi
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] ||
    fail "claim candidate is not a full commit SHA; refusing any remote mutation"
  if [[ "$UNSIGNED" -eq 0 ]] && ! git_c_no_replace verify-commit "$sha" >/dev/null 2>&1; then
    fail "claim candidate signature could not be verified; refusing any remote mutation (${UNSIGNED_HINT})"
  fi
  printf '%s\n' "$sha"
}

# Atomically refresh the lease at the publication boundary. The acquired SHA
# is both the ownership token and the compare-and-swap expectation; stdout is
# the replacement token that every later verify/renew/retire must use.
cmd_renew() {
  local issue="$1"
  local expected="$2"
  require_issue "$issue"
  [[ "$expected" =~ ^[0-9a-f]{40}$ ]] ||
    fail "acquired-sha must be the full SHA returned by acquire/renew (got '$expected')"

  local branch tip
  branch="$(claim_branch "$issue")"
  if ! tip="$(remote_tip "$issue")"; then
    fail "UNKNOWN — could not query ${branch} before renew; retain $expected and retry"
  fi
  if [[ "$tip" != "$expected" ]]; then
    echo "agent-claim: LOST — cannot renew ${branch}; tip ${tip:-absent} is not the acquired tip $expected" >&2
    exit 1
  fi

  local tmp_ref="refs/agent-claim-renew/${issue}-$$"
  if ! git_c fetch --quiet "$REMOTE" "+refs/heads/${branch}:${tmp_ref}" 2>/dev/null; then
    git_c update-ref -d "$tmp_ref" 2>/dev/null || true
    fail "UNKNOWN — could not fetch ${branch} before renew; retain $expected and retry"
  fi
  local fetched
  fetched="$(git_c_no_replace rev-parse "$tmp_ref" 2>/dev/null || true)"
  git_c update-ref -d "$tmp_ref" 2>/dev/null || true
  if [[ "$fetched" != "$expected" ]]; then
    echo "agent-claim: LOST — ${branch} moved to ${fetched:-unknown} before renew (expected $expected)" >&2
    exit 1
  fi

  local sha push_rc=0
  if ! sha="$(new_claim_commit "$issue" "$expected")"; then
    fail "could not create the renewed claim commit"
  fi
  git_c_no_replace push --quiet --force-with-lease="refs/heads/${branch}:${expected}" \
    "$REMOTE" "${sha}:refs/heads/${branch}" || push_rc=$?

  if ! tip="$(remote_tip "$issue")"; then
    echo "agent-claim: UNKNOWN — renew may have updated ${branch}; candidate-sha=${sha}. Retain this token and retry tip/verify/retire after connectivity recovers" >&2
    printf '%s\n' "$sha"
    exit 2
  fi
  if [[ "$tip" == "$sha" ]]; then
    echo "agent-claim: RENEWED ${branch} tip=${sha}" >&2
    printf '%s\n' "$sha"
    exit 0
  fi
  if [[ "$tip" == "$expected" ]]; then
    fail "renew push did not update ${branch} (push_rc=${push_rc}); retain $expected and retry"
  fi
  echo "agent-claim: LOST — ${branch} moved to ${tip:-absent} during renew (ours=$sha)" >&2
  exit 1
}

cmd_acquire() {
  local issue="$1"
  require_issue "$issue"
  local branch tip existing
  branch="$(claim_branch "$issue")"

  if ! existing="$(remote_tip "$issue")"; then
    fail "UNKNOWN — could not query ${branch} before acquire"
  fi
  # Trap 16: every takeover of a pull-request number names the head it re-read,
  # whether or not a tip is still there to take over. The lease below is checked
  # as well, never instead.
  local record=""
  if [[ "$TAKEOVER" -eq 1 ]]; then
    require_pr_head_for_takeover "$issue" "$existing"
    [[ -z "$PR_HEAD" ]] || record="takeover-pr-head=${PR_HEAD}"
  fi
  if [[ -n "$existing" ]]; then
    if [[ "$TAKEOVER" -eq 1 ]]; then
      # Evidence gate 1 of 2: for an issue, the caller must have confirmed no
      # open PR; for a pull-request number, the head check above. Gate 2: tip
      # past the lease. Refuse takeover of a live claim.
      local stale_rc=0
      claim_is_stale "$issue" || stale_rc=$?
      if ((stale_rc == 2)); then
        fail "UNKNOWN — could not verify the lease for ${branch}; refusing takeover"
      fi
      if ((stale_rc != 0)); then
        echo "agent-claim: REFUSED takeover — claim is still within the ${LEASE_HOURS}h lease (tip $existing)" >&2
        exit 1
      fi
      echo "agent-claim: taking over stale claim ${branch} (tip $existing)${PR_HEAD:+ at pull-request head ${PR_HEAD}}" >&2
    else
      echo "agent-claim: LOST — ${branch} already held at $existing (pass --takeover after confirming no open PR + lease expiry)" >&2
      exit 1
    fi
  fi

  local parent sha
  # Anchor on the remote default branch tip so two acquirers share a parent
  # (the condition that makes trap 3 reproducible). Never fall back to local
  # HEAD: it may carry unrelated committed bytes that a later push uploads.
  #
  # FETCH it rather than reading `ls-remote`: the remote default advances
  # independently of this checkout — routinely so for a pinned submodule — and
  # `commit-tree -p` needs the object locally. Naming a SHA this clone has never
  # seen exits 128 (`not a valid object`), which would make claim acquisition
  # impossible exactly when the remote is busiest. Fetching guarantees the object
  # is present while keeping the shared-parent property.
  if ! git_c fetch --quiet "$REMOTE" HEAD 2>/dev/null; then
    fail "FAILED — could not fetch the remote default parent; refusing to build a claim from unrelated local bytes"
  fi
  parent="$(git_c_no_replace rev-parse FETCH_HEAD 2>/dev/null || true)"
  if [[ -z "$parent" ]] || ! git_c_no_replace cat-file -e "${parent}^{commit}" 2>/dev/null; then
    fail "FAILED — fetched remote default parent is not a commit"
  fi

  # Empty commit with a UNIQUE message (nonce). Identical messages on the same
  # parent in the same second produce byte-identical commits (trap 3) — the
  # nonce is the whole defence.
  # The commit is the lease clock. Ignore inherited Git dates: a scheduled
  # process or test harness can export an old GIT_COMMITTER_DATE, which would
  # make this just-acquired claim immediately stale and stealable.
  if ! sha="$(new_claim_commit "$issue" "$parent" "$record")"; then
    fail "could not create the claim commit"
  fi

  if [[ -n "$existing" ]]; then
    # Only retire the stale tip after the replacement is signed and verified.
    # Pin deletion to the observed tip: a rival renewal or reacquisition must
    # fail closed, while a signing failure must leave the old tip untouched.
    git_c push --quiet --force-with-lease="refs/heads/${branch}:${existing}" \
      "$REMOTE" ":${branch}" ||
      fail "could not delete stale ${branch} before takeover (tip moved since the staleness check — another agent reacquired it; stand down)"
  fi

  # Push WITHOUT force. Capture status ourselves — never through a pipe
  # (trap 2: `push | tail` reports tail's status, so a rejection reads as 0).
  local push_rc=0
  git_c_no_replace push --quiet "$REMOTE" "${sha}:refs/heads/${branch}" || push_rc=$?

  if ! tip="$(remote_tip "$issue")"; then
    echo "agent-claim: UNKNOWN — claim push may have updated ${branch}; candidate-sha=${sha}. Retain this token and retry tip/verify/retire after connectivity recovers" >&2
    printf '%s\n' "$sha"
    exit 2
  fi
  if [[ -z "$tip" ]]; then
    fail "FAILED — claim push produced no competing tip for ${branch} (push_rc=${push_rc}); check credentials, branch policy, and namespace capability"
  fi
  if [[ "$tip" != "$sha" ]]; then
    echo "agent-claim: LOST — tip ${tip} is not ours (ours=${sha}, push_rc=${push_rc})" >&2
    exit 1
  fi
  # Tip matches ours — we won, regardless of push_rc (defensive: a weird
  # transport that exits non-zero after a successful update still counts).
  echo "agent-claim: WON ${branch} tip=${sha}" >&2
  printf '%s\n' "$sha"
}

# ---------------------------------------------------------------------------
# API transport — `--transport api --repo <owner>/<repo>`.
#
# Some agents run in a sandbox that has no signing key and never pushes a commit
# with git, so the git transport refuses there before any remote write.
# This transport claims the same ref with the same compare-and-swap through
# GitHub's API. Measured on 2026-11-29 against a throwaway branch:
#
#   - updateRefs compares the ref with `beforeOid` atomically: forty zeros
#     require it to be absent, and zeros as `afterOid` delete it. Of three
#     simultaneous creates exactly one won, in every round.
#   - A LOST compare-and-swap answers "Something went wrong while executing
#     your query", with no error type: the same answer as a server failure.
#     And `zeros -> zeros` on an absent ref answers success. So neither an
#     error nor a success says that our swap was made. Only the tip read back
#     does (trap 2), and a tip that stays absent or unchanged is UNKNOWN, never
#     a lost race (trap 7).
#   - A read can be late: it shows a value the ref held a moment before, which
#     may be absent, or a claim retired before ours. So no single read that is
#     not the wanted one is believed, and one that contradicts a swap GitHub
#     accepted is never believed. (A takeover is refused on one read: it holds
#     nothing yet, and the refusal sends nothing.)
#   - A swap whose beforeOid and afterOid are the same changes nothing, but is
#     compared all the same: it is refused unless the ref is at that value. That
#     is how another holder's tip is told from a late read of a retired claim.
#   - GitHub signs a commit created through the REST API for an App token when
#     author, committer and signature are all omitted. For a personal token it
#     does not, so an agent with one that selects this transport is refused (trap 17).
#
# Nothing here reads a local repository, so traps 6, 10 and 13 take another
# form: the parent and its tree come from GitHub, the repository is named and
# must answer by exactly that name (a renamed one answers by its new name and is
# refused), and the commit read back must hold the very tree and parent that
# were asked for.
# ---------------------------------------------------------------------------
API_HOST="github.com"
ZERO_SHA="0000000000000000000000000000000000000000"
# How often a tip that is not the wanted one is read before it is believed.
API_SETTLE_READS=5
API_SETTLE_SECONDS=2
# A fresh claim's lease clock may differ from this host's by at most this much.
API_CLOCK_SECONDS=600

# shellcheck disable=SC2016 # GraphQL variables, not shell expansions.
API_STATE_QUERY='query($owner:String!,$name:String!,$ref:String!,$number:Int!,$subject:Boolean!){
  repository(owner:$owner,name:$name){
    id nameWithOwner
    defaultBranchRef{target{__typename oid ... on Commit{tree{oid}}}}
    ref(qualifiedName:$ref){name prefix target{__typename oid ... on Commit{committedDate tree{oid}}}}
    issueOrPullRequest(number:$number)@include(if:$subject){
      __typename ... on Issue{number} ... on PullRequest{number headRefOid}
    }
  }
}'

API_REPO_ID="" API_DEFAULT_OID="" API_DEFAULT_TREE=""
API_TIP="" API_TIP_TREE="" API_TIP_UNIX="" API_SUBJECT="" API_SUBJECT_HEAD=""

# Every request names the host, so an inherited GH_HOST cannot move a claim.
api_gh() {
  gh api --hostname "$API_HOST" "$@"
}

# Read the repository, its default branch and the claim tip in ONE answer, and
# with <subject> `true` also whether the number is an issue or a pull request.
# Returns 1 for anything but a complete, well-formed answer about exactly the
# named repository. An absent claim is believed only when GitHub says
# `ref: null` in the same answer that shows the repository and its default
# branch: a missing field, an error beside the data, or another repository's
# answer is unreadable, and unreadable is never absent.
api_state() {
  local issue="$1" subject="${2:-false}" body answer line
  body="$(jq -cn --arg query "$API_STATE_QUERY" --arg owner "${REPO%%/*}" --arg name "${REPO#*/}" \
    --arg ref "$(claim_ref "$issue")" --argjson number "$issue" --argjson subject "$subject" \
    '{query: $query, variables: {owner: $owner, name: $name, ref: $ref, number: $number, subject: $subject}}')" ||
    return 1
  answer="$(api_gh graphql --input - <<<"$body")" || return 1
  line="$(jq -ers --arg repo "$REPO" --arg ref "$(claim_ref "$issue")" \
    --argjson number "$issue" --argjson subject "$subject" '
    def oid: if type == "string" and test("^[0-9a-f]{40}$") and test("[1-9a-f]") then .
      else error("not a full SHA") end;
    if length == 1 and (.[0] | type) == "object" then .[0] else error("not one answer") end
    | if has("errors") then error("the answer carries errors") else . end
    | .data.repository as $r
    | if ($r | type) == "object" and $r.nameWithOwner == $repo and ($r | has("ref"))
        and ($r.id | type) == "string" and ($r.id | test("^[A-Za-z0-9_=-]+$")) then .
      else error("not the named repository") end
    | [ $r.id,
        ($r.defaultBranchRef.target
          | if .__typename == "Commit" then (.oid | oid), (.tree.oid | oid) else error("no default commit") end),
        ($r.ref
          | if . == null then "-", "-", "-"
            elif (.prefix + .name) == $ref and .target.__typename == "Commit" then
              (.target.oid | oid), (.target.tree.oid | oid), (.target.committedDate | fromdateiso8601 | tostring)
            else error("not the claim ref") end),
        (if $subject then
          ($r.issueOrPullRequest
            | if type != "object" or .number != $number then error("not the claimed number")
              elif .__typename == "Issue" then "issue", "-"
              elif .__typename == "PullRequest" then "pull", (.headRefOid | oid)
              else error("neither an issue nor a pull request") end)
        else "-", "-" end) ]
    | join(" ")' <<<"$answer")" || return 1
  read -r API_REPO_ID API_DEFAULT_OID API_DEFAULT_TREE API_TIP API_TIP_TREE API_TIP_UNIX \
    API_SUBJECT API_SUBJECT_HEAD <<<"$line" || return 1
  if [[ "$API_TIP" == "-" ]]; then
    API_TIP="" API_TIP_TREE="" API_TIP_UNIX=""
    return 0
  fi
  # A clock bash cannot count with would make the lease test below it false,
  # which reads as "expired".
  [[ "$API_TIP_UNIX" =~ ^[0-9]+$ ]]
}

# Trap 16 for this transport. The same answer that shows the claim tip says
# whether the number is an issue or a pull request, so neither is inferred from
# something missing. As above, no refusal prints the current head.
api_require_pr_head_for_takeover() {
  local issue="$1"
  case "$API_SUBJECT" in
  issue)
    [[ -z "$PR_HEAD" ]] ||
      fail "--pr-head was given, but #${issue} is not a pull request in ${REPO}"
    return 0
    ;;
  pull) ;;
  *) fail "UNKNOWN — GitHub did not say whether #${issue} in ${REPO} is an issue or a pull request; refusing takeover" ;;
  esac
  [[ -n "$PR_HEAD" ]] ||
    fail "#${issue} is a pull request: re-read its findings and checks at its current head, then pass --pr-head <full-sha> with --takeover"
  if [[ "$PR_HEAD" != "$API_SUBJECT_HEAD" ]]; then
    echo "agent-claim: REFUSED takeover — pull request #${issue} is not at ${PR_HEAD}, so that is not the head you re-read; read it again at its current head" >&2
    exit 1
  fi
}

# Create the empty claim commit on <parent> with <parent>'s own tree, and read
# it back. Author, committer and signature are omitted: that is what makes
# GitHub sign it for the App, and it leaves GitHub's clock as the only source
# of the lease clock (trap 9). Nothing is published until the commit read back
# is the one asked for and GitHub reports it verified (traps 13 and 17). A
# refused candidate is an unreferenced object: there is nothing to delete.
api_new_claim_commit() {
  local issue="$1" parent="$2" tree="$3" record="${4-}"
  local nonce message body answer sha verdict
  if ! nonce="$(claim_nonce)"; then
    fail "portable entropy is unavailable; refusing to create a fixed claim commit"
  fi
  message="chore: agent-claim #${issue} nonce=${nonce}${record:+ ${record}}"
  body="$(jq -cn --arg message "$message" --arg tree "$tree" --arg parent "$parent" \
    '{message: $message, tree: $tree, parents: [$parent]}')" ||
    fail "could not encode the claim candidate; refusing any remote mutation"
  answer="$(api_gh -X POST "repos/${REPO}/git/commits" --input - <<<"$body")" ||
    fail "UNKNOWN — GitHub did not create the claim candidate; nothing was published"
  sha="$(jq -ers 'if length == 1 then .[0].sha else error("not one answer") end' <<<"$answer" 2>/dev/null)" ||
    fail "UNKNOWN — GitHub's answer names no claim candidate; nothing was published"
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] ||
    fail "claim candidate is not a full commit SHA; nothing was published"
  answer="$(api_gh "repos/${REPO}/git/commits/${sha}")" ||
    fail "UNKNOWN — could not read the claim candidate back; nothing was published"
  verdict="$(jq -ers --arg sha "$sha" --arg message "$message" --arg tree "$tree" --arg parent "$parent" \
    --argjson now "$(date -u +%s)" --argjson limit "$API_CLOCK_SECONDS" '
    if length == 1 and (.[0] | type) == "object" then .[0] else error("not one answer") end
    | if .sha != $sha or .message != $message or .tree.sha != $tree or [.parents[].sha] != [$parent] then "differs"
      elif .verification.verified != true or .verification.reason != "valid" then "unverified"
      else ((.committer.date | fromdateiso8601) - $now)
        | if . <= $limit and . >= -$limit then "ok" else "clock" end
      end' <<<"$answer" 2>/dev/null)" ||
    fail "UNKNOWN — the claim candidate read back is not a commit; nothing was published"
  case "$verdict" in
  ok) printf '%s\n' "$sha" ;;
  differs) fail "the claim candidate read back is not the commit that was asked for; nothing was published" ;;
  unverified) fail "GitHub did not sign and verify the claim candidate (this transport needs a GitHub App token); nothing was published" ;;
  clock) fail "the claim candidate's committer date is more than ${API_CLOCK_SECONDS}s from this host's clock, so its lease could not be judged; nothing was published" ;;
  *) fail "UNKNOWN — the claim candidate could not be judged; nothing was published" ;;
  esac
}

# Ask GitHub to move the claim ref from <before> to <after>, and only if it is
# still at <before>. The status says how the request was ANSWERED. A failure
# says nothing at all, and a success never says by itself that the ref moved.
api_move_ref() {
  local issue="$1" before="$2" after="$3" force="$4" body answer
  # shellcheck disable=SC2016 # A GraphQL variable, not a shell expansion.
  body="$(jq -cn --arg query 'mutation($input:UpdateRefsInput!){updateRefs(input:$input){clientMutationId}}' \
    --arg id "$API_REPO_ID" --arg ref "$(claim_ref "$issue")" \
    --arg before "$before" --arg after "$after" --argjson force "$force" \
    '{query: $query, variables: {input: {repositoryId: $id,
      refUpdates: [{name: $ref, beforeOid: $before, afterOid: $after, force: $force}]}}}')" || return 1
  answer="$(api_gh graphql --input - <<<"$body")" || return 1
  jq -es 'length == 1 and (.[0] | has("errors") | not) and (.[0].data.updateRefs | type == "object" and has("clientMutationId"))' \
    <<<"$answer" >/dev/null 2>&1
}

# Read the tip after a move until it settles, and say how in API_SETTLED:
#   there    the tip is <wanted>. One read is enough, except for an absent tip
#            that no accepted delete accounts for: that takes every read in a
#            row, because a late read can be absent too.
#   taken    the tip is another holder's: neither <wanted> nor <before>, read
#            more than once, and GitHub confirms by a swap from that tip to
#            itself that the ref is there now. A claim that was retired before
#            our swap can still be read for a moment, but fails that swap.
#   unknown  anything else, including a tip that could not be read.
# The move may have been made, so from here only an explicit verdict may end the
# run: with errexit still on, a failing sleep would exit 1, which reads as a lost
# race, and print no token for a claim that may be live.
API_SETTLED=""
api_settle() {
  local issue="$1" wanted="$2" before="$3" moved="$4" attempt last="none" seen=0 needed=1
  set +e
  [[ -n "$wanted" || "$moved" -eq 0 ]] || needed="$API_SETTLE_READS"
  for ((attempt = 1; attempt <= API_SETTLE_READS; attempt++)); do
    [[ "$attempt" -eq 1 ]] || sleep "$API_SETTLE_SECONDS"
    api_state "$issue" || continue
    if [[ "$API_TIP" == "$last" ]]; then
      seen=$((seen + 1))
    else
      last="$API_TIP" seen=1
    fi
    if [[ "$API_TIP" == "$wanted" ]]; then
      if [[ "$seen" -ge "$needed" ]]; then
        API_SETTLED="there"
        return 0
      fi
    elif [[ -n "$API_TIP" && "$API_TIP" != "$before" && "$seen" -ge 2 ]] &&
      api_move_ref "$issue" "$API_TIP" "$API_TIP" false; then
      API_SETTLED="taken"
      return 0
    fi
  done
  API_SETTLED="unknown"
}

# Read the tip until it is <expected> or begins with it, or until it is absent
# when <expected> is empty. Returns 0 when it is, 1 when every read in a row says
# otherwise, and 2 when one could not be read.
api_expect() {
  local issue="$1" expected="$2" attempt
  for ((attempt = 1; attempt <= API_SETTLE_READS; attempt++)); do
    [[ "$attempt" -eq 1 ]] || sleep "$API_SETTLE_SECONDS"
    api_state "$issue" || return 2
    if [[ "$API_TIP" == "$expected" || (-n "$expected" && "$API_TIP" == "$expected"*) ]]; then
      return 0
    fi
  done
  return 1
}

api_cmd_acquire() {
  local issue="$1" branch existing record="" force=false read_rc=0
  require_issue "$issue"
  branch="$(claim_branch "$issue")"
  if [[ "$TAKEOVER" -eq 1 ]]; then
    api_state "$issue" true || read_rc=2
  else
    api_expect "$issue" "" || read_rc=$?
  fi
  [[ "$read_rc" -ne 2 ]] ||
    fail "UNKNOWN — could not read ${branch} in ${REPO} before acquire"
  if [[ "$read_rc" -ne 0 ]]; then
    echo "agent-claim: LOST — ${branch} already held at $API_TIP (pass --takeover after confirming no open PR + lease expiry)" >&2
    exit 1
  fi
  existing="$API_TIP"
  if [[ "$TAKEOVER" -eq 1 ]]; then
    api_require_pr_head_for_takeover "$issue"
    [[ -z "$PR_HEAD" ]] || record="takeover-pr-head=${PR_HEAD}"
  fi
  if [[ -n "$existing" ]]; then
    # The lease clock is the commit the swap below is pinned to, read in the
    # same answer, so no other tip's age can be judged in its place.
    if ((($(date -u +%s) - API_TIP_UNIX) / 3600 < LEASE_HOURS)); then
      echo "agent-claim: REFUSED takeover — claim is still within the ${LEASE_HOURS}h lease (tip $existing)" >&2
      exit 1
    fi
    # The new claim is not a descendant of the expired one.
    force=true
    echo "agent-claim: taking over stale claim ${branch} (tip $existing)${PR_HEAD:+ at pull-request head ${PR_HEAD}}" >&2
  fi

  local sha moved=0
  if ! sha="$(api_new_claim_commit "$issue" "$API_DEFAULT_OID" "$API_DEFAULT_TREE" "$record")"; then
    fail "could not create the claim commit"
  fi
  # One swap, from the tip judged above (or from absent) straight to ours: a
  # takeover never leaves the ref absent in between.
  api_move_ref "$issue" "${existing:-$ZERO_SHA}" "$sha" "$force" || moved=1

  api_settle "$issue" "$sha" "$existing" "$moved"
  if [[ "$API_SETTLED" == "there" ]]; then
    echo "agent-claim: WON ${branch} tip=${sha}" >&2
    printf '%s\n' "$sha"
    return 0
  fi
  # A swap GitHub accepted is never reported lost, whatever was read after it.
  if [[ "$API_SETTLED" == "taken" && "$moved" -ne 0 ]]; then
    echo "agent-claim: LOST — tip ${API_TIP} is not ours (ours=${sha})" >&2
    exit 1
  fi
  echo "agent-claim: UNKNOWN — the claim may have been published to ${branch}: no tip read after it settles that, so this is a late read, or a capability or service failure; candidate-sha=${sha}. Retain this token and retry verify/retire" >&2
  printf '%s\n' "$sha"
  exit 2
}

api_cmd_renew() {
  local issue="$1" expected="$2" branch sha moved=0 expect_rc=0
  require_issue "$issue"
  [[ "$expected" =~ ^[0-9a-f]{40}$ ]] ||
    fail "acquired-sha must be the full SHA returned by acquire/renew (got '$expected')"
  branch="$(claim_branch "$issue")"
  api_expect "$issue" "$expected" || expect_rc=$?
  if [[ "$expect_rc" -eq 2 ]]; then
    fail "UNKNOWN — could not read ${branch} in ${REPO} before renew; retain $expected and retry"
  fi
  if [[ "$expect_rc" -ne 0 ]]; then
    echo "agent-claim: LOST — cannot renew ${branch}; tip ${API_TIP:-absent} is not the acquired tip $expected" >&2
    exit 1
  fi
  if ! sha="$(api_new_claim_commit "$issue" "$expected" "$API_TIP_TREE")"; then
    fail "could not create the renewed claim commit; retain $expected"
  fi
  api_move_ref "$issue" "$expected" "$sha" false || moved=1

  api_settle "$issue" "$sha" "$expected" "$moved"
  if [[ "$API_SETTLED" == "there" ]]; then
    echo "agent-claim: RENEWED ${branch} tip=${sha}" >&2
    printf '%s\n' "$sha"
    return 0
  fi
  if [[ "$API_SETTLED" == "taken" && "$moved" -ne 0 ]]; then
    echo "agent-claim: LOST — ${branch} moved to ${API_TIP} during renew (ours=$sha)" >&2
    exit 1
  fi
  echo "agent-claim: UNKNOWN — renew may have updated ${branch}; candidate-sha=${sha}, previous ${expected}. Either may be the live one: retain both and retry verify/retire with each" >&2
  printf '%s\n' "$sha"
  exit 2
}

api_cmd_verify() {
  local issue="$1" expected="$2" expect_rc=0
  require_issue "$issue"
  [[ "$expected" =~ ^[0-9a-f]{7,40}$ ]] || fail "expected-sha looks invalid: '$expected'"
  api_expect "$issue" "$expected" || expect_rc=$?
  case "$expect_rc" in
  0) printf '%s\n' "$API_TIP" ;;
  1)
    echo "agent-claim: LOST — tip ${API_TIP:-absent} is not yours (expected $expected)" >&2
    exit 1
    ;;
  *) fail "UNKNOWN — could not verify $(claim_branch "$issue") in ${REPO}; retain $expected and retry" ;;
  esac
}

api_cmd_tip() {
  local issue="$1"
  require_issue "$issue"
  api_state "$issue" || fail "UNKNOWN — could not read $(claim_branch "$issue") in ${REPO}"
  if [[ -z "$API_TIP" ]]; then
    echo "agent-claim: no tip for $(claim_branch "$issue")" >&2
    exit 1
  fi
  printf '%s\n' "$API_TIP"
}

api_cmd_is_stale() {
  local issue="$1" age_hours
  require_issue "$issue"
  api_state "$issue" ||
    fail "UNKNOWN — could not read $(claim_branch "$issue") in ${REPO} for staleness"
  if [[ -z "$API_TIP" ]]; then
    echo "agent-claim: no claim tip — nothing to judge stale" >&2
    exit 1
  fi
  age_hours=$((($(date -u +%s) - API_TIP_UNIX) / 3600))
  if ((age_hours >= LEASE_HOURS)); then
    echo "agent-claim: STALE — tip $API_TIP age=${age_hours}h lease=${LEASE_HOURS}h"
    return 0
  fi
  echo "agent-claim: LIVE — tip $API_TIP age=${age_hours}h lease=${LEASE_HOURS}h" >&2
  exit 1
}

api_cmd_retire() {
  local issue="$1" expected="$2" branch moved=0
  require_issue "$issue"
  [[ "$expected" =~ ^[0-9a-f]{40}$ ]] || fail "acquired-sha must be the full SHA returned by acquire/renew (got '$expected')"
  branch="$(claim_branch "$issue")"
  # This read only names the repository for the delete. What it shows may be
  # late, so the compare-and-delete is sent whatever the tip looks like: it can
  # remove nothing but the acquired sha.
  api_state "$issue" ||
    fail "UNKNOWN — could not read ${branch} in ${REPO} before retire; retain $expected and retry"
  api_move_ref "$issue" "$expected" "$ZERO_SHA" false || moved=1
  api_settle "$issue" "" "$expected" "$moved"
  case "$API_SETTLED" in
  there) echo "agent-claim: retired ${branch} ($([[ "$moved" -eq 0 ]] && echo "was $expected" || echo "already absent"))" ;;
  taken)
    if [[ "$moved" -ne 0 ]]; then
      echo "agent-claim: LOST — cannot retire ${branch}; tip $API_TIP is not the acquired tip $expected" >&2
      exit 1
    fi
    # GitHub has just confirmed that the ref is at another tip, so the acquired
    # sha is not on it: better proof that it is gone than an absent read.
    echo "agent-claim: retired ${branch} (was $expected; another holder has claimed it since)"
    ;;
  *) fail "UNKNOWN — retire of ${branch} could not be confirmed; retain $expected and retry" ;;
  esac
}

# ---------------------------------------------------------------------------
# argv
# ---------------------------------------------------------------------------
REMOTE="$DEFAULT_REMOTE"
REMOTE_GIVEN=0
REPO_DIR=""
REPO_DIR_GIVEN=0
TRANSPORT="git"
REPO=""
REPO_GIVEN=0
LEASE_HOURS="$DEFAULT_LEASE_HOURS"
TAKEOVER=0
UNSIGNED=0
PR_HEAD=""
PR_HEAD_GIVEN=0
COMMAND=""
ISSUE=""
EXPECTED_SHA=""

while [[ $# -gt 0 ]]; do
  case "$1" in
  acquire | renew | verify | tip | retire | is-stale)
    [[ -z "$COMMAND" ]] || fail "command already set to '$COMMAND'"
    COMMAND="$1"
    shift
    ;;
  --remote)
    REMOTE="${2-}"
    REMOTE_GIVEN=1
    shift 2 || fail "--remote needs a value"
    ;;
  --repo-dir)
    REPO_DIR="${2-}"
    REPO_DIR_GIVEN=1
    shift 2 || fail "--repo-dir needs a value"
    ;;
  --transport)
    TRANSPORT="${2-}"
    shift 2 || fail "--transport needs a value"
    ;;
  --repo)
    REPO="${2-}"
    REPO_GIVEN=1
    shift 2 || fail "--repo needs a value"
    ;;
  --lease-hours)
    LEASE_HOURS="${2-}"
    shift 2 || fail "--lease-hours needs a value"
    ;;
  --takeover)
    TAKEOVER=1
    shift
    ;;
  --unsigned)
    UNSIGNED=1
    shift
    ;;
  --pr-head)
    PR_HEAD="${2-}"
    PR_HEAD_GIVEN=1
    shift 2 || fail "--pr-head needs a value"
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  -*) fail "unknown flag '$1'" ;;
  *)
    if [[ -z "$ISSUE" ]]; then
      ISSUE="$1"
      shift
    elif [[ ("$COMMAND" == "renew" || "$COMMAND" == "verify" || "$COMMAND" == "retire") && -z "$EXPECTED_SHA" ]]; then
      EXPECTED_SHA="$1"
      shift
    else
      fail "unexpected argument '$1'"
    fi
    ;;
  esac
done

[[ -n "$COMMAND" ]] || {
  usage >&2
  exit 2
}
[[ -n "$ISSUE" ]] || fail "issue number required"
[[ "$LEASE_HOURS" =~ ^[0-9]+$ ]] || fail "--lease-hours must be an integer"
((LEASE_HOURS >= DEFAULT_LEASE_HOURS)) ||
  fail "--lease-hours must be at least ${DEFAULT_LEASE_HOURS}; production takeover cannot shorten the safety lease"
if [[ "$PR_HEAD_GIVEN" -eq 1 ]]; then
  [[ "$COMMAND" == "acquire" && "$TAKEOVER" -eq 1 ]] ||
    fail "--pr-head only applies to acquire --takeover"
  # A full SHA only: an abbreviation can match more than one head.
  [[ "$PR_HEAD" =~ ^[0-9a-f]{40}$ ]] ||
    fail "--pr-head must be the pull request's full head SHA (got '$PR_HEAD')"
fi
if [[ "$UNSIGNED" -eq 1 ]]; then
  [[ "$COMMAND" == "acquire" || "$COMMAND" == "renew" ]] ||
    fail "--unsigned only applies to acquire and renew"
  [[ "$TRANSPORT" == "git" ]] ||
    fail "--unsigned only applies to the git transport; GitHub signs a claim made through its API"
fi
case "$TRANSPORT" in
git)
  [[ "$REPO_GIVEN" -eq 0 ]] ||
    fail "--repo only applies to --transport api; the git transport takes --repo-dir and --remote"
  validate_repo_dir
  ;;
api)
  # Trap 10: the repository is always named. A directory or a remote could
  # resolve to a parent repository, so neither may stand in for the name.
  [[ "$REPO_DIR_GIVEN" -eq 0 && "$REMOTE_GIVEN" -eq 0 ]] ||
    fail "--transport api names its repository with --repo <owner>/<repo>; --repo-dir and --remote do not apply"
  [[ "$REPO" =~ ^[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9._-]+$ && "${REPO#*/}" != "." && "${REPO#*/}" != ".." ]] ||
    fail "--transport api needs --repo <owner>/<repo> (got '$REPO')"
  command -v gh >/dev/null 2>&1 || fail "--transport api needs gh"
  command -v jq >/dev/null 2>&1 || fail "--transport api needs jq"
  ;;
*) fail "--transport must be git or api (got '$TRANSPORT')" ;;
esac

if [[ "$TRANSPORT" == "api" ]]; then
  case "$COMMAND" in
  acquire) api_cmd_acquire "$ISSUE" ;;
  renew)
    [[ -n "$EXPECTED_SHA" ]] || fail "renew requires <acquired-sha>"
    api_cmd_renew "$ISSUE" "$EXPECTED_SHA"
    ;;
  verify)
    [[ -n "$EXPECTED_SHA" ]] || fail "verify requires <expected-sha>"
    api_cmd_verify "$ISSUE" "$EXPECTED_SHA"
    ;;
  tip) api_cmd_tip "$ISSUE" ;;
  retire)
    [[ -n "$EXPECTED_SHA" ]] || fail "retire requires <acquired-sha>"
    api_cmd_retire "$ISSUE" "$EXPECTED_SHA"
    ;;
  is-stale) api_cmd_is_stale "$ISSUE" ;;
  *) fail "unknown command '$COMMAND'" ;;
  esac
  exit 0
fi

case "$COMMAND" in
acquire) cmd_acquire "$ISSUE" ;;
renew)
  [[ -n "$EXPECTED_SHA" ]] || fail "renew requires <acquired-sha>"
  cmd_renew "$ISSUE" "$EXPECTED_SHA"
  ;;
verify)
  [[ -n "$EXPECTED_SHA" ]] || fail "verify requires <expected-sha>"
  cmd_verify "$ISSUE" "$EXPECTED_SHA"
  ;;
tip) cmd_tip "$ISSUE" ;;
retire)
  [[ -n "$EXPECTED_SHA" ]] || fail "retire requires <acquired-sha>"
  cmd_retire "$ISSUE" "$EXPECTED_SHA"
  ;;
is-stale) cmd_is_stale "$ISSUE" ;;
*) fail "unknown command '$COMMAND'" ;;
esac
