#!/usr/bin/env bash
# Termux dotfiles installer: packages, symlinks, git host config, zsh plugins.
set -euo pipefail

DOTFILES="${DOTFILES:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

DRY_RUN=false
DO_PKGS=true
DO_PLUGINS=true
DO_CHSH=true

for arg in "$@"; do
  case "$arg" in
    --dry-run)     DRY_RUN=true ;;
    --no-packages) DO_PKGS=false ;;
    --no-plugins)  DO_PLUGINS=false ;;
    --no-chsh)     DO_CHSH=false ;;
    -h|--help)
      cat <<'EOF'
Usage: ./install.sh [options]

Options:
  --dry-run       Show the plan without changing anything
  --no-packages   Skip pkg update/upgrade/install
  --no-plugins    Skip cloning zsh plugins
  --no-chsh       Do not change the default shell to zsh
  -h, --help      Show this help

Environment:
  SKIP_UPGRADE=1  Refresh package lists but skip `pkg upgrade`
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

is_termux() {
  [[ -n "${TERMUX_VERSION:-}" ]] ||
    [[ "${PREFIX:-}" == *com.termux* ]] ||
    [[ -d /data/data/com.termux/files/usr ]]
}

if ! is_termux && ! $DRY_RUN; then
  err "This installer targets Termux. Run it inside the Termux app on your tablet."
  err "Use --dry-run here if you only want to preview the plan."
  exit 1
fi

TERMUX_PKGS=(
  # shell & terminal
  zsh tmux neovim
  # shell/CLI tooling used by the ported configs
  fzf fd ripgrep bat eza zoxide atuin git-delta coreutils
  # SSH to the Arch WSL box
  openssh mosh
  # Neovim / LazyVim runtime needs
  nodejs npm python clang make lua-language-server
  # Android integration (also install the Termux:API app)
  termux-api
  # helpers used by plugin/Mason downloads
  git curl wget unzip tar gzip xz-utils
)

install_packages() {
  if ! $DO_PKGS; then
    warn "Skipping packages (--no-packages)"
    return
  fi

  if $DRY_RUN; then
    echo "Would run: pkg update"
    if [[ "${SKIP_UPGRADE:-0}" != "1" ]]; then
      echo "Would run: pkg upgrade -y"
    fi
    echo "Would run: pkg install -y ${TERMUX_PKGS[*]}"
    return
  fi

  if ! command -v pkg >/dev/null 2>&1; then
    warn "pkg not found; skipping package install"
    return
  fi

  info "Refreshing Termux package lists ..."
  pkg update || warn "pkg update failed; continuing with existing lists"

  if [[ "${SKIP_UPGRADE:-0}" != "1" ]]; then
    info "Upgrading installed packages ..."
    pkg upgrade -y || warn "pkg upgrade failed; continuing"
  else
    warn "Skipping pkg upgrade (SKIP_UPGRADE=1)"
  fi

  info "Installing packages ..."
  pkg install -y "${TERMUX_PKGS[@]}"
  ok "packages installed"
}

rotate_backup() {
  local dst="$1"
  if [[ -e "$dst.bak" ]]; then
    mv "$dst.bak" "$dst.bak.previous"
  fi
  mv "$dst" "$dst.bak"
}

link_dir() {
  local name="$1"
  local src="$DOTFILES/.config/$name"
  local dst="$CONFIG_HOME/$name"

  if [[ ! -d "$src" ]]; then
    warn "missing $src; skipping $name"
    return
  fi

  if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
    ok "$name already linked"
    return
  fi

  if $DRY_RUN; then
    echo "Would link: $dst -> $src"
    return
  fi

  mkdir -p "$CONFIG_HOME"

  if [[ -e "$dst" && ! -L "$dst" ]]; then
    rotate_backup "$dst"
    warn "backed up existing $name to $name.bak"
  fi

  ln -sfn "$src" "$dst"
  ok "linked $name"
}

link_root_file() {
  local file="$1"
  local src="$DOTFILES/$file"
  local dst="$HOME/$file"

  [[ -f "$src" ]] || return 0

  if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
    ok "$file already linked"
    return
  fi

  if $DRY_RUN; then
    echo "Would link: $dst -> $src"
    return
  fi

  if [[ -e "$dst" && ! -L "$dst" ]]; then
    rotate_backup "$dst"
    warn "backed up existing $file to $file.bak"
  fi

  ln -sfn "$src" "$dst"
  ok "linked $file"
}

deploy_git_host() {
  local src="$DOTFILES/.config/git/hosts/termux.gitconfig"
  local dst="$CONFIG_HOME/git/host.gitconfig"

  [[ -f "$src" ]] || {
    warn "missing $src"
    return
  }

  if $DRY_RUN; then
    echo "Would copy: $src -> $dst"
    return
  fi

  mkdir -p "$CONFIG_HOME/git"
  cp "$src" "$dst"
  ok "wrote git host config"
}

install_zsh_plugins() {
  if ! $DO_PLUGINS; then
    warn "Skipping zsh plugins (--no-plugins)"
    return
  fi

  local plugins_dir="$CONFIG_HOME/zsh/plugins"
  local specs=(
    zsh-users/zsh-autosuggestions
    zsh-users/zsh-completions
    zdharma-continuum/fast-syntax-highlighting
    Aloxaf/fzf-tab
  )

  for spec in "${specs[@]}"; do
    local repo="${spec#*/}"
    local dest="$plugins_dir/$repo"

    if [[ -d "$dest/.git" ]]; then
      ok "plugin present: $repo"
      continue
    fi

    if $DRY_RUN; then
      echo "Would clone: https://github.com/$spec.git -> $dest"
      continue
    fi

    if ! command -v git >/dev/null 2>&1; then
      warn "git not found; skipping zsh plugins"
      return
    fi

    mkdir -p "$plugins_dir"
    if git clone --depth=1 --quiet "https://github.com/$spec.git" "$dest"; then
      ok "cloned plugin: $repo"
    else
      warn "could not clone plugin: $spec (plugin.zsh will retry on first shell)"
    fi
  done
}

set_default_shell() {
  if ! $DO_CHSH; then
    warn "Skipping default-shell change (--no-chsh)"
    return
  fi

  if [[ "${SHELL:-}" == *zsh ]]; then
    ok "default shell is already zsh"
    return
  fi

  if $DRY_RUN; then
    echo "Would run: chsh -s zsh"
    return
  fi

  if ! command -v chsh >/dev/null 2>&1; then
    warn "chsh not found; set zsh manually with: chsh -s zsh"
    return
  fi

  if chsh -s zsh; then
    ok "default shell set to zsh"
  else
    warn "could not change shell automatically; run: chsh -s zsh"
  fi
}

info "Deploying Termux dotfiles from $DOTFILES"
install_packages

info "Deploying config links ..."
link_dir zsh
link_dir tmux
link_dir git
link_dir nvim
link_root_file .zshenv
deploy_git_host

info "Installing zsh plugins ..."
install_zsh_plugins

info "Configuring shell ..."
set_default_shell

echo
if $DRY_RUN; then
  echo "Dry run complete — nothing was changed."
else
  cat <<'EOF'
Done.

Next steps:
  1. Restart Termux, or run: exec zsh
  2. Install the Termux:API app from the same source as Termux
     (F-Droid or GitHub) so clipboard/open helpers work.
  3. Run `nvim` once to bootstrap LazyVim (needs network the first time).
  4. Project files belong in ~/ (e.g. ~/projects), not /sdcard.
EOF
fi
