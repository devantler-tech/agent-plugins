#!/usr/bin/env bash
set -euo pipefail

helper=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/coroot-codex-headers.sh
key='fictional.Viewer_~+/key=='
actual=$(COROOT_CODEX_VIEWER_KEY=$key "$helper")
expected='{"Authorization":"Bearer fictional.Viewer_~+/key=="}'
if [[ $actual != "$expected" ]]; then
  printf 'coroot-codex-headers: did not return the expected header\n' >&2
  exit 1
fi

for invalid in '' 'fictional key' 'fictional"key' $'fictional\nkey' $'fictional\rkey' 'fictional=key'; do
  if output=$(COROOT_CODEX_VIEWER_KEY=$invalid "$helper" 2>&1); then
    printf 'coroot-codex-headers: accepted an invalid key\n' >&2
    exit 1
  fi
  if [[ $output != 'coroot-codex-headers: missing or invalid Viewer key' ]]; then
    printf 'coroot-codex-headers: refusal emitted unexpected output\n' >&2
    exit 1
  fi
done

if output=$(unset COROOT_CODEX_VIEWER_KEY; "$helper" 2>&1); then
  printf 'coroot-codex-headers: accepted an absent key\n' >&2
  exit 1
fi
if [[ $output != 'coroot-codex-headers: missing or invalid Viewer key' ]]; then
  printf 'coroot-codex-headers: absent key emitted unexpected output\n' >&2
  exit 1
fi

printf 'coroot-codex-headers: PASS\n'
