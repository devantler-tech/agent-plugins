#!/usr/bin/env bash
set -euo pipefail

check="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/check-mcp-links.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export FIXTURE="$work"
export TRACE="$work/calls"
export PATH="$work:$PATH"

cat >"$work/lychee" <<'BASH'
#!/usr/bin/env bash
set -euo pipefail
for argument in "$@"; do
  if [[ "$argument" == --dump ]]; then
    printf '%s\n' "${PATH%%:*}" >"$FIXTURE/first-on-path"
    printf '%s\n' "$@" >"$FIXTURE/discovery-arguments"
    cat "$FIXTURE/links"
    if [[ -f "$FIXTURE/discovery-warning" ]]; then printf '%s\n' '[WARN] missing input' >&2; fi
    exit 0
  fi
done
printf '%s\n' "$@" >"$FIXTURE/final-arguments"
exit "${LYCHEE_STATUS:-0}"
BASH

cat >"$work/curl" <<'BASH'
#!/usr/bin/env bash
set -euo pipefail
test "$1" = -q
while (($#)); do
  case "$1" in
    --dump-header) headers="$2"; shift ;;
    --output) body="$2"; shift ;;
    --url) url="$2"; shift ;;
    --data-binary) request="${2#@}"; shift ;;
    --header)
      case "$2" in
        Authorization:*) exit 7 ;;
      esac
      shift ;;
  esac
  shift
done
jq -e '.method == "initialize" and .id == 1' "$request" >/dev/null
printf '%s\n' "$url" >>"$TRACE"
: >"$headers"
: >"$body"
case "${RESPONSE:-$url}" in
  https://api.githubcopilot.com/mcp/ | https://api.numina.app/mcp)
    printf 'WWW-Authenticate: Bearer\r\n' >"$headers"
    printf '%s' '401 application/json'
    ;;
  https://docs.mcp.cloudflare.com/mcp)
    printf '%s' '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2025-11-25","serverInfo":{"name":"fixture"}}}' >"$body"
    printf '%s' '200 application/json'
    ;;
  https://mcp.context7.com/mcp)
    printf '%s\n' 'data: {"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2025-11-25","serverInfo":{"name":"fixture"}}}' >"$body"
    printf '%s' '200 text/event-stream'
    ;;
  missing)
    printf '%s' '404 application/json'
    ;;
  login)
    printf '%s' '401 application/json'
    ;;
  invalid)
    printf '%s' '{"jsonrpc":"2.0","id":1,"error":{"code":-32601}}' >"$body"
    printf '%s' '200 application/json'
    ;;
  *)
    exit 7
    ;;
esac
BASH
chmod +x "$work/lychee" "$work/curl"

links=(
  https://example.com/
  https://api.numina.app/mcp
  https://docs.mcp.cloudflare.com/mcp
  https://api.githubcopilot.com/mcp/
  https://mcp.context7.com/mcp
  https://mcp.context7.com/mcp
  https://mcp.context7.com/missing
)
printf '%s\n' "${links[@]}" >"$work/links"
remap='^https://example\.com/$ https://example.net/'
bash "$check" --format detailed --remap "$remap" example.md >"$work/output"
grep -qx 'Verified 4 MCP transports.' "$work/output"
grep -qx '/github/runner_temp/tolerate-unavailable-sites' "$work/first-on-path"
test "$(wc -l <"$TRACE" | tr -d '[:space:]')" = 4
grep -qxF 'example.md' "$work/final-arguments"
for arguments in "$work/discovery-arguments" "$work/final-arguments"; do
  grep -qxF -- --remap "$arguments"
  grep -qxF "$remap" "$arguments"
done
grep -qxF '^https://mcp\.context7\.com/mcp$' "$work/final-arguments"
if grep -qF '/missing' "$work/final-arguments"; then exit 1; fi

for response in missing login invalid; do
  endpoint=https://docs.mcp.cloudflare.com/mcp
  if [[ "$response" == login ]]; then endpoint=https://api.githubcopilot.com/mcp/; fi
  printf '%s\n' "$endpoint" >"$work/links"
  rm -f "$work/final-arguments"
  if RESPONSE="$response" bash "$check" example.md >"$work/output" 2>&1; then
    printf 'Expected the %s response to fail\n' "$response" >&2
    exit 1
  fi
  grep -q 'MCP link failed' "$work/output"
  test ! -e "$work/final-arguments"
done

: >"$TRACE"
touch "$work/discovery-warning"
if bash "$check" example.md >"$work/output" 2>&1; then exit 1; fi
grep -q 'MCP link discovery failed' "$work/output"
test ! -s "$TRACE"
rm "$work/discovery-warning"

printf '%s\n' https://example.com/ https://mcp.context7.com/missing >"$work/links"
if LYCHEE_STATUS=2 bash "$check" example.md >"$work/output" 2>&1; then
  exit 1
else
  test "$?" = 2
fi
test ! -s "$TRACE"
grep -qxF example.md "$work/final-arguments"
test "$(wc -l <"$work/final-arguments" | tr -d '[:space:]')" = 1

# The scan container once lacked jq, and the check blamed a working link (#791).
mkdir "$work/without-jq"
cp "$work/lychee" "$work/curl" "$work/without-jq/"
printf '%s\n' https://docs.mcp.cloudflare.com/mcp >"$work/links"
: >"$TRACE"
if PATH="$work/without-jq" "$BASH" "$check" example.md >"$work/output" 2>&1; then
  exit 1
else
  test "$?" = 2
fi
grep -qx 'MCP link check needs jq, which is not installed' "$work/output"
test ! -s "$TRACE"
printf '%s\n' 'PASS: MCP transport checks preserve ordinary links and fail closed'
