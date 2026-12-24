#!/usr/bin/env bash
# Remove only symlinks managed by install.sh. Repo files stay untouched.
set -euo pipefail

DOTFILES="${DOTFILES:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

DRY_RUN=false
RESTORE=false

for arg in "$@"; do
  case "$arg" in
    --dry-run)          DRY_RUN=true ;;
    --restore-backups)  RESTORE=true ;;
    -h|--help)
      cat <<'EOF'
Usage: ./uninstall.sh [options]

Options:
  --dry-run          Show what would be removed
  --restore-backups  Move *.bak backups back after unlinking
  -h, --help         Show this help

Only symlinks pointing into this repo are removed. Repo files, packages,
and cloned zsh plugins are left alone.
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg (try --help)" >&2
      exit 2
      ;;
  esac
done

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m  ok\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m  warn\033[0m %s\n' "$*"; }

unlink_if_ours() {
  local dst="$1"
  if [[ ! -L "$dst" ]]; then
    return
  fi

  local target
  target="$(readlink "$dst")"
  case "$target" in
    "$DOTFILES"/*)
      if $DRY_RUN; then
        echo "Would remove: $dst -> $target"
      else
        rm "$dst"
        ok "removed $dst"
      fi
      ;;
    *)
      warn "leaving $dst (points outside repo: $target)"
      ;;
  esac
}

restore_backup() {
  local dst="$1"
  if ! $RESTORE; then
    return
  fi
  if [[ ! -e "$dst" && -e "$dst.bak" ]]; then
    if $DRY_RUN; then
      echo "Would restore: $dst.bak -> $dst"
    else
      mv "$dst.bak" "$dst"
      ok "restored $dst from backup"
    fi
  fi
}

info "Unlinking Termux dotfiles ..."
for name in zsh tmux git nvim; do
  unlink_if_ours "$CONFIG_HOME/$name"
  restore_backup "$CONFIG_HOME/$name"
done

unlink_if_ours "$HOME/.zshenv"
restore_backup "$HOME/.zshenv"

echo
if $DRY_RUN; then
  echo "Dry run complete — nothing was changed."
else
  echo "Done. Packages and repo content were not removed."
fi
