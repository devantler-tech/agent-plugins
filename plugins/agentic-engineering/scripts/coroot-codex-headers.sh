#!/usr/bin/env bash
# Codex grants the Viewer key to this executable only for the configured server.
set +x
set -euo pipefail
export LC_ALL=C

key=${COROOT_CODEX_VIEWER_KEY:-}
if ! [[ $key =~ ^[A-Za-z0-9._~+/-]+=*$ ]]; then
  printf 'coroot-codex-headers: missing or invalid Viewer key\n' >&2
  exit 1
fi

printf '{"Authorization":"Bearer %s"}\n' "$key"
