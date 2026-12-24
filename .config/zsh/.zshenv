# ~/.config/zsh/.zshenv — Termux edition

# ---------- XDG base directories ----------
export XDG_BIN_HOME="$HOME/.local/bin"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_CACHE_HOME="$HOME/.cache"
export XDG_DATA_HOME="$HOME/.local/share"
export XDG_LIB_HOME="$HOME/.local/lib"
export XDG_STATE_HOME="$HOME/.local/state"

# ---------- Route Zsh ----------
export ZDOTDIR="${XDG_CONFIG_HOME}/zsh"

# ---------- Platform detection ----------
is_termux() {
  [[ -n "${TERMUX_VERSION:-}" ]] ||
    [[ "${PREFIX:-}" == *com.termux* ]] ||
    [[ -d /data/data/com.termux/files/usr ]]
}

# ---------- Pager ----------
if command -v bat >/dev/null 2>&1; then
  export MANPAGER="bat -l man -p"
elif command -v batcat >/dev/null 2>&1; then
  export MANPAGER="batcat -l man -p"
fi

# ---------- Editor ----------
export EDITOR="nvim"
export VISUAL="nvim"

# ---------- GPG ----------
if [[ -o interactive && -n "$TTY" ]]; then
  export GPG_TTY="$TTY"
fi

# ---------- PATH ----------
typeset -U path
[[ -d "$HOME/.local/bin" ]] && export PATH="$HOME/.local/bin:$PATH"
[[ -d "$HOME/.config/composer/vendor/bin" ]] && export PATH="$HOME/.config/composer/vendor/bin:$PATH"
[[ -d "$HOME/.cache/.bun/bin" ]] && export PATH="$HOME/.cache/.bun/bin:$PATH"
[[ -d "$HOME/.nub/bin" ]] && export PATH="$HOME/.nub/bin:$PATH"
[[ -d "$HOME/.nub/shims" ]] && export PATH="$HOME/.nub/shims:$PATH"

export DOCKER_CONFIG="${XDG_CONFIG_HOME}/docker"
export GNUPGHOME="$XDG_DATA_HOME/gnupg"

# Termux has no /run/user/$UID and no writable /tmp. Prefer $TMPDIR
# ($PREFIX/tmp) for the per-user runtime directory.
if [[ -z "$XDG_RUNTIME_DIR" ]]; then
  if [[ -d "/run/user/$(id -u)" ]]; then
    export XDG_RUNTIME_DIR="/run/user/$(id -u)"
  elif [[ -n "${TMPDIR:-}" && -d "$TMPDIR" ]]; then
    export XDG_RUNTIME_DIR="$TMPDIR/xdg-runtime-$(id -u)"
  else
    export XDG_RUNTIME_DIR="$XDG_STATE_HOME/xdg-runtime"
  fi
fi
if [[ ! -d "$XDG_RUNTIME_DIR" ]]; then
  mkdir -p "$XDG_RUNTIME_DIR"
  chmod 700 "$XDG_RUNTIME_DIR"
fi

# Termux:API helpers (only usable when the Termux:API app is installed too).
if command -v termux-open-url >/dev/null 2>&1; then
  export BROWSER=termux-open-url
fi

# Cache/state dirs used by .zshrc (compinit, dircolors, zoxide, atuin, fzf).
mkdir -p "$XDG_CACHE_HOME/zsh" "$XDG_STATE_HOME/zsh"
