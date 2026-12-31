#!/usr/bin/env bash
# Termux dotfiles installer: packages, symlinks, git host config, terminal
# styling (Nerd Font + colors), zsh plugins.
set -euo pipefail

DOTFILES="${DOTFILES:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
TERMUX_RUNTIME_DIR="$HOME/.termux"
PREFIX_DIR="${PREFIX:-/data/data/com.termux/files/usr}"
MIRROR_DIR="$PREFIX_DIR/etc/termux/mirrors"
MIRROR_CONNECT_TIMEOUT=3
MIRROR_MAX_TIME=5

# Used only if termux-tools did not ship its mirror definitions.
FALLBACK_MIRRORS=(
  "https://packages-cf.termux.dev/apt/termux-main|https://packages-cf.termux.dev/apt/termux-root|https://packages-cf.termux.dev/apt/termux-x11"
  "https://packages.termux.dev/apt/termux-main|https://packages.termux.dev/apt/termux-root|https://packages.termux.dev/apt/termux-x11"
  "https://mirrors.tuna.tsinghua.edu.cn/termux/apt/termux-main|https://mirrors.tuna.tsinghua.edu.cn/termux/apt/termux-root|https://mirrors.tuna.tsinghua.edu.cn/termux/apt/termux-x11"
  "https://mirrors.bfsu.edu.cn/termux/apt/termux-main|https://mirrors.bfsu.edu.cn/termux/apt/termux-root|https://mirrors.bfsu.edu.cn/termux/apt/termux-x11"
  "https://mirrors.aliyun.com/termux/termux-main|https://mirrors.aliyun.com/termux/termux-root|https://mirrors.aliyun.com/termux/termux-x11"
  "https://mirrors.ustc.edu.cn/termux/termux-main|https://mirrors.ustc.edu.cn/termux/termux-root|https://mirrors.ustc.edu.cn/termux/termux-x11"
  "https://mirror.freedif.org/termux/termux-main|https://mirror.freedif.org/termux/termux-root|https://mirror.freedif.org/termux/termux-x11"
  "https://plug-mirror.rcac.purdue.edu/termux/termux-main|https://plug-mirror.rcac.purdue.edu/termux/termux-root|https://plug-mirror.rcac.purdue.edu/termux/termux-x11"
)

# GohuFont 11 Nerd Font Mono, pinned to the Nerd Fonts release archive and
# verified by hash. Termux reads ~/.termux/font.ttf directly, so no
# Termux:Styling addon app is required.
NERD_FONT_VERSION="v3.5.1"
NERD_FONT_ARCHIVE="Gohu.zip"
NERD_FONT_ARCHIVE_URL="https://github.com/ryanoasis/nerd-fonts/releases/download/${NERD_FONT_VERSION}/${NERD_FONT_ARCHIVE}"
NERD_FONT_ARCHIVE_SHA256="c7e22cdcb769f854b33add309c05eed136f724432d601ed85194028a148e11c1"
NERD_FONT_MEMBER="GohuFont11NerdFontMono-Regular.ttf"
NERD_FONT_SHA256="3b8170f8f89679942c29fa144d85e7ca55eb90a15f4faad3b81d77ccd7afd5bc"

DRY_RUN=false
DO_PKGS=true
DO_MIRROR=true
DO_BACKUP=false
DO_PLUGINS=true
DO_CHSH=true
DO_FONT=true
DO_CHECK=false
MIRROR_ONLY=false

for arg in "$@"; do
  case "$arg" in
    --dry-run)     DRY_RUN=true ;;
    --mirror-only) MIRROR_ONLY=true ;;
    --backup)      DO_BACKUP=true ;;
    --no-packages) DO_PKGS=false ;;
    --no-mirror)   DO_MIRROR=false ;;
    --no-plugins)  DO_PLUGINS=false ;;
    --no-chsh)     DO_CHSH=false ;;
    --no-font)     DO_FONT=false ;;
    --check)       DO_CHECK=true ;;
    -h|--help)
      cat <<'EOF'
Usage: ./install.sh [options]

Options:
  --dry-run       Show the plan without changing anything
  --mirror-only   Benchmark and pin the fastest Termux mirror, then exit
  --backup        Create a dotfiles snapshot with backup.sh before deploying
  --no-packages   Skip pkg update/upgrade/install (and mirror selection)
  --no-mirror     Skip benchmarking and pinning the fastest Termux mirror
  --no-plugins    Skip cloning zsh plugins
  --no-chsh       Do not change the default shell to zsh
  --no-font       Skip downloading the Nerd Font into ~/.termux
  --check         Verify the installed state (read-only) and exit non-zero on failures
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

if ! is_termux && ! $DRY_RUN && ! $DO_CHECK; then
  err "This installer targets Termux. Run it inside the Termux app on your tablet."
  err "Use --dry-run here if you only want to preview the plan."
  exit 1
fi

TERMUX_PKGS=(
  # shell & terminal
  zsh tmux neovim
  # shell/CLI tooling used by the ported configs
  fzf fd ripgrep bat eza zoxide atuin git-delta coreutils
  # SSH to the Arch WSL box; sshd runs under the termux-services (runit) daemon
  openssh mosh termux-services
  # Neovim / LazyVim runtime needs
  nodejs npm python clang make lua-language-server
  # Android integration (also install the Termux:API app)
  termux-api
  # helpers used by plugin/Mason downloads
  git curl wget unzip tar gzip xz-utils
)

mirror_info() {
  local file="$1"
  (
    unset MAIN ROOT X11 WEIGHT
    # shellcheck disable=SC1090
    source "$file" >/dev/null 2>&1 || exit 1
    printf '%s\t%s\t%s\t%s\n' "${MAIN:-}" "${ROOT:-}" "${X11:-}" "${WEIGHT:-}"
  )
}

termux_has_repo() {
  local repo="$1" dir="$PREFIX_DIR/etc/apt/sources.list.d"
  [[ -f "$dir/$repo.sources" || -f "$dir/$repo.list" ]]
}

current_main_mirror_url() {
  local apt_dir="$PREFIX_DIR/etc/apt"
  if [[ -f "$apt_dir/sources.list.d/main.sources" ]]; then
    awk '/^[[:space:]]*URIs:[[:space:]]+/ { print $2; exit }' \
      "$apt_dir/sources.list.d/main.sources"
  elif [[ -f "$apt_dir/sources.list" ]]; then
    awk '/^[[:space:]]*deb[[:space:]]+https?:\/\// { print $2; exit }' \
      "$apt_dir/sources.list"
  fi
}

rewrite_deb822_uri() {
  local file="$1" url="$2" safe
  [[ -n "$url" ]] || return 1
  grep -qE '^[[:space:]]*URIs:[[:space:]]+' "$file" || return 1
  safe="${url//\\/\\\\}"
  safe="${safe//&/\\&}"
  safe="${safe//|/\\|}"
  sed -i -E "s|^([[:space:]]*URIs:[[:space:]]*).*|\1${safe}|" "$file" || return 1
}

rewrite_legacy_deb() {
  local file="$1" url="$2" safe
  [[ -n "$url" ]] || return 1
  grep -qE '^[[:space:]]*deb[[:space:]]+https?://' "$file" || return 1
  safe="${url//\\/\\\\}"
  safe="${safe//&/\\&}"
  safe="${safe//|/\\|}"
  sed -i -E "s|^([[:space:]]*deb[[:space:]]+)https?://[^[:space:]]+|\1${safe}|" "$file" || return 1
}

apply_mirror_sources() {
  local main="$1" root="$2" x11="$3"
  local apt_dir="$PREFIX_DIR/etc/apt"
  local updated=0

  if [[ -f "$apt_dir/sources.list.d/main.sources" ]] &&
     rewrite_deb822_uri "$apt_dir/sources.list.d/main.sources" "$main"; then
    updated=1
  fi
  if [[ -f "$apt_dir/sources.list.d/main.list" ]] &&
     rewrite_legacy_deb "$apt_dir/sources.list.d/main.list" "$main"; then
    updated=1
  fi
  if [[ -f "$apt_dir/sources.list" ]] &&
     rewrite_legacy_deb "$apt_dir/sources.list" "$main"; then
    updated=1
  fi

  if [[ -n "$root" ]]; then
    if [[ -f "$apt_dir/sources.list.d/root.sources" ]] &&
       rewrite_deb822_uri "$apt_dir/sources.list.d/root.sources" "$root"; then
      updated=1
    fi
    if [[ -f "$apt_dir/sources.list.d/root.list" ]] &&
       rewrite_legacy_deb "$apt_dir/sources.list.d/root.list" "$root"; then
      updated=1
    fi
  fi

  if [[ -n "$x11" ]]; then
    if [[ -f "$apt_dir/sources.list.d/x11.sources" ]] &&
       rewrite_deb822_uri "$apt_dir/sources.list.d/x11.sources" "$x11"; then
      updated=1
    fi
    if [[ -f "$apt_dir/sources.list.d/x11.list" ]] &&
       rewrite_legacy_deb "$apt_dir/sources.list.d/x11.list" "$x11"; then
      updated=1
    fi
  fi

  if (( updated == 0 )); then
    warn "no apt sources file could be updated under $apt_dir"
  else
    ok "updated apt sources for the selected mirror"
  fi
}

collect_mirror_candidates() {
  local -n _out="$1"
  local fallback_dir="$2"
  local f spec main root x11 i=0 count=0

  if [[ -d "$MIRROR_DIR" ]]; then
    shopt -s nullglob
    local files=(
      "$MIRROR_DIR/default"
      "$MIRROR_DIR"/asia/*
      "$MIRROR_DIR"/chinese_mainland/*
      "$MIRROR_DIR"/europe/*
      "$MIRROR_DIR"/north_america/*
      "$MIRROR_DIR"/oceania/*
      "$MIRROR_DIR"/russia/*
      "$MIRROR_DIR"/south_america/*
    )
    shopt -u nullglob
    for f in "${files[@]}"; do
      if [[ -f "$f" ]]; then
        _out+=("$f")
        count=$((count + 1))
      fi
    done
  fi

  if (( count == 0 )); then
    mkdir -p "$fallback_dir"
    for spec in "${FALLBACK_MIRRORS[@]}"; do
      IFS='|' read -r main root x11 <<< "$spec"
      f="$fallback_dir/mirror-$i"
      printf 'WEIGHT=1\nMAIN="%s"\nROOT="%s"\nX11="%s"\n' \
        "$main" "$root" "$x11" > "$f"
      _out+=("$f")
      i=$((i + 1))
    done
  fi
}

run_mirror_batch() {
  local results="$1"
  shift
  local entry main file pids=() pid
  for entry in "$@"; do
    main="${entry%%$'\t'*}"
    file="${entry#*$'\t'}"
    (
      local elapsed
      elapsed="$(curl -fsSL --max-time "$MIRROR_MAX_TIME" \
        --connect-timeout "$MIRROR_CONNECT_TIMEOUT" -o /dev/null \
        -w '%{time_total}' "${main%/}/dists/stable/Release" 2>/dev/null)" || exit 0
      [[ "$elapsed" =~ ^[0-9]+(\.[0-9]+)?$ ]] || exit 0
      printf '%s\t%s\n' "$elapsed" "$file" >> "$results"
    ) &
    pids+=("$!")
  done
  for pid in "${pids[@]}"; do
    wait "$pid" || true
  done
}

configure_mirror() {
  if ! $DO_MIRROR; then
    warn "Skipping mirror selection (--no-mirror)"
    return
  fi

  if $DRY_RUN; then
    echo "Would benchmark Termux mirrors and pin the fastest under $PREFIX_DIR/etc/termux/chosen_mirrors"
    return
  fi

  if ! command -v curl >/dev/null 2>&1; then
    warn "curl not found; skipping mirror benchmark"
    return
  fi

  if [[ ! -d "$PREFIX_DIR/etc/apt" ]]; then
    warn "Termux apt config not found under $PREFIX_DIR/etc/apt; skipping mirror benchmark"
    return
  fi

  info "Benchmarking Termux package mirrors ..."
  local tmp
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-mirror.XXXXXX")" || {
    warn "could not create temp dir; skipping mirror benchmark"
    return
  }

  local candidates=()
  collect_mirror_candidates candidates "$tmp/fallback"
  if (( ${#candidates[@]} == 0 )); then
    rm -rf "$tmp"
    warn "no mirror definitions found; keeping current mirror"
    return
  fi

  local need_root=false need_x11=false
  if termux_has_repo root; then need_root=true; fi
  if termux_has_repo x11; then need_x11=true; fi

  local entries=() f info main root x11 weight
  for f in "${candidates[@]}"; do
    info="$(mirror_info "$f")" || continue
    IFS=$'\t' read -r main root x11 weight <<< "$info"
    [[ "$main" =~ ^https?://[^[:space:]]+$ ]] || continue
    if $need_root && [[ -z "$root" ]]; then
      continue
    fi
    if $need_x11 && [[ -z "$x11" ]]; then
      continue
    fi
    entries+=("$main"$'\t'"$f")
  done

  if (( ${#entries[@]} == 0 )); then
    rm -rf "$tmp"
    warn "no usable mirror definitions found; keeping current mirror"
    return
  fi

  local results="$tmp/results"
  : > "$results"
  local batch=() count=0 entry
  for entry in "${entries[@]}"; do
    batch+=("$entry")
    count=$((count + 1))
    if (( count >= 12 )); then
      run_mirror_batch "$results" "${batch[@]}"
      batch=()
      count=0
    fi
  done
  if (( count > 0 )); then
    run_mirror_batch "$results" "${batch[@]}"
  fi

  local best_line best_time best_file
  best_line="$(sort -n -k1,1 "$results" 2>/dev/null | head -n1 || true)"
  if [[ -z "$best_line" ]]; then
    rm -rf "$tmp"
    warn "no reachable Termux mirror found; keeping current configuration"
    return
  fi
  best_time="${best_line%%$'\t'*}"
  best_file="${best_line#*$'\t'}"

  if [[ "$best_file" == "$tmp"/* ]]; then
    local persisted="$PREFIX_DIR/etc/termux/dotfiles-selected-mirror"
    mkdir -p "$(dirname "$persisted")"
    cp "$best_file" "$persisted"
    best_file="$persisted"
  fi
  rm -rf "$tmp"

  local best_main best_root best_x11 best_host
  info="$(mirror_info "$best_file")" || {
    warn "failed to read selected mirror definition"
    return
  }
  IFS=$'\t' read -r best_main best_root best_x11 weight <<< "$info"
  best_host="${best_main#*://}"
  best_host="${best_host%%/*}"

  local chosen="$PREFIX_DIR/etc/termux/chosen_mirrors"
  if [[ -L "$chosen" && "$(readlink "$chosen")" == "$best_file" ]]; then
    ok "fastest mirror already pinned: $best_host (${best_time}s)"
  else
    mkdir -p "$(dirname "$chosen")"
    if [[ -e "$chosen" && ! -L "$chosen" ]]; then
      rotate_backup "$chosen"
      warn "backed up existing chosen_mirrors"
    fi
    ln -sfn "$best_file" "$chosen"
    ok "pinned fastest mirror: $best_host (${best_time}s)"
  fi

  apply_mirror_sources "$best_main" "$best_root" "$best_x11"
}

install_packages() {
  if ! $DO_PKGS; then
    warn "Skipping packages (--no-packages)"
    return
  fi

  if $DRY_RUN; then
    echo "Would benchmark Termux mirrors and pin the fastest"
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

  info "Configuring Termux package mirror ..."
  configure_mirror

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

  if [[ -f "$dst" && ! -L "$dst" ]] && [[ "$(cat "$dst")" == "$(cat "$src")" ]]; then
    ok "git host config up to date"
    return
  fi

  if $DRY_RUN; then
    echo "Would copy: $src -> $dst"
    return
  fi

  mkdir -p "$CONFIG_HOME/git"
  if [[ -e "$dst" && ! -L "$dst" ]]; then
    rotate_backup "$dst"
    warn "backed up existing git host config to host.gitconfig.bak"
  elif [[ -L "$dst" ]]; then
    rm -f "$dst"
  fi
  cp "$src" "$dst"
  ok "wrote git host config"
}

link_termux_file() {
  local name="$1"
  local src="$DOTFILES/.config/termux/$name"
  local dst="$TERMUX_RUNTIME_DIR/$name"

  if [[ ! -f "$src" ]]; then
    warn "missing $src; skipping ~/.termux/$name"
    return
  fi

  if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
    ok "~/.termux/$name already linked"
    return
  fi

  if $DRY_RUN; then
    echo "Would link: $dst -> $src"
    return
  fi

  mkdir -p "$TERMUX_RUNTIME_DIR"

  if [[ -e "$dst" && ! -L "$dst" ]]; then
    rotate_backup "$dst"
    warn "backed up existing ~/.termux/$name to $name.bak"
  fi

  ln -sfn "$src" "$dst"
  ok "linked ~/.termux/$name"
}

sha256_file() {
  sha256sum "$1" | cut -d' ' -f1
}

install_nerd_font() {
  if ! $DO_FONT; then
    warn "Skipping Nerd Font (--no-font)"
    return
  fi

  local font="$TERMUX_RUNTIME_DIR/font.ttf"
  local marker="$TERMUX_RUNTIME_DIR/.dotfiles-font.sha256"

  if $DRY_RUN; then
    echo "Would download: $NERD_FONT_ARCHIVE_URL"
    echo "Would verify sha256 and install: $NERD_FONT_MEMBER -> $font"
    return
  fi

  if [[ -f "$font" && -f "$marker" ]] &&
     [[ "$(cat "$marker")" == "$NERD_FONT_SHA256" ]] &&
     [[ "$(sha256_file "$font")" == "$NERD_FONT_SHA256" ]]; then
    ok "GohuFont 11 Nerd Font Mono already installed"
    return
  fi

  local missing=()
  for cmd in curl sha256sum unzip; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done
  if (( ${#missing[@]} > 0 )); then
    warn "missing command(s): ${missing[*]}; skipping Nerd Font install"
    return
  fi

  local tmp
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-nerd-font.XXXXXX")"

  info "Downloading GohuFont 11 Nerd Font Mono ($NERD_FONT_VERSION) ..."
  if ! curl -fsSL --retry 3 --connect-timeout 15 \
      -o "$tmp/$NERD_FONT_ARCHIVE" "$NERD_FONT_ARCHIVE_URL"; then
    rm -rf "$tmp"
    warn "Nerd Font download failed; skipping font install"
    return
  fi

  if [[ "$(sha256_file "$tmp/$NERD_FONT_ARCHIVE")" != "$NERD_FONT_ARCHIVE_SHA256" ]]; then
    rm -rf "$tmp"
    warn "checksum mismatch for $NERD_FONT_ARCHIVE; refusing to install font"
    return
  fi

  if ! unzip -p "$tmp/$NERD_FONT_ARCHIVE" "$NERD_FONT_MEMBER" > "$tmp/font.ttf" ||
     [[ ! -s "$tmp/font.ttf" ]]; then
    rm -rf "$tmp"
    warn "could not extract $NERD_FONT_MEMBER from $NERD_FONT_ARCHIVE"
    return
  fi

  if [[ "$(sha256_file "$tmp/font.ttf")" != "$NERD_FONT_SHA256" ]]; then
    rm -rf "$tmp"
    warn "checksum mismatch for $NERD_FONT_MEMBER; refusing to install font"
    return
  fi

  mkdir -p "$TERMUX_RUNTIME_DIR"
  if [[ -e "$font" && ! -L "$font" ]]; then
    rotate_backup "$font"
    warn "backed up existing ~/.termux/font.ttf to font.ttf.bak"
  fi

  mv "$tmp/font.ttf" "$font"
  rm -rf "$tmp"
  printf '%s\n' "$NERD_FONT_SHA256" > "$marker"
  ok "installed GohuFont 11 Nerd Font Mono -> ~/.termux/font.ttf"
}

link_termux_boot_script() {
  local name="start-sshd"
  local src="$DOTFILES/.config/termux/boot/$name"
  local boot_dir="$TERMUX_RUNTIME_DIR/boot"
  local dst="$boot_dir/$name"

  if [[ ! -f "$src" ]]; then
    warn "missing $src; skipping ~/.termux/boot/$name"
    return
  fi

  if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
    ok "~/.termux/boot/$name already linked"
    return
  fi

  if $DRY_RUN; then
    echo "Would link: $dst -> $src"
    return
  fi

  mkdir -p "$boot_dir"

  if [[ -e "$dst" && ! -L "$dst" ]]; then
    rotate_backup "$dst"
    warn "backed up existing ~/.termux/boot/$name to $name.bak"
  fi

  ln -sfn "$src" "$dst"
  ok "linked ~/.termux/boot/$name"
}

install_termux_styling() {
  link_termux_file colors.properties
  link_termux_file termux.properties
  install_nerd_font
}

install_termux_ssh_boot() {
  link_termux_boot_script
}

enable_sshd_service() {
  local svdir="$PREFIX_DIR/var/service"

  if [[ ! -d "$svdir/sshd" ]]; then
    warn "sshd runit service not found at $svdir/sshd; skipping service setup"
    return
  fi

  if $DRY_RUN; then
    echo "Would enable sshd via termux-services (sv-enable sshd)"
    return
  fi

  if ! command -v sv-enable >/dev/null 2>&1; then
    warn "termux-services not found; sshd service will start after restarting Termux"
    return
  fi

  export SVDIR="$svdir"
  export LOGDIR="$PREFIX_DIR/var/log"

  local daemon_pid="$PREFIX_DIR/var/run/service-daemon.pid"
  if [[ ! -r "$daemon_pid" ]] ||
     ! kill -0 "$(cat "$daemon_pid" 2>/dev/null || true)" 2>/dev/null; then
    if command -v service-daemon >/dev/null 2>&1; then
      service-daemon start >/dev/null 2>&1 || true
    fi
  fi

  local i enabled=false
  for i in 1 2 3 4 5; do
    if sv-enable sshd >/dev/null 2>&1; then
      enabled=true
      break
    fi
    sleep 0.2
  done

  if $enabled; then
    ok "enabled sshd service (termux-services)"
  else
    rm -f "$svdir/sshd/down"
    warn "removed $svdir/sshd/down; run 'sv-enable sshd' after restarting Termux"
  fi
}

maybe_backup() {
  if ! $DO_BACKUP; then
    return
  fi

  if $DRY_RUN; then
    echo "Would create a dotfiles backup snapshot via backup.sh"
    return
  fi

  local script="$DOTFILES/backup.sh"
  if [[ ! -x "$script" ]]; then
    warn "backup.sh not found or not executable: $script"
    return
  fi

  info "Creating pre-install backup snapshot ..."
  if "$script"; then
    ok "pre-install backup complete"
  else
    warn "backup failed; continuing without a snapshot"
  fi
}

reload_termux_settings() {
  if $DRY_RUN; then
    echo "Would run: termux-reload-settings"
    return
  fi

  if command -v termux-reload-settings >/dev/null 2>&1; then
    if termux-reload-settings; then
      ok "reloaded Termux terminal settings"
    else
      warn "termux-reload-settings failed; restart Termux to apply styling"
    fi
  else
    warn "termux-reload-settings not found; restart Termux to apply styling"
  fi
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

CHECK_PASS=0
CHECK_WARN=0
CHECK_FAIL=0

check_pass() { ok "$*"; CHECK_PASS=$((CHECK_PASS + 1)); }
check_warn() { warn "$*"; CHECK_WARN=$((CHECK_WARN + 1)); }
check_fail() { err "$*"; CHECK_FAIL=$((CHECK_FAIL + 1)); }

check_link() {
  local label="$1" src="$2" dst="$3"

  if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
    check_pass "$label"
  elif [[ -L "$dst" ]]; then
    check_fail "$label points to $(readlink "$dst") (expected $src; run ./install.sh)"
  elif [[ -e "$dst" ]]; then
    check_fail "$label is not linked: $dst exists (run ./install.sh)"
  else
    check_fail "$label missing: $dst (run ./install.sh)"
  fi
}

check_git_host() {
  local src="$DOTFILES/.config/git/hosts/termux.gitconfig"
  local dst="$CONFIG_HOME/git/host.gitconfig"

  if [[ ! -f "$src" ]]; then
    check_fail "missing $src"
  elif [[ -f "$dst" && ! -L "$dst" ]] && [[ "$(cat "$dst")" == "$(cat "$src")" ]]; then
    check_pass "git host config matches repo source"
  elif [[ -f "$dst" && ! -L "$dst" ]]; then
    check_warn "git host config differs from repo source (local override; ./install.sh replaces it with a backup)"
  elif [[ -e "$dst" || -L "$dst" ]]; then
    check_fail "git host config is not a regular file: $dst (run ./install.sh)"
  else
    check_fail "git host config missing: $dst (run ./install.sh)"
  fi
}

check_font() {
  local font="$TERMUX_RUNTIME_DIR/font.ttf"
  local marker="$TERMUX_RUNTIME_DIR/.dotfiles-font.sha256"

  if [[ ! -f "$font" ]]; then
    check_fail "Nerd Font not installed: $font (run ./install.sh)"
    return
  fi
  if [[ ! -f "$marker" ]]; then
    check_fail "Nerd Font marker missing: $marker (run ./install.sh)"
    return
  fi
  if ! command -v sha256sum >/dev/null 2>&1; then
    check_fail "sha256sum not found; cannot verify Nerd Font"
    return
  fi

  local expected actual
  expected="$(cat "$marker")"
  actual="$(sha256_file "$font")"
  if [[ "$expected" == "$NERD_FONT_SHA256" && "$actual" == "$NERD_FONT_SHA256" ]]; then
    check_pass "Nerd Font installed and verified (GohuFont 11 Nerd Font Mono)"
  else
    check_fail "Nerd Font checksum mismatch (run ./install.sh to reinstall)"
  fi
}

CHECK_COMMANDS=(
  zsh tmux nvim fzf fd rg bat eza zoxide atuin delta
  git curl wget unzip tar gzip xz sha256sum timeout
  ssh sshd mosh sv sv-enable node npm python clang make lua-language-server
  termux-clipboard-set termux-clipboard-get termux-battery-status
  termux-open termux-open-url termux-wake-lock
)

check_commands() {
  local missing=() cmd
  for cmd in "${CHECK_COMMANDS[@]}"; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done

  if (( ${#missing[@]} == 0 )); then
    check_pass "required commands present"
  else
    check_fail "missing command(s): ${missing[*]} (run ./install.sh)"
  fi
}

check_zsh_plugins() {
  local plugins_dir="$CONFIG_HOME/zsh/plugins"
  local repos=(
    zsh-autosuggestions
    zsh-completions
    fast-syntax-highlighting
    fzf-tab
  )
  local missing=() repo

  for repo in "${repos[@]}"; do
    [[ -d "$plugins_dir/$repo/.git" ]] || missing+=("$repo")
  done

  if (( ${#missing[@]} == 0 )); then
    check_pass "zsh plugins installed"
  else
    check_fail "missing zsh plugin(s): ${missing[*]} (run ./install.sh)"
  fi
}

check_mirror() {
  local chosen="$PREFIX_DIR/etc/termux/chosen_mirrors"
  local url target

  url="$(current_main_mirror_url || true)"
  if [[ -z "$url" ]]; then
    check_warn "no main package mirror configured (run ./install.sh or termux-change-repo)"
  elif ! command -v curl >/dev/null 2>&1; then
    check_warn "curl not found; cannot verify package mirror: $url"
  elif curl -fsSIL --max-time 5 --connect-timeout 3 \
      "$url/dists/stable/Release" >/dev/null 2>&1; then
    check_pass "package mirror reachable: $url"
  else
    check_warn "package mirror did not respond: $url (run ./install.sh to pick the fastest reachable mirror)"
  fi

  if [[ -L "$chosen" ]]; then
    target="$(readlink -f "$chosen" 2>/dev/null || readlink "$chosen")"
    if [[ -f "$target" ]]; then
      check_pass "package mirror pinned: $(basename "$target")"
    elif [[ -d "$target" ]]; then
      check_pass "package mirror group selected: $(basename "$target")"
    else
      check_warn "chosen_mirrors points to a missing target: $(readlink "$chosen")"
    fi
  elif [[ -d "$chosen" ]]; then
    check_pass "package mirror group selected: $(basename "$chosen")"
  else
    check_warn "no package mirror pinned in $chosen (pkg auto-selects; run ./install.sh to benchmark)"
  fi
}

check_termux_api_app() {
  if ! command -v termux-battery-status >/dev/null 2>&1 || ! command -v timeout >/dev/null 2>&1; then
    check_warn "cannot probe Termux:API app (termux-api or coreutils missing)"
  elif timeout 1 termux-battery-status >/dev/null 2>&1; then
    check_pass "Termux:API app responds (clipboard, battery, open helpers enabled)"
  else
    check_warn "Termux:API app not installed or not responding; install the add-on APK for clipboard/battery helpers"
  fi
}

check_nvim_plugins() {
  local lazy="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy"

  if [[ -d "$lazy/lazy.nvim" ]]; then
    check_pass "Neovim plugin manager installed (LazyVim bootstrapped)"
  else
    check_warn "Neovim plugins not bootstrapped yet; run nvim once with network"
  fi
}

check_default_shell() {
  local login_shell="${SHELL:-}"
  local termux_shell=""

  if [[ -L "$HOME/.termux/shell" ]]; then
    termux_shell="$(readlink "$HOME/.termux/shell" || true)"
  fi

  if [[ "$login_shell" == *zsh || "$termux_shell" == *zsh ]]; then
    check_pass "default shell is zsh"
  else
    check_warn "default shell is not confirmed to be zsh (run: chsh -s zsh)"
  fi
}

check_sshd() {
  if ! command -v sshd >/dev/null 2>&1; then
    check_fail "sshd not installed (run ./install.sh)"
    return
  fi

  if [[ -r /proc/net/tcp ]]; then
    # Listening sockets are state 0A; port 8022 is 1F56 in /proc/net/tcp.
    if awk 'FNR > 1 && $4 == "0A" { split($2, a, ":"); if (toupper(a[2]) == "1F56") found = 1 } END { exit !found }' \
        /proc/net/tcp 2>/dev/null; then
      check_pass "sshd is listening on port 8022"
    else
      check_warn "sshd is not listening on port 8022 (run: sshd)"
    fi
    return
  fi

  # Newer Android releases may hide /proc/net/tcp; probe the loopback port.
  if command -v timeout >/dev/null 2>&1 &&
     timeout 1 bash -c 'exec 3<>/dev/tcp/127.0.0.1/8022' >/dev/null 2>&1; then
    check_pass "sshd is listening on port 8022"
  else
    check_warn "sshd is not listening on port 8022 (run: sv up sshd or sshd)"
  fi
}

check_sshd_service() {
  local svdir="$PREFIX_DIR/var/service"

  if ! command -v sv-enable >/dev/null 2>&1 || [[ ! -d "$svdir/sshd" ]]; then
    check_warn "termux-services sshd service not installed (run ./install.sh)"
    return
  fi

  if [[ -e "$svdir/sshd/down" ]]; then
    check_warn "sshd service is disabled (run: sv-enable sshd)"
    return
  fi

  local sv_status=""
  if command -v sv >/dev/null 2>&1; then
    sv_status="$(sv status sshd 2>/dev/null || true)"
  fi

  if [[ "$sv_status" == run:* ]]; then
    check_pass "sshd runit service is running"
  else
    check_warn "sshd service is enabled but not running (run: sv up sshd)"
  fi
}

run_checks() {
  info "Checking Termux dotfiles state (read-only) ..."

  check_link "~/.zshenv linked" "$DOTFILES/.zshenv" "$HOME/.zshenv"
  local name
  for name in zsh tmux git nvim opencode; do
    check_link "~/.config/$name linked" "$DOTFILES/.config/$name" "$CONFIG_HOME/$name"
  done
  check_link "~/.termux/colors.properties linked" \
    "$DOTFILES/.config/termux/colors.properties" "$TERMUX_RUNTIME_DIR/colors.properties"
  check_link "~/.termux/termux.properties linked" \
    "$DOTFILES/.config/termux/termux.properties" "$TERMUX_RUNTIME_DIR/termux.properties"
  check_link "~/.termux/boot/start-sshd linked" \
    "$DOTFILES/.config/termux/boot/start-sshd" "$TERMUX_RUNTIME_DIR/boot/start-sshd"

  check_git_host
  check_font
  check_commands
  check_mirror
  check_zsh_plugins
  check_termux_api_app
  check_nvim_plugins
  check_default_shell
  check_sshd
  check_sshd_service

  echo
  printf '  %d passed, %d warning(s), %d failure(s)\n' \
    "$CHECK_PASS" "$CHECK_WARN" "$CHECK_FAIL"
  (( CHECK_FAIL == 0 ))
}

if $DO_CHECK; then
  if run_checks; then
    exit 0
  else
    exit 1
  fi
fi

if $MIRROR_ONLY; then
  info "Selecting the fastest Termux package mirror ..."
  configure_mirror
  exit 0
fi

info "Deploying Termux dotfiles from $DOTFILES"
maybe_backup
install_packages

info "Deploying config links ..."
link_dir zsh
link_dir tmux
link_dir git
link_dir nvim
link_dir opencode
link_root_file .zshenv
deploy_git_host

info "Deploying Termux terminal styling ..."
install_termux_styling

info "Deploying Termux SSH boot script and service ..."
install_termux_ssh_boot
enable_sshd_service

info "Installing zsh plugins ..."
install_zsh_plugins

info "Configuring shell ..."
set_default_shell
reload_termux_settings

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
     No Termux:Styling app is needed: install.sh manages the Nerd Font,
     colors, and termux.properties directly in ~/.termux.
  3. To connect to the tablet from Arch: install the Termux:Boot app
     (same source as Termux) and launch it once. The installed boot script
     starts termux-services and sshd (port 8022) with termux-wake-lock after
     reboot. Check with `sv status sshd`; see README for key setup.
  4. Run `nvim` once to bootstrap LazyVim (needs network the first time).
  5. Project files belong in ~/ (e.g. ~/projects), not /sdcard.
EOF
fi
