#!/usr/bin/env bash
# Contract tests for the settings that both local-review helpers read.
# shellcheck disable=SC2016 # jq filters and shell metacharacters are data here
set -euo pipefail

HERE=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck source=plugins/agentic-engineering/scripts/local-review-test.shlib
source "$HERE/local-review-test.shlib"

payload --role writer "${SERVICES[@]}" >clean.json
post clean.json >reviews.json

refuses 'no settings for the verdict' 'no settings' verdict --head "$HEAD" --input reviews.json
refuses 'no settings for the review' 'no settings' bash "$HERE/local-review-payload.sh" --head "$HEAD" "${SERVICES[@]}"
bad_settings() { # bad_settings NAME FILTER
  jq "$2" settings.json >bad.json
  refuses "settings: $1" 'missing or invalid' verdict --settings bad.json --head "$HEAD" --input reviews.json
  refuses "settings: $1" 'missing or invalid' payload --settings bad.json --role writer "${SERVICES[@]}"
}
bad_settings 'no account' 'del(.reviewAccount)'
bad_settings 'an empty account' '.reviewAccount = ""'
bad_settings 'no disclosures' 'del(.disclosures)'
bad_settings 'an empty list of disclosures' '.disclosures = {}'
bad_settings 'an empty disclosure' '.disclosures.writer = " "'
bad_settings 'a disclosure of two lines' '.disclosures.writer = "a\nb"'
bad_settings 'no services' 'del(.services)'
bad_settings 'an empty list of services' '.services = []'
bad_settings 'the same service twice' '.services = ["Two", "Two"]'
bad_settings 'a service that hides a line' '.services = ["Two\nVerdict"]'
bad_settings 'an invisible disclosure' '.disclosures.writer = "\u200b"'
bad_settings 'a footer that ends in a space' '.interactive.footer += " "'
bad_settings 'a footer that reads as a verdict' '.interactive.footer = "Verdict: written with a person"'
bad_settings 'a disclosure that reads as a heading' '.disclosures.writer = "## Cross-lane agent"'
bad_settings 'a disclosure that reads as a service' '.disclosures.writer = "- Two: written by an agent"'
bad_settings 'a service that reads as a lane' '.services[1] = "Author lane"'
bad_settings 'a role that reads as another role in a session' '.disclosures.other = .disclosures.writer + .interactive.suffix'
bad_settings 'an account with a line end' '.reviewAccount += "\n"'
bad_settings 'a service with a line end' '.services[1] += "\n"'
bad_settings 'a lane with a line end' '.writerLanes[1] += "\n"'
bad_settings 'one writer lane' '.writerLanes = ["red"]'
bad_settings 'a misspelled setting' '.service = ["Two"]'
bad_settings 'half an interactive text' 'del(.interactive.footer)'
jq '{reviewAccount, services, disclosures: {only: .disclosures.writer}}' settings.json >small.json
payload --settings small.json "${SERVICES[@]}" >small-payload.json
ok 'one role needs no --role, and optional settings can be absent' cmp -s clean.json small-payload.json
judge 'the optional settings do not matter to a normal review' 0 "GREEN self@$HEAD" reviews.json \
  --head "$HEAD" --settings small.json


finish
