#!/usr/bin/env bash
set -euo pipefail

# The shared workflow puts its link checker here. It fails only for links that are wrong, not for
# a site that is briefly down. Elsewhere the folder does not exist and the normal lychee runs.
export PATH="/github/runner_temp/tolerate-unavailable-sites:$PATH"

for argument in "$@"; do
  case "$argument" in
  -h | --help | -V | --version | --dump | --dump-inputs) exec lychee "$@" ;;
  esac
done

# Without this, a missing tool reads as a broken link.
for tool in lychee curl jq; do
  command -v "$tool" >/dev/null || {
    printf 'MCP link check needs %s, which is not installed\n' "$tool" >&2
    exit 2
  }
done

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Use the link checker's own discovery so the transport probes cover the same inputs.
if ! lychee "$@" --dump >"$work/links" 2>"$work/discovery" ||
  grep -Eiq '(^|[^[:alpha:]])(warn|error)([^[:alpha:]]|$)' "$work/discovery"; then
  cat "$work/discovery" >&2
  printf '%s\n' 'MCP link discovery failed' >&2
  exit 1
fi
LC_ALL=C sort -u "$work/links" >"$work/unique-links"

cat >"$work/initialize" <<'JSON'
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"portfolio-link-check","version":"1.0"}}}
JSON

valid_initialization='.jsonrpc == "2.0" and .id == 1 and
  (.result.protocolVersion | type == "string" and length > 0) and
  (.result.serverInfo.name | type == "string" and length > 0)'

check_transport() {
  local endpoint="$1" expected="$2" response
  local options=(
    -q --silent --show-error --proto '=https' --connect-timeout 5 --max-time 10
    --max-filesize 1048576 --dump-header "$work/headers" --output "$work/body"
    --header 'Content-Type: application/json' --header 'Accept: application/json, text/event-stream'
    --data-binary "@$work/initialize" --write-out '%{http_code} %{content_type}' --url "$endpoint"
  )
  response=$(curl "${options[@]}") || return 1
  response="${response%%;*}"

  case "$expected $response" in
  'challenge 401 '*) grep -Eiq '^www-authenticate:[[:space:]]*bearer([[:space:],]|$)' "$work/headers" ;;
  'initialize 200 application/json') jq -se "length == 1 and (.[0] | $valid_initialization)" "$work/body" >/dev/null ;;
  'initialize 200 text/event-stream')
    sed -n 's/^data:[[:space:]]*//p' "$work/body" | jq -se "any(.[]; $valid_initialization)" >/dev/null
    ;;
  *) return 1 ;;
  esac
}

exclusions=()
checked=0
while IFS= read -r endpoint; do
  case "$endpoint" in
  https://docs.mcp.cloudflare.com/mcp | https://docs.siderolabs.com/mcp | https://mcp.context7.com/mcp)
    expected=initialize
    ;;
  https://api.githubcopilot.com/mcp/ | https://api.githubcopilot.com/mcp/readonly | https://api.numina.app/mcp | https://mcp.stripe.com/)
    expected=challenge
    ;;
  *) continue ;;
  esac

  if ! check_transport "$endpoint" "$expected"; then
    printf 'MCP link failed its %s check at %s\n' "$expected" "$endpoint" >&2
    exit 1
  fi
  # Lychee handles the remaining URLs. Every URL passed here has its own live transport result.
  exclusions+=(--exclude "^${endpoint//./\\.}$")
  checked=$((checked + 1))
done <"$work/unique-links"

if ((checked == 0)); then
  lychee "$@"
else
  printf 'Verified %d MCP transports.\n' "$checked"
  lychee "$@" "${exclusions[@]}"
fi
