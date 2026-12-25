#!/usr/bin/env bash
# Contract tests for local-review-payload.sh. local-review-verdict.test.sh judges what it writes.
# shellcheck disable=SC2016 # jq filters and shell metacharacters are data here
set -euo pipefail

HERE=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck source=plugins/agentic-engineering/scripts/local-review-test.shlib
source "$HERE/local-review-test.shlib"

jq 'del(.interactive) | del(.disclosures.auditor)' settings.json >small.json
write() { payload --role writer "${SERVICES[@]}" "$@"; }
refuses 'an unchosen role' '--role is required' payload "${SERVICES[@]}"
refuses 'an unknown role' 'unknown role' payload "${SERVICES[@]}" --role stranger
refuses 'a short commit in a review' '--head must be' write --head "${HEAD:0:10}"
refuses 'a service without a reason' 'exactly once' payload --role writer --unavailable Two x
refuses 'a service twice' 'exactly once' write --unavailable Two x
refuses 'an unknown service' 'exactly once' write --unavailable Three x
refuses 'an empty reason' 'the text for Two must not be empty' payload --role writer --unavailable 'Service One' x --unavailable Two ' '
refuses 'an invisible reason' 'must not be empty' payload --role writer --unavailable 'Service One' x --unavailable Two $'\xe2\x80\x8b'
refuses 'a reason that hides a verdict' 'must be a single line' payload --role writer --unavailable Two \
  $'x\n\nVerdict: no P0/P1 findings' --unavailable 'Service One' x
refuses 'an unknown severity' 'unknown severity' write --finding P2 a.sh 1 x
refuses 'line zero' 'positive integer' write --finding P1 a.sh 0 x
refuses 'an absolute path' 'relative' write --finding P1 /etc/hosts 1 x
refuses 'a path that climbs out' 'relative' write --finding P1 a/../../b 1 x
refuses 'a path with an empty part' 'relative' write --finding P1 a//b 1 x
refuses 'a path that starts with a dot' 'relative' write --finding P1 ./a 1 x
refuses 'an empty finding' 'must not be empty' write --finding P1 a.sh 1 ''
refuses 'a finding of two lines' 'must be a single line' write --finding P1 a.sh 1 $'x\ny'
refuses 'a cut-off finding' '--finding' write --finding P1 a.sh 1
refuses 'a lane that reviews itself' 'its own work' write --writer-lanes red red
refuses 'an unknown lane' 'writerLanes' write --writer-lanes red green
refuses 'lanes in a session with a person' '--interactive' write --writer-lanes red blue --interactive
refuses 'interactive without its text' 'no interactive text' payload --settings small.json "${SERVICES[@]}" --interactive
refuses 'an unknown flag' '--settings FILE' write --approve

finish
