#!/usr/bin/env bash
# Check a hosted MCP endpoint with https://contextdog.com/check and report the findings.
# Inputs (environment): CHECK_URL (required), CHECK_SSE (true|false), CHECK_FAIL_ON (fail|warn).
# Needs curl and jq. Exit 0 when the verdict is below the fail-on level, 1 otherwise.
set -euo pipefail

url="${CHECK_URL:-}"
sse="${CHECK_SSE:-false}"
fail_on="${CHECK_FAIL_ON:-fail}"
api="${CONTEXTDOG_API:-https://contextdog.com}"
in_actions="${GITHUB_ACTIONS:-false}"

die() {
  if [ "$in_actions" = "true" ]; then echo "::error title=contextdog check::$1"; else echo "error: $1" >&2; fi
  exit 1
}

[ -n "$url" ] || die "input 'url' is empty"
case "$fail_on" in fail|warn) ;; *) die "input 'fail-on' must be 'fail' or 'warn', got '$fail_on'" ;; esac

query="url=$(jq -rn --arg u "$url" '$u | @uri')&format=json"
[ "$sse" = "true" ] && query="$query&sse=1"

# /check allows a few requests a minute per IP and caches results for 5 minutes.
# Retry rate limits (429) and gateway errors (5xx) a few times, waiting longer each time.
body="$(mktemp)"
trap 'rm -f "$body"' EXIT
status=""
for attempt in 1 2 3 4; do
  status="$(curl -sS --max-time 60 -o "$body" -w '%{http_code}' \
    -H 'Accept: application/json' -A 'contextdog-check-action' \
    "$api/check?$query")" || status="000"
  case "$status" in
    200) break ;;
    429|5??|000)
      [ "$attempt" -lt 4 ] || break
      wait=$((attempt * 20))
      echo "contextdog answered HTTP $status; retrying in ${wait}s (attempt $attempt of 4)"
      sleep "$wait" ;;
    *) break ;;
  esac
done
[ "$status" != "000" ] || die "could not reach $api/check"
[ "$status" = "200" ] || die "contextdog /check answered HTTP $status: $(head -c 300 "$body")"
jq -e 'type == "object" and has("verdict")' "$body" >/dev/null 2>&1 || die "unexpected answer from contextdog: $(head -c 300 "$body")"

verdict="$(jq -r '.verdict' "$body")"
state="$(jq -r '.state // ""' "$body")"
latency="$(jq -r '.latency_ms // ""' "$body")"

echo "contextdog check: $url"
echo "verdict: $verdict   state: $state   latency: ${latency}ms"
echo
jq -r '.findings // [] | .[] | "  [\(.level | ascii_upcase)] \(.title)\(if (.detail // "") != "" then ": " + .detail else "" end)"' "$body"
echo
echo "Full report: $api/check?url=$(jq -rn --arg u "$url" '$u | @uri')"

if [ "$in_actions" = "true" ]; then
  # Annotations: escape per GitHub's workflow-command rules.
  jq -r '.findings // [] | .[] | select(.level == "fail" or .level == "warn")
    | def esc: gsub("%"; "%25") | gsub("\r"; "%0D") | gsub("\n"; "%0A");
      def escp: esc | gsub(":"; "%3A") | gsub(","; "%2C");
      "::\(if .level == "fail" then "error" else "warning" end) title=\(("contextdog: " + .title) | escp)::\((.detail // .title) | esc)"' "$body"

  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    { echo "verdict=$verdict"; echo "state=$state"; } >> "$GITHUB_OUTPUT"
  fi
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    {
      echo "### contextdog check: \`$url\`"
      echo
      echo "**Verdict: $verdict** · state: $state · latency: ${latency}ms"
      echo
      echo "| Level | Finding | Detail |"
      echo "| --- | --- | --- |"
      jq -r '.findings // [] | .[] | "| \(.level) | \(.title | gsub("\\|"; "\\|")) | \((.detail // "") | gsub("\\|"; "\\|") | gsub("\n"; " ")) |"' "$body"
      # Listed in the official MCP Registry: offer the live status badge for the README.
      jq -r '.listed // [] | .[0] // empty | "\n**Live status badge** for your README (checked hourly by contextdog):\n\n```markdown\n\(.badge_markdown)\n```"' "$body"
    } >> "$GITHUB_STEP_SUMMARY"
  fi
fi

case "$verdict" in
  fail) exit 1 ;;
  warn) [ "$fail_on" = "warn" ] && exit 1 || exit 0 ;;
  pass) exit 0 ;;
  *) die "unknown verdict '$verdict'" ;;
esac
