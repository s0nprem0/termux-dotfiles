#!/usr/bin/env bash
# Remove only symlinks managed by install.sh and the Nerd Font it installed.
# Repo files stay untouched.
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

Only symlinks pointing into this repo and a Nerd Font installed by
install.sh are removed. Repo files, packages, and cloned zsh plugins
are left alone.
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

remove_generated_git_host() {
  local src="$DOTFILES/.config/git/hosts/termux.gitconfig"
  local dst="$CONFIG_HOME/git/host.gitconfig"

  [[ -e "$dst" && ! -L "$dst" ]] || return 0

  if [[ -f "$src" ]] && [[ "$(cat "$dst")" == "$(cat "$src")" ]]; then
    if $DRY_RUN; then
      echo "Would remove: $dst (generated git host config)"
    else
      rm -f "$dst"
      ok "removed generated git host config"
    fi
  else
    local real_dst="$dst"
    if [[ -L "$CONFIG_HOME/git" ]]; then
      real_dst="$(readlink "$CONFIG_HOME/git")/host.gitconfig"
    fi
    warn "leaving $real_dst (differs from repo source; not removing)"
  fi
}

info "Unlinking Termux dotfiles ..."
# Remove the generated host config while ~/.config/git still points at the
# repo; unlinking the git dir first would hide the file from this check.
remove_generated_git_host

for name in zsh tmux git nvim opencode; do
  unlink_if_ours "$CONFIG_HOME/$name"
  restore_backup "$CONFIG_HOME/$name"
done
restore_backup "$CONFIG_HOME/git/host.gitconfig"

unlink_if_ours "$HOME/.zshenv"
restore_backup "$HOME/.zshenv"

unlink_if_ours "$HOME/.termux/colors.properties"
restore_backup "$HOME/.termux/colors.properties"
unlink_if_ours "$HOME/.termux/termux.properties"
restore_backup "$HOME/.termux/termux.properties"

remove_installed_font() {
  local font="$HOME/.termux/font.ttf"
  local marker="$HOME/.termux/.dotfiles-font.sha256"

  [[ -f "$marker" ]] || return 0

  if [[ ! -f "$font" ]]; then
    if $DRY_RUN; then
      echo "Would remove stale marker: $marker"
    else
      rm -f "$marker"
      ok "removed stale font marker"
    fi
    return
  fi

  local expected actual
  expected="$(cat "$marker")"
  actual="$(sha256sum "$font" | cut -d' ' -f1)"
  if [[ "$actual" != "$expected" ]]; then
    warn "leaving ~/.termux/font.ttf (not the font installed by dotfiles)"
    return
  fi

  if $DRY_RUN; then
    echo "Would remove: $font (installed Nerd Font)"
    echo "Would remove: $marker"
  else
    rm -f "$font" "$marker"
    ok "removed installed Nerd Font from ~/.termux/font.ttf"
  fi
}

remove_installed_font
restore_backup "$HOME/.termux/font.ttf"

unlink_if_ours "$HOME/.termux/boot/start-sshd"
restore_backup "$HOME/.termux/boot/start-sshd"

if ! $DRY_RUN; then
  rmdir "$HOME/.termux/boot" 2>/dev/null || true
  rmdir "$HOME/.termux" 2>/dev/null || true
fi

echo
if $DRY_RUN; then
  echo "Dry run complete — nothing was changed."
else
  echo "Done. Packages and repo content were not removed."
fi
