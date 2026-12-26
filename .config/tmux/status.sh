#!/bin/sh
# Battery percentage for the tmux status bar.
# Result is cached briefly so the 2-second status refresh does not spawn
# termux-battery-status constantly. Prints nothing when Termux:API is missing.
set -u

cache="${TMPDIR:-/tmp}/tmux-battery-$(id -u)"
ttl=30
now="$(date +%s)" || exit 0

if [ -r "$cache" ]; then
  ts=""
  value=""
  {
    read -r ts
    read -r value
  } < "$cache"

  if [ -n "$ts" ] && [ $((now - ts)) -lt "$ttl" ]; then
    if [ -n "$value" ]; then
      printf '%s ' "$value"
    fi
    exit 0
  fi
fi

pct=""
if command -v termux-battery-status >/dev/null 2>&1 &&
   command -v timeout >/dev/null 2>&1; then
  status="$(timeout 1 termux-battery-status 2>/dev/null || true)"
  pct="$(printf '%s\n' "$status" |
    sed -n 's/.*"percentage"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' |
    head -n 1)"
fi

value=""
if [ -n "$pct" ]; then
  value="${pct}%"
fi

printf '%s\n%s\n' "$now" "$value" > "$cache" 2>/dev/null || true

if [ -n "$value" ]; then
  printf '%s ' "$value"
fi
exit 0
