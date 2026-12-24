#!/usr/bin/env bash
# Let one agent at a time ask for a review of a pull request's commit.
#
#   review-request-lock.sh acquire --repo OWNER/REPO --pr NUMBER --head SHA --service NAME --owner TOKEN [--lease-minutes N]
#   review-request-lock.sh sweep   --repo OWNER/REPO [--apply]
#
# Several agents can pick the same pull request at the same moment. Each one reads the comments,
# sees no review request and posts one, and every extra request can cost money. Reading alone
# cannot prevent that, because a request that is not posted yet is invisible. This lock can: it is
# a git ref, and GitHub refuses to create a ref that already exists, so only one agent at a time
# gets it.
#
#   acquire  Run it right before you post a review request. When you hold the lock, look for a
#            request for this commit, to any service, that still waits for an answer. Post only
#            when there is none.
#            --service  the review service you will ask; it is only recorded. There is one lock for
#                       a commit, whatever the service, so its owner may go on to the next one.
#            --owner    a token of your own run, the same on every retry: [A-Za-z0-9._-]{1,100}
#            --lease-minutes  after this time another agent may take the lock over (default 30).
#                       Give every agent the same number. The owner renews the lock by running
#                       acquire again, which has an effect from halfway through this time.
#   sweep    List the locks of closed pull requests. With --apply, delete them. The locks of an
#            open pull request stay, because one of them may be in use.
#
# The lock is refs/agent-review-lock/NUMBER/SHA/GENERATION. It lies outside refs/heads and
# refs/tags, so it starts no workflow and is no branch. It points at an annotated tag object that
# records the owner and the time; no commit is made. A lock is never updated, because GitHub has no
# safe way to do that: it is renewed or taken over by creating the next generation. acquire
# deletes nothing, so an agent that is behind cannot remove a newer lock.
#
# Exit status of acquire: 0 you hold the lock (ACQUIRED, or HELD when you already had it), so post
# the request; 1 another agent, or another call of your own, holds it (LOCKED), so do not;
# 2 unknown, so do not.
# Exit status of sweep: 0 done; 2 something could not be read or deleted, or has an unknown name.
# An unknown name under a commit blocks acquire there until somebody deletes that ref. List them with
#   gh api --paginate repos/OWNER/REPO/git/matching-refs/agent-review-lock/ --jq '.[].ref'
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
  local base="$PREFIX/$pr/$head" last=0 ref generation age key object lease=$((lease_minutes * 60))
  api --paginate "repos/$repo/git/matching-refs/$base/" --jq '.[].ref' || die "cannot list the locks: $reply"
  while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    generation=${ref#refs/"$base"/}
    [[ "$generation" =~ ^[1-9][0-9]{0,8}$ ]] || die "a lock under $base has an unknown name"
    if [ "$generation" -gt "$last" ]; then last=$generation; fi
  done <<<"$reply"

  if [ "$last" -gt 0 ]; then
    read_lock "$base/$last"
    age=$(($(now) - lock_created))
    # The clocks of two agents may differ a little, but not by minutes.
    [ "$age" -gt -300 ] || die "$base/$last was made in the future"
    if [ "$lock_owner" = "$owner" ]; then
      if [ $((age * 2)) -lt "$lease" ]; then
        printf 'HELD %s owner=%s\n' "$base/$last" "$owner"
        return 0
      fi
    elif [ "$age" -lt "$lease" ]; then
      printf 'LOCKED %s owner=%s service=%s age=%ss lease=%ss\n' \
        "$base/$last" "$lock_owner" "$lock_service" "$age" "$lease"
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
  local refs ref number last="" state="" kept=0 old=0 unknown=0 unread=0
  api --paginate "repos/$repo/git/matching-refs/$PREFIX/" --jq '.[].ref' || die "cannot list the locks: $reply"
  refs=$(LC_ALL=C sort <<<"$reply")
  while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    if ! [[ "$ref" =~ ^refs/$PREFIX/([1-9][0-9]*)/[0-9a-f]{40}/[1-9][0-9]*$ ]]; then
      unknown=$((unknown + 1))
      continue
    fi
    number=${BASH_REMATCH[1]}
    if [ "$number" != "$last" ]; then
      # Anybody who can push can make up a number, so one that cannot be read does not stop the rest.
      state=unread
      if api "repos/$repo/pulls/$number" --jq .state && [[ "$reply" =~ ^(open|closed)$ ]]; then state=$reply; fi
      last=$number
    fi
    if [ "$state" = unread ]; then
      unread=$((unread + 1))
      continue
    fi
    if [ "$state" = open ]; then
      kept=$((kept + 1))
      continue
    fi
    old=$((old + 1))
    if [ "$apply" = true ]; then
      api -X DELETE "repos/$repo/git/$ref" || die "cannot delete $ref: $reply"
      printf 'deleted %s\n' "$ref"
    else
      printf 'would delete %s\n' "$ref"
    fi
  done <<<"$refs"
  printf 'kept %s, %s %s\n' "$kept" "$([ "$apply" = true ] && echo deleted || echo 'would delete')" "$old"
  [ "$unknown$unread" = 00 ] ||
    die "left $unknown refs with an unknown name and $unread whose pull request cannot be read"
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
