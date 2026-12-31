# Better ls (eza required; fall back to plain ls if absent)
if (( $+commands[eza] )); then
  alias ls='eza --icons'
  alias ll='eza -lh --icons --git'       # Detailed Listing
  alias la='eza -lah --icons --git'     # Detailed Listing including hidden files
  alias tree='eza --tree --icons'       # Tree view
fi

# Termux/Android helpers. Clipboard/notifications require the Termux:API
# add-on app; the open/webopen and wake helpers come from Termux itself/termux-tools.
if is_termux; then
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

  if (( $+commands[termux-clipboard-set] && $+commands[termux-clipboard-get] )); then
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

  # Run a command and notify (with vibration) when it finishes or fails.
  notify() {
    if (( $# == 0 )) || [[ "$1" == "-h" || "$1" == "--help" ]]; then
      print -r -- "usage: notify <command> [args...]"
      (( $# == 0 )) && return 2
      return 0
    fi
    [[ "$1" == "--" ]] && shift

    local label="$*"
    local start=$SECONDS
    "$@"
    local rc=$?
    local elapsed=$(( SECONDS - start ))
    local result="finished"
    (( rc == 0 )) || result="failed (exit $rc)"

    if _termux_api_ready && (( $+commands[termux-notification] )); then
      termux-notification \
        --id "dotfiles-notify-$$" \
        --title "Command $result" \
        --content "$label (${elapsed}s)" >/dev/null 2>&1 || true
      if (( $+commands[termux-vibrate] )); then
        termux-vibrate -d 150 >/dev/null 2>&1 || true
      fi
    else
      print -u2 "notify: $label $result in ${elapsed}s"
    fi
    return $rc
  }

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
