#!/usr/bin/env bash
# Let one agent at a time ask for a review of a pull request's commit.
#
#   review-request-lock.sh acquire --repo OWNER/REPO --pr NUMBER --head SHA --service NAME --owner TOKEN [--lease-minutes N]
#   review-request-lock.sh sweep   --repo OWNER/REPO [--apply]
#
# Several agents can pick the same pull request at the same moment. Each one reads the comments,
# sees no review request and posts one, and every extra request can cost money. Reading first
# cannot prevent that, because a request that is not posted yet is invisible. This lock can: it is
# a git ref, and GitHub refuses to create a ref that already exists, so exactly one agent gets it.
#
#   acquire  Run it right before you post a review request.
#            --service  the review service you will ask; it is only recorded. There is one lock for
#                       a commit, whatever the service, so its owner may go on to the next one.
#            --owner    a token of your own run, the same on every retry: [A-Za-z0-9._-]{1,100}
#            --lease-minutes  after this time another agent may take the lock over (default 30)
#   sweep    List the locks of closed pull requests and of commits that are no longer the newest.
#            With --apply, delete them.
#
# The lock is refs/agent-review-lock/NUMBER/SHA/GENERATION. It lies outside refs/heads and
# refs/tags, so it starts no workflow and is no branch. It points at an annotated tag object that
# records the owner and the time; no commit is made. A lock is never updated, because GitHub has no
# safe way to do that: an expired one is taken over by creating the next generation. acquire
# deletes nothing, so an agent that is behind cannot remove a newer lock.
#
# Exit status of acquire: 0 you hold the lock (ACQUIRED, or HELD when you already had it), so post
# the request; 1 another agent holds it (LOCKED), so do not; 2 unknown, so do not.
# Exit status of sweep: 0 done; 2 a read failed, and the list may be incomplete.
set -euo pipefail

PREFIX=agent-review-lock

die() {
  printf 'review-request-lock: %s\n' "$1" >&2
  exit 2
}

usage() {
  sed -n '4,5p' "${BASH_SOURCE[0]}" >&2
  exit 2
}

# Puts the response in $reply and returns the status of gh. gh can print hints to stderr when it
# succeeds, so stderr becomes part of the reply only on failure.
reply=""
api() {
  local errors status=0
  errors=$(mktemp) || die 'cannot create a temporary file'
  reply=$(gh api "$@" 2>"$errors") || status=$?
  if [ "$status" != 0 ]; then reply="${reply:+$reply }$(<"$errors")"; fi
  rm -f -- "$errors"
  return "$status"
}

now() { date -u +%s; }

field() { sed -n "s/^$1=//p" <<<"$reply" | head -n 1; }

# read_lock KEY sets lock_owner, lock_service and lock_created.
read_lock() {
  api "repos/$repo/git/ref/$1" --jq .object.sha || die "cannot read $1: $reply"
  [[ "$reply" =~ ^[0-9a-f]{40}$ ]] || die "$1 points at no object"
  api "repos/$repo/git/tags/$reply" --jq .message || die "cannot read the record of $1: $reply"
  lock_owner=$(field owner)
  lock_service=$(field service)
  lock_created=$(field created_epoch)
  # Anybody who can push may write a ref, so only plain values are printed or used.
  if ! [[ "$lock_owner" =~ $TOKEN && "$lock_created" =~ ^[1-9][0-9]{0,11}$ ]]; then
    die "$1 has no valid owner and time"
  fi
  [[ "$lock_service" =~ $NAME ]] || lock_service=unknown
}

acquire() {
  local base="$PREFIX/$pr/$head" last=0 ref generation age=0 key object
  api --paginate "repos/$repo/git/matching-refs/$base/" --jq '.[].ref' || die "cannot list the locks: $reply"
  while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    generation=${ref#refs/"$base"/}
    [[ "$generation" =~ ^[1-9][0-9]{0,8}$ ]] || die "unknown lock $ref"
    if [ "$generation" -gt "$last" ]; then last=$generation; fi
  done <<<"$reply"

  if [ "$last" -gt 0 ]; then
    read_lock "$base/$last"
    if [ "$lock_owner" = "$owner" ]; then
      printf 'HELD %s owner=%s\n' "$base/$last" "$owner"
      return 0
    fi
    age=$(($(now) - lock_created))
    if [ "$age" -lt $((lease_minutes * 60)) ]; then
      printf 'LOCKED %s owner=%s service=%s age=%ss lease=%ss\n' \
        "$base/$last" "$lock_owner" "$lock_service" "$age" $((lease_minutes * 60))
      return 1
    fi
  fi

  key="$base/$((last + 1))"
  api -X POST "repos/$repo/git/tags" -f tag="$PREFIX" -f object="$head" -f type=commit --jq .sha \
    -f message="$(printf '%s\nowner=%s\nservice=%s\ncreated_epoch=%s\n' "$PREFIX" "$owner" "$service" "$(now)")" ||
    die "cannot create the record of the lock: $reply"
  object=$reply
  [[ "$object" =~ ^[0-9a-f]{40}$ ]] || die 'the record of the lock has no valid id'
  if api -X POST "repos/$repo/git/refs" -f ref="refs/$key" -f sha="$object" --jq .ref; then
    printf 'ACQUIRED %s owner=%s\n' "$key" "$owner"
    return 0
  fi
  case "$reply" in *'Reference already exists'*) ;; *) die "cannot create $key: $reply" ;; esac
  read_lock "$key"
  printf 'LOCKED %s owner=%s service=%s\n' "$key" "$lock_owner" "$lock_service"
  return 1
}

sweep() {
  local refs ref number commit last="" state="" newest="" reason kept=0 old=0
  api --paginate "repos/$repo/git/matching-refs/$PREFIX/" --jq '.[].ref' || die "cannot list the locks: $reply"
  refs=$(LC_ALL=C sort <<<"$reply")
  while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    [[ "$ref" =~ ^refs/$PREFIX/([1-9][0-9]*)/([0-9a-f]{40})/[1-9][0-9]*$ ]] || die "unknown lock $ref"
    number=${BASH_REMATCH[1]}
    commit=${BASH_REMATCH[2]}
    if [ "$number" != "$last" ]; then
      api "repos/$repo/pulls/$number" --jq '.state + " " + .head.sha' || die "cannot read pull request $number: $reply"
      [[ "$reply" =~ ^(open|closed)\ [0-9a-f]{40}$ ]] || die "pull request $number has no valid state"
      state=${reply% *}
      newest=${reply#* }
      last=$number
    fi
    reason=closed
    if [ "$state" = open ]; then
      if [ "$commit" = "$newest" ]; then
        kept=$((kept + 1))
        continue
      fi
      reason=superseded
    fi
    old=$((old + 1))
    if [ "$apply" = true ]; then
      api -X DELETE "repos/$repo/git/$ref" || die "cannot delete $ref: $reply"
      printf 'deleted (%s) %s\n' "$reason" "$ref"
    else
      printf 'would delete (%s) %s\n' "$reason" "$ref"
    fi
  done <<<"$refs"
  printf 'kept %s, %s %s\n' "$kept" "$([ "$apply" = true ] && echo deleted || echo 'would delete')" "$old"
}

TOKEN='^[A-Za-z0-9._-]{1,100}$'
NAME='^[A-Za-z0-9]([A-Za-z0-9 ._-]{0,98}[A-Za-z0-9])?$'

command=${1:-}
case "$command" in acquire | sweep) shift ;; *) usage ;; esac
repo="" pr="" head="" service="" owner="" lease_minutes=30 apply=false
while [ $# -gt 0 ]; do
  case "$command $1" in
    'sweep --apply')
      apply=true
      shift
      continue
      ;;
  esac
  [ $# -ge 2 ] || usage
  case "$command $1" in
    *' --repo') repo=$2 ;;
    'acquire --pr') pr=$2 ;;
    'acquire --head') head=$2 ;;
    'acquire --service') service=$2 ;;
    'acquire --owner') owner=$2 ;;
    'acquire --lease-minutes') lease_minutes=$2 ;;
    *) usage ;;
  esac
  shift 2
done

[[ "$repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die '--repo must be OWNER/REPO'
if [ "$command" = acquire ]; then
  [[ "$pr" =~ ^[1-9][0-9]{0,9}$ ]] || die '--pr must be the number of a pull request'
  [[ "$head" =~ ^[0-9a-f]{40}$ ]] || die '--head must be a full 40-character lowercase commit'
  [[ "$service" =~ $NAME ]] || die '--service must name the review service'
  [[ "$owner" =~ $TOKEN ]] || die '--owner must be a token of your own run: letters, digits, dots, dashes and underscores'
  [[ "$lease_minutes" =~ ^[1-9][0-9]{0,4}$ ]] || die '--lease-minutes must be a whole number above zero'
fi
"$command"
