# Better ls (eza required; fall back to plain ls if absent)
if (( $+commands[eza] )); then
  alias ls='eza --icons'
  alias ll='eza -lh --icons --git'       # Detailed Listing
  alias la='eza -lah --icons --git'     # Detailed Listing including hidden files
  alias tree='eza --tree --icons'       # Tree view
fi

# Termux/Android helpers. These require the Termux:API add-on app.
if is_termux; then
  if (( $+commands[termux-clipboard-set] && $+commands[termux-clipboard-get] )); then
    alias pbcopy='termux-clipboard-set'
    pbpaste() { termux-clipboard-get; }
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
