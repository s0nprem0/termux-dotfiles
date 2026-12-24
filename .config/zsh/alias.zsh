# Better ls (eza required; fall back to plain ls if absent)
if (( $+commands[eza] )); then
  alias ls='eza --icons'
  alias ll='eza -lh --icons --git'       # Detailed Listing
  alias la='eza -lah --icons --git'     # Detailed Listing including hidden files
  alias tree='eza --tree --icons'       # Tree view
fi

# Termux/Android helpers. Clipboard requires the Termux:API add-on app; the
# open/webopen and wake helpers come from Termux itself/termux-tools.
if is_termux; then
  if (( $+commands[termux-clipboard-set] && $+commands[termux-clipboard-get] )); then
    # The termux-api package installs these commands, but they only work when
    # the separate Termux:API add-on app is installed and responding. Probe
    # once on first use so shell startup stays fast and missing-app calls fail
    # with a clear message instead of silently doing nothing.
    _termux_api_ready() {
      if [[ -z "${_TERMUX_API_READY:-}" ]]; then
        if (( $+commands[termux-battery-status] && $+commands[timeout] )) &&
           timeout 1 termux-battery-status >/dev/null 2>&1; then
          _TERMUX_API_READY=yes
        else
          _TERMUX_API_READY=no
        fi
      fi
      [[ "$_TERMUX_API_READY" == yes ]]
    }
    _termux_api_missing() {
      print -u2 "zsh: Termux:API app is not installed or not responding; install the Termux:API add-on APK from the same source as Termux."
    }
    pbcopy() {
      if _termux_api_ready; then
        termux-clipboard-set "$@"
      else
        _termux_api_missing
        return 1
      fi
    }
    pbpaste() {
      if _termux_api_ready; then
        termux-clipboard-get "$@"
      else
        _termux_api_missing
        return 1
      fi
    }
  fi

  if (( $+commands[termux-open] )); then
    alias open='termux-open'
  fi

  if (( $+commands[termux-open-url] )); then
    alias webopen='termux-open-url'
  fi

  if (( $+commands[termux-wake-lock] )); then
    alias awake='termux-wake-lock'
    alias asleep='termux-wake-unlock'
  fi
fi

alias git_personal='git config user.email "s0nprem0@proton.me" && git config user.name "s0nprem0"'
alias git_academic='git config user.email "jaysonbulugagao@gmail.com" && git config user.name "202302986"'
