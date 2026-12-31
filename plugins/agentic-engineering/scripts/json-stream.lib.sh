#!/usr/bin/env bash
# Retain producer bytes before Bash command substitution can erase literal NULs
# or jq can repair invalid UTF-8. No temporary response files or compiler.
json_stream_retain_raw() {
  local raw converted
  local LC_ALL=C
  # Map forbidden NULs to an invalid UTF-8 byte before Bash can discard them.
  # The final dot preserves trailing newlines through command substitution.
  raw=$(LC_ALL=C tr '\000' '\377' && printf '.') || return 2
  raw=${raw%.}
  [[ -n "$raw" && "$raw" != *$'\377'* ]] || return 2
  command -v iconv >/dev/null 2>&1 || return 2
  # Some iconv versions repair malformed characters yet return success. A bounded
  # UTF-16 round trip must preserve every original byte, including trailing LFs.
  converted=$(
    set -o pipefail
    printf '%s' "$raw" |
      iconv -f UTF-8 -t UTF-16BE | iconv -f UTF-16BE -t UTF-8 &&
      printf '.'
  ) 2>/dev/null || return 2
  converted=${converted%.}
  [ "$converted" = "$raw" ] || return 2
  # jq repairs lone surrogate escapes. Refuse those original bytes before an
  # identity can collapse onto a distinct literal replacement character.
  # With no possible surrogate escape, no quote-aware scan is necessary.
  case "$raw" in
    *'\u'[dD][89a-fA-F][[:xdigit:]][[:xdigit:]]*) ;;
    *) printf '%s' "$raw"; return ;;
  esac
  # Byte-by-byte Bash substring expansion stalls on large retained responses. Scan
  # in bounded awk byte arrays instead, retaining quote/escape state across lines.
  # macOS awk substr also walks from the start of its string for each offset;
  # splitting small windows avoids that repeated traversal and bounds array memory.
  # The scan only checks surrogate escapes; jq still owns JSON syntax/uniqueness.
  command -v awk >/dev/null 2>&1 || return 2
  printf '%s' "$raw" | LC_ALL=C awk '
  {
   n=length($0)
   for (start=1; start<=n;) {
    # Eleven lookahead bytes keep a surrogate pair atomic at a window edge.
    split(substr($0,start,32779),bytes,"")
    limit=n-start+1; if (limit>32768) limit=32768
    for (i=1; i<=limit;) {
     char=bytes[i]
     if (!in_string) { if (char=="\"") in_string=1; i++; continue }
     if (char=="\"") { in_string=0; i++; continue }
     if (char!="\\") { i++; continue }
     if (bytes[i+1]!="u") { i+=2; continue }
     hex=bytes[i+2] bytes[i+3] bytes[i+4] bytes[i+5]
     if (hex !~ /^[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]$/) { i+=2; continue }
     if (hex ~ /^[dD][89AaBb][0-9A-Fa-f][0-9A-Fa-f]$/) {
      low=bytes[i+8] bytes[i+9] bytes[i+10] bytes[i+11]
      if ((bytes[i+6] bytes[i+7])!="\\u" ||
          low !~ /^[dD][cCdDeEfF][0-9A-Fa-f][0-9A-Fa-f]$/) exit 2
      i+=12; continue
     }
     if (hex ~ /^[dD][cCdDeEfF][0-9A-Fa-f][0-9A-Fa-f]$/) exit 2
     i+=6
    }
    start+=i-1
   }
  }
 ' || return 2
  printf '%s' "$raw"
}

# Retain original bytes only after checking for repeated decoded keys.
json_stream_retain_unique() {
  local raw
  raw=$(json_stream_retain_raw && printf '.') || return 2
  raw=${raw%.}
  # Add a final separator so jq emits a scalar that ends at EOF.
  printf '%s\n' "$raw" | jq --stream -en '
    reduce inputs as $event ({containers: [{}], seen: false, valid: true};
      $event[0] as $path
      | .seen = true
      | if ($event | length) == 1 then
          # A close event names the last child of the closing container.
          .containers = if ($path | length) == 1 then [{}]
                        else .containers[:($path | length) - 1] end
        else
          # The stack already contains the still-open ancestors. Visit each
          # new child once. Array indices are unique by construction.
          reduce range((.containers | length) - 1; $path | length) as $depth (.;
            .containers[$depth] //= {}
            | $path[$depth] as $key
            | if ($key | type) == "string" then
                if .containers[$depth][$key] then .valid = false
                else .containers[$depth][$key] = true end
              else . end)
        end)
    | .seen and .valid
  ' >/dev/null 2>&1 || return
  printf '%s' "$raw"
}

json_stream_unique() {
  json_stream_retain_unique >/dev/null
}
