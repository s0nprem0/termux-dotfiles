#!/usr/bin/env sh
# tmux copy-mode yank helper: always store the selection in the tmux buffer
# and also send it to the Android clipboard when Termux:API is available
# and responding. A missing Termux:API add-on app must not break tmux yanks.
set -u

tmp="$(mktemp "${TMPDIR:-/tmp}/tmux-yank.XXXXXX")" || exit 1
trap 'rm -f "$tmp"' 0

cat > "$tmp" || exit 0
tmux loadb - < "$tmp"

if command -v termux-clipboard-set >/dev/null 2>&1; then
  if command -v timeout >/dev/null 2>&1; then
    timeout 2 termux-clipboard-set < "$tmp" >/dev/null 2>&1 || true
  else
    termux-clipboard-set < "$tmp" >/dev/null 2>&1 || true
  fi
fi
