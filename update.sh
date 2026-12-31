#!/usr/bin/env bash
# Pull the latest dotfiles, update zsh/Neovim plugins, then re-apply install.sh.
set -euo pipefail

DOTFILES="${DOTFILES:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

DRY_RUN=false
DO_PULL=true
DO_PLUGINS=true
DO_NVIM=true
DO_INSTALL=true
INSTALL_ARGS=()

for arg in "$@"; do
  case "$arg" in
    --dry-run)    DRY_RUN=true ;;
    --no-pull)    DO_PULL=false ;;
    --backup)     INSTALL_ARGS+=(--backup) ;;
    --no-mirror)  INSTALL_ARGS+=(--no-mirror) ;;
    --no-plugins) DO_PLUGINS=false ;;
    --no-nvim)    DO_NVIM=false ;;
    --no-install) DO_INSTALL=false ;;
    -h|--help)
      cat <<'EOF'
Usage: ./update.sh [options]

Pull the latest dotfiles with git, update zsh plugins, sync Neovim plugins,
then re-run install.sh and verify the result with install.sh --check.

Options:
  --dry-run      Show what would be updated without changing anything
  --no-pull      Skip git pull
  --backup       Create a dotfiles snapshot with backup.sh before reinstalling
  --no-mirror    Skip re-benchmarking the Termux package mirror
  --no-plugins   Skip updating zsh plugins
  --no-nvim      Skip Neovim (LazyVim) plugin sync
  --no-install   Skip re-running install.sh
  -h, --help     Show this help

Environment:
  SKIP_UPGRADE=1  Passed through to install.sh to skip `pkg upgrade`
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
err()  { printf '\033[1;31m  error\033[0m %s\n' "$*" >&2; }

update_repo() {
  if ! $DO_PULL; then
    warn "Skipping git pull (--no-pull)"
    return
  fi

  if [[ ! -d "$DOTFILES/.git" ]]; then
    warn "$DOTFILES is not a git worktree; skipping git pull"
    return
  fi

  if $DRY_RUN; then
    echo "Would run: git -C $DOTFILES pull --ff-only"
    return
  fi

  info "Pulling latest dotfiles ..."
  if git -C "$DOTFILES" pull --ff-only; then
    ok "dotfiles updated"
  else
    err "git pull --ff-only failed; resolve local changes/divergence and retry"
    return 1
  fi
}

update_zsh_plugins() {
  if ! $DO_PLUGINS; then
    warn "Skipping zsh plugin updates (--no-plugins)"
    return
  fi

  local plugins_dir="$CONFIG_HOME/zsh/plugins"
  local updated=0 dir name

  shopt -s nullglob
  for dir in "$plugins_dir"/*; do
    [[ -d "$dir/.git" ]] || continue
    name="$(basename "$dir")"
    if $DRY_RUN; then
      echo "Would run: git -C $dir pull --ff-only"
    elif git -C "$dir" pull --ff-only --quiet; then
      ok "updated zsh plugin: $name"
    else
      warn "could not update zsh plugin: $name"
    fi
    updated=$((updated + 1))
  done
  shopt -u nullglob

  if (( updated == 0 )); then
    warn "no zsh plugins found in $plugins_dir (run ./install.sh)"
  fi
}

update_nvim_plugins() {
  if ! $DO_NVIM; then
    warn "Skipping Neovim plugin sync (--no-nvim)"
    return
  fi

  if ! command -v nvim >/dev/null 2>&1; then
    warn "nvim not found; skipping Neovim plugin sync"
    return
  fi

  local lazy="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy"
  if [[ ! -d "$lazy/lazy.nvim" ]]; then
    warn "Neovim plugins are not bootstrapped yet (run nvim once); skipping sync"
    return
  fi

  if $DRY_RUN; then
    echo "Would run: nvim --headless '+Lazy! sync' +qa"
    return
  fi

  info "Syncing Neovim plugins ..."
  local log
  log="$(mktemp "${TMPDIR:-/tmp}/dotfiles-nvim-sync.XXXXXX")"
  local sync_ok=true

  if command -v timeout >/dev/null 2>&1; then
    timeout 300 nvim --headless "+Lazy! sync" +qa >"$log" 2>&1 || sync_ok=false
  else
    nvim --headless "+Lazy! sync" +qa >"$log" 2>&1 || sync_ok=false
  fi

  if $sync_ok; then
    rm -f "$log"
    ok "Neovim plugins synced"
  else
    warn "Neovim plugin sync failed or timed out (log: $log)"
    tail -n 10 "$log" >&2 || true
  fi
}

apply_install() {
  if ! $DO_INSTALL; then
    warn "Skipping install.sh (--no-install)"
    return
  fi

  local installer="$DOTFILES/install.sh"
  if [[ ! -x "$installer" ]]; then
    warn "install.sh not found or not executable: $installer"
    return
  fi

  if $DRY_RUN; then
    info "Previewing install.sh ..."
    "$installer" --dry-run "${INSTALL_ARGS[@]}"
    return
  fi

  info "Re-applying dotfiles ..."
  "$installer" "${INSTALL_ARGS[@]}"

  info "Verifying installation ..."
  if "$installer" --check; then
    ok "all checks passed"
  else
    warn "some checks failed; review the output above"
    return 1
  fi
}

info "Updating dotfiles in $DOTFILES"
update_repo
update_zsh_plugins
update_nvim_plugins
apply_install

echo
if $DRY_RUN; then
  echo "Update dry run complete — nothing was changed."
else
  echo "Done."
fi
