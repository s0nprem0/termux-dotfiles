# Termux package mirror helpers: `mirror [status|auto|group <name>|help]`.
# The actual benchmarking lives in install.sh --mirror-only so install,
# update, and interactive use share one implementation.

_mirror_installer() {
  local repo="${DOTFILES:-}"
  if [[ -z "$repo" || ! -x "$repo/install.sh" ]]; then
    local zdot="${ZDOTDIR:A}"
    repo="${zdot:h:h}"
  fi
  print -r -- "$repo/install.sh"
}

_mirror_chosen_path() {
  print -r -- "${PREFIX:-/data/data/com.termux/files/usr}/etc/termux/chosen_mirrors"
}

_mirror_source_url() {
  local prefix="${PREFIX:-/data/data/com.termux/files/usr}"
  local apt_dir="$prefix/etc/apt"
  if [[ -f "$apt_dir/sources.list.d/main.sources" ]]; then
    awk '/^[[:space:]]*URIs:[[:space:]]+/ { print $2; exit }' \
      "$apt_dir/sources.list.d/main.sources"
  elif [[ -f "$apt_dir/sources.list" ]]; then
    awk '/^[[:space:]]*deb[[:space:]]+https?:\/\// { print $2; exit }' \
      "$apt_dir/sources.list"
  fi
}

_mirror_pinned_path() {
  local chosen="$(_mirror_chosen_path)"
  if [[ -L "$chosen" ]]; then
    local target
    target="$(readlink "$chosen")"
    [[ "$target" == /* ]] || target="${chosen:h}/$target"
    print -r -- "$target"
  elif [[ -e "$chosen" ]]; then
    print -r -- "$chosen"
  fi
}

_mirror_status() {
  local url pinned line
  url="$(_mirror_source_url)"
  if [[ -n "$url" ]]; then
    if (( $+commands[curl] )); then
      local seconds
      if seconds="$(curl -fsSL --max-time 5 --connect-timeout 3 -o /dev/null \
          -w '%{time_total}' "${url%/}/dists/stable/Release" 2>/dev/null)"; then
        print -r -- "Source mirror: $url (${seconds}s)"
      else
        print -r -- "Source mirror: $url (unreachable)"
      fi
    else
      print -r -- "Source mirror: $url (curl not installed)"
    fi
  else
    print -r -- "Source mirror: not configured"
  fi

  pinned="$(_mirror_pinned_path)"
  if [[ -z "$pinned" ]]; then
    print -r -- "Pinned: none (pkg rotates across all reachable mirrors)"
  elif [[ -d "$pinned" ]]; then
    print -r -- "Pinned: mirror group ${pinned:t} ($pinned)"
  elif [[ -f "$pinned" ]]; then
    local main=""
    main="$(
      unset MAIN ROOT X11 WEIGHT
      source "$pinned" >/dev/null 2>&1 || exit 0
      print -r -- "${MAIN:-}"
    )"
    line="${main:-${pinned:t}}"
    print -r -- "Pinned: single mirror $line ($pinned)"
  else
    print -r -- "Pinned: missing target ($pinned)"
  fi
}

_mirror_usage() {
  print -r -- "Usage: mirror [status|auto|group [name]|help]"
  print -r -- ""
  print -r -- "  status   Show source mirror, latency, and pinned mirror/group"
  print -r -- "  auto     Benchmark mirrors and pin the fastest reachable one"
  print -r -- "  group    Switch to a rotating mirror group (default: all)"
  print -r -- "           groups: all asia chinese_mainland europe north_america"
  print -r -- "                   oceania russia south_america"
}

mirror() {
  if (( $+functions[is_termux] )) && ! is_termux; then
    print -u2 "mirror: this helper only works inside Termux"
    return 1
  fi

  local cmd="${1:-status}"
  case "$cmd" in
    status)
      _mirror_status
      ;;
    auto|select)
      local installer
      installer="$(_mirror_installer)"
      if [[ ! -x "$installer" ]]; then
        print -u2 "mirror: installer not found or not executable: $installer"
        return 1
      fi
      "$installer" --mirror-only
      ;;
    group)
      local group="${2:-all}"
      local prefix="${PREFIX:-/data/data/com.termux/files/usr}"
      local base="$prefix/etc/termux"
      local chosen="$base/chosen_mirrors"

      if [[ ! -d "$base" ]]; then
        print -u2 "mirror: $base not found (is this Termux?)"
        return 1
      fi

      case "$group" in
        all)
          if [[ -L "$chosen" ]]; then
            rm -f "$chosen"
          elif [[ -e "$chosen" ]]; then
            mv "$chosen" "$chosen.bak"
          fi
          print -r -- "Switched to all mirrors; pkg will rotate across reachable mirrors."
          ;;
        asia|chinese_mainland|europe|north_america|oceania|russia|south_america)
          local target="$base/mirrors/$group"
          if [[ ! -d "$target" ]]; then
            print -u2 "mirror: group directory not found: $target"
            return 1
          fi
          mkdir -p "$base"
          if [[ -L "$chosen" ]]; then
            rm -f "$chosen"
          elif [[ -e "$chosen" ]]; then
            mv "$chosen" "$chosen.bak"
          fi
          if ! ln -sfn "$target" "$chosen"; then
            print -u2 "mirror: could not link $chosen -> $target"
            return 1
          fi
          print -r -- "Switched to mirror group: $group"
          ;;
        *)
          print -u2 "mirror: unknown group '$group'"
          _mirror_usage >&2
          return 2
          ;;
      esac
      print -r -- "Run 'pkg --check-mirror update' or 'pkg update' to refresh package lists."
      ;;
    help|-h|--help)
      _mirror_usage
      ;;
    *)
      print -u2 "mirror: unknown command '$cmd'"
      _mirror_usage >&2
      return 2
      ;;
  esac
}
