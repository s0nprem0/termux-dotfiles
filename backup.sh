#!/usr/bin/env bash
# Snapshot and restore Termux dotfiles state: ~/.config, ~/.termux, ~/.zshenv.
# Optionally archive $PREFIX with termux-backup (--full).
set -euo pipefail

DOTFILES="${DOTFILES:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/termux-dotfiles/backups"
BACKUP_PATHS=(.config .termux .zshenv)
KEEP=5

DRY_RUN=false
FULL=false
MODE=create
ARCHIVE=""
OUTPUT=""

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m  ok\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m  warn\033[0m %s\n' "$*"; }
err()  { printf '\033[1;31m  error\033[0m %s\n' "$*" >&2; }

usage() {
  cat <<'EOF'
Usage: ./backup.sh [options]

Archive ~/.config, ~/.termux, and ~/.zshenv into
$XDG_STATE_HOME/termux-dotfiles/backups (default ~/.local/state/...).

Modes (default: create a snapshot):
  --list                List available backups
  --restore [ARCHIVE]   Restore latest (or named) dotfiles backup; saves the
                        current state to a safety snapshot first
  --full                Also run termux-backup for $PREFIX (create mode only)

Options:
  --output FILE         Write snapshot to FILE instead of the state dir
  --keep N              Keep the newest N snapshots (default: 5)
  --dry-run             Show what would happen without changing anything
  -h, --help            Show this help
EOF
}

while (( $# > 0 )); do
  case "$1" in
    --dry-run)    DRY_RUN=true; shift ;;
    --full)       FULL=true; shift ;;
    --list)       MODE=list; shift ;;
    --restore)
      MODE=restore
      shift
      if (( $# > 0 )) && [[ "$1" != -* ]]; then
        ARCHIVE="$1"
        shift
      fi
      ;;
    --restore=*)
      MODE=restore
      ARCHIVE="${1#*=}"
      shift
      ;;
    --output)
      if (( $# < 2 )) || [[ -z "$2" ]]; then
        err "--output requires a file path"
        exit 2
      fi
      OUTPUT="$2"
      shift 2
      ;;
    --keep)
      if (( $# < 2 )) || [[ ! "$2" =~ ^[0-9]+$ ]] || (( $2 < 1 )); then
        err "--keep requires a positive integer"
        exit 2
      fi
      KEEP="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      err "Unknown option: $1 (try --help)"
      exit 2
      ;;
  esac
done

default_archive_path() {
  local stamp dest n=1
  stamp="$(date +%Y%m%d-%H%M%S)"
  dest="$STATE_DIR/termux-dotfiles-$stamp.tar.gz"
  while [[ -e "$dest" ]]; do
    dest="$STATE_DIR/termux-dotfiles-${stamp}_${n}.tar.gz"
    n=$((n + 1))
  done
  printf '%s' "$dest"
}

prefix_archive_path() {
  local stamp dest n=1
  stamp="$(date +%Y%m%d-%H%M%S)"
  dest="$STATE_DIR/termux-prefix-$stamp.tar.gz"
  while [[ -e "$dest" ]]; do
    dest="$STATE_DIR/termux-prefix-${stamp}_${n}.tar.gz"
    n=$((n + 1))
  done
  printf '%s' "$dest"
}

create_archive() {
  local dest="$1"
  local -a existing=()

  local p
  for p in "${BACKUP_PATHS[@]}"; do
    if [[ -e "$HOME/$p" || -L "$HOME/$p" ]]; then
      existing+=("$p")
    fi
  done

  if (( ${#existing[@]} == 0 )); then
    warn "nothing to back up in $HOME (${BACKUP_PATHS[*]})"
    return 0
  fi

  if $DRY_RUN; then
    echo "Would create backup: $dest"
    printf '  including: %s\n' "${existing[*]}"
    return 0
  fi

  mkdir -p "$(dirname "$dest")"
  local tmp
  tmp="$(mktemp "${TMPDIR:-/tmp}/dotfiles-backup.XXXXXX")"

  if ! tar -czf "$tmp" -C "$HOME" "${existing[@]}"; then
    rm -f "$tmp"
    err "tar failed while creating backup"
    return 1
  fi
  if ! tar -tzf "$tmp" >/dev/null 2>&1; then
    rm -f "$tmp"
    err "backup verification failed"
    return 1
  fi

  mv "$tmp" "$dest"
  ok "backup created: $dest ($(du -h "$dest" | cut -f1))"
}

create_prefix_backup() {
  if ! $FULL; then
    return 0
  fi

  if ! command -v termux-backup >/dev/null 2>&1; then
    warn "termux-backup not found; skipping \$PREFIX backup"
    return 0
  fi

  local dest
  dest="$(prefix_archive_path)"

  if $DRY_RUN; then
    echo "Would run: termux-backup $dest"
    return 0
  fi

  mkdir -p "$STATE_DIR"
  info "Backing up \$PREFIX with termux-backup ..."
  if termux-backup "$dest"; then
    ok "prefix backup created: $dest ($(du -h "$dest" | cut -f1))"
  else
    warn "termux-backup failed; dotfiles snapshot is still available"
  fi
}

prune_backups() {
  local pattern prefix
  local -a archives=() sorted=()

  for prefix in termux-dotfiles termux-prefix; do
    shopt -s nullglob
    archives=("$STATE_DIR/$prefix-"*.tar.gz)
    shopt -u nullglob
    if (( ${#archives[@]} <= KEEP )); then
      continue
    fi

    sorted=()
    local f
    while IFS= read -r f; do
      sorted+=("$f")
    done < <(printf '%s\n' "${archives[@]}" | LC_ALL=C sort)

    local remove_count=$(( ${#archives[@]} - KEEP ))
    local i
    for (( i = 0; i < remove_count; i++ )); do
      if $DRY_RUN; then
        echo "Would prune old backup: ${sorted[i]}"
      else
        rm -f "${sorted[i]}"
      fi
    done
  done
}

list_backups() {
  local -a files=()
  shopt -s nullglob
  files=("$STATE_DIR"/termux-dotfiles-*.tar.gz "$STATE_DIR"/termux-prefix-*.tar.gz)
  shopt -u nullglob

  if (( ${#files[@]} == 0 )); then
    echo "No backups in $STATE_DIR"
    return 0
  fi

  echo "Backups in $STATE_DIR:"
  local f
  while IFS= read -r f; do
    printf '  %-40s %s\n' "$(basename "$f")" "$(du -h "$f" | cut -f1)"
  done < <(printf '%s\n' "${files[@]}" | LC_ALL=C sort -r)
}

latest_dotfiles_archive() {
  local -a archives=()
  shopt -s nullglob
  archives=("$STATE_DIR"/termux-dotfiles-*.tar.gz)
  shopt -u nullglob
  if (( ${#archives[@]} == 0 )); then
    return 1
  fi
  printf '%s\n' "${archives[@]}" | LC_ALL=C sort | tail -n1
}

restore_archive() {
  local archive="${1:-}"

  if [[ -z "$archive" || "$archive" == "latest" ]]; then
    if ! archive="$(latest_dotfiles_archive)"; then
      err "no dotfiles backup found in $STATE_DIR"
      return 1
    fi
  elif [[ ! -f "$archive" && -f "$STATE_DIR/$archive" ]]; then
    archive="$STATE_DIR/$archive"
  fi

  if [[ ! -f "$archive" ]]; then
    err "backup not found: $archive"
    return 1
  fi

  local listing
  if ! listing="$(tar -tzf "$archive" 2>/dev/null)"; then
    err "invalid or unreadable archive: $archive"
    return 1
  fi

  if grep -Eq '(^/|(^|/)\.\.(/|$))' <<< "$listing"; then
    err "refusing to restore archive with unsafe paths: $archive"
    return 1
  fi

  local -a restore_paths=() tops=()
  mapfile -t tops < <(printf '%s\n' "$listing" | awk -F/ 'NF { print $1 }' | sort -u)
  local top
  for top in "${tops[@]}"; do
    case "$top" in
      .config|.termux|.zshenv) restore_paths+=("$top") ;;
      "") ;;
      *) warn "ignoring unexpected archive path: $top" ;;
    esac
  done

  if (( ${#restore_paths[@]} == 0 )); then
    err "archive contains no managed dotfiles paths: $archive"
    return 1
  fi

  if $DRY_RUN; then
    echo "Would create a safety snapshot of current state, then restore: $archive"
    printf '  paths: %s\n' "${restore_paths[*]}"
    return 0
  fi

  info "Creating safety backup of current state ..."
  local safety
  safety="$(default_archive_path)"
  create_archive "$safety" || return 1

  local staging
  staging="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-restore.XXXXXX")"
  if ! tar -xzf "$archive" -C "$staging" -- "${restore_paths[@]}"; then
    rm -rf "$staging"
    err "failed to extract backup: $archive"
    return 1
  fi

  local p
  for p in "${restore_paths[@]}"; do
    if [[ ! -e "$staging/$p" && ! -L "$staging/$p" ]]; then
      continue
    fi
    rm -rf "${HOME:?}/$p"
    mkdir -p "$(dirname "$HOME/$p")"
    mv "$staging/$p" "$HOME/$p"
    ok "restored $p"
  done
  rm -rf "$staging"

  if [[ -f "$safety" ]]; then
    ok "restored from $archive (previous state saved to $safety)"
  else
    ok "restored from $archive"
  fi
}

case "$MODE" in
  create)
    if [[ -n "$OUTPUT" ]]; then
      if [[ -e "$OUTPUT" ]]; then
        err "refusing to overwrite existing file: $OUTPUT"
        exit 1
      fi
      dest="$OUTPUT"
    else
      dest="$(default_archive_path)"
    fi
    create_archive "$dest"
    create_prefix_backup
    if [[ -z "$OUTPUT" ]]; then
      prune_backups
    fi
    ;;
  list)
    list_backups
    ;;
  restore)
    restore_archive "$ARCHIVE"
    ;;
esac
