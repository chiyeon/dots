#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTS_HOME="$SCRIPT_DIR/home"
HOSTS_DIR="$SCRIPT_DIR/hosts"
# remembers the host between runs, outside the repo
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/dots"
HOST_FILE="$STATE_DIR/host"

# ---------------------------------------------------------------------------
# Options
# ---------------------------------------------------------------------------
MODE=""          # "" | "skip" | "overwrite"
DRY_RUN=false
TARGET_FILES=()  # specific files to sync (relative to home/)
HOST=""          # optional host under hosts/, layered over home/
FAILS=0          # files that could not be linked
NO_HOST=false    # --no-host: common files only, and forget the saved host
PRUNE=false      # --prune: remove stale links even without a host switch

# ---------------------------------------------------------------------------
# Output
# ---------------------------------------------------------------------------
STATUS_WIDTH=10

log() {
    local status="$1"
    local path="$2"
    local reason="${3:-}"
    if [[ -n "$reason" ]]; then
        printf "  %-${STATUS_WIDTH}s %s  (%s)\n" "$status" "$path" "$reason"
    else
        printf "  %-${STATUS_WIDTH}s %s\n" "$status" "$path"
    fi
}

err() {
    echo "error: $*" >&2
    exit 1
}

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
# Source roots in order; later roots override earlier ones per file
ROOTS=()

rel_path() {
    local src="$1" root
    for root in "${ROOTS[@]}"; do
        if [[ "$src" == "$root"/* ]]; then
            echo "${src#"$root"/}"
            return
        fi
    done
}

get_target() {
    echo "$HOME/$(rel_path "$1")"
}

# Path of a home-relative file in the highest-priority root that has it
resolve_file() {
    local rel="$1" i
    for (( i=${#ROOTS[@]}-1; i>=0; i-- )); do
        if [[ -e "${ROOTS[i]}/$rel" || -L "${ROOTS[i]}/$rel" ]]; then
            echo "${ROOTS[i]}/$rel"
            return
        fi
    done
}

# Home-relative paths of the files and symlinks under the given roots,
# sorted and unique
list_rel_paths() {
    local root f
    for root in "$@"; do
        [[ -d "$root" ]] || continue
        find "$root" \( -type f -o -type l \) -print | while IFS= read -r f; do
            echo "${f#"$root"/}"
        done
    done | LC_ALL=C sort -u
}

display_path() {
    echo "${1/#$HOME/\~}"
}

is_correct_symlink() {
    local target="$1" src="$2"
    [[ -L "$target" && "$(readlink "$target")" == "$src" ]]
}

# True if the path is a symlink pointing somewhere inside this repo
is_repo_link() {
    [[ -L "$1" && "$(readlink "$1")" == "$SCRIPT_DIR"/* ]]
}

next_backup_path() {
    local target="$1"
    local bak="${target}.bak"
    if [[ ! -e "$bak" ]]; then
        echo "$bak"
        return
    fi
    local i=1
    while [[ -e "${bak}.${i}" ]]; do
        (( i++ ))
    done
    echo "${bak}.${i}"
}

# Each returns non-zero on failure so the caller can report it.
# -n: replace a symlink to a directory instead of creating a link inside it
do_link() {
    local src="$1" target="$2"
    $DRY_RUN && return 0
    mkdir -p "$(dirname "$target")" && ln -sfn "$src" "$target"
}

do_backup() {
    local target="$1" dest="$2"
    $DRY_RUN && return 0
    mv "$target" "$dest"
}

do_remove() {
    local target="$1"
    $DRY_RUN && return 0
    rm -f "$target"
}

fail() {
    log "FAILED" "$1" "$2"
    FAILS=$((FAILS + 1))
}

# ---------------------------------------------------------------------------
# Sync a single file
# ---------------------------------------------------------------------------
sync_file() {
    local src="$1"
    local target
    target="$(get_target "$src")"
    local disp
    disp="$(display_path "$target")"
    local dry_prefix=""
    $DRY_RUN && dry_prefix="[dry] "

    # Already the correct symlink — nothing to do
    if is_correct_symlink "$target" "$src"; then
        log "ok" "$disp" "already linked"
        return
    fi

    # A link into this repo, just to another copy (home/ vs a host):
    # relink it, there is nothing of the user's to back up
    if is_repo_link "$target"; then
        do_link "$src" "$target" || { fail "$disp" "could not relink"; return; }
        log "linked" "$disp" "${dry_prefix}relinked"
        return
    fi

    # Target exists (regular file, dir, or wrong symlink)
    if [[ -e "$target" || -L "$target" ]]; then
        case "$MODE" in
            skip)
                log "skipped" "$disp" "${dry_prefix}file exists"
                return
                ;;
            overwrite)
                do_remove "$target" && do_link "$src" "$target" \
                    || { fail "$disp" "could not replace existing"; return; }
                log "linked" "$disp" "${dry_prefix}overwrote existing"
                ;;
            *)
                # Default: backup if content differs, else just replace
                if diff -q "$src" "$target" &>/dev/null; then
                    do_remove "$target" && do_link "$src" "$target" \
                        || { fail "$disp" "could not replace identical file"; return; }
                    log "linked" "$disp" "${dry_prefix}replaced identical file"
                else
                    local bak
                    bak="$(next_backup_path "$target")"
                    # never link over a file whose backup failed
                    do_backup "$target" "$bak" \
                        || { fail "$disp" "backup failed, left untouched"; return; }
                    do_link "$src" "$target" \
                        || { fail "$disp" "backed up to $(basename "$bak") but link failed"; return; }
                    log "linked" "$disp" "${dry_prefix}backed up to $(basename "$bak")"
                fi
                ;;
        esac
        return
    fi

    # Target does not exist — fresh link
    do_link "$src" "$target" || { fail "$disp" "could not create link"; return; }
    log "linked" "$disp" "${dry_prefix}new"
}

# ---------------------------------------------------------------------------
# Remove links into the repo that the current roots don't provide (files
# from another host, or ones deleted from the repo that some root still
# had), plus .bak copies that are themselves only links into the repo.
# Anything that isn't a link into this repo is left alone.
# ---------------------------------------------------------------------------
prune_stale() {
    local all_roots=("$DOTS_HOME") d rel t b
    for d in "$HOSTS_DIR"/*/home; do
        [[ -d "$d" ]] && all_roots+=("$d")
    done
    local dry_prefix=""
    $DRY_RUN && dry_prefix="[dry] "

    # paths some root has, minus the ones the current roots provide
    while IFS= read -r rel; do
        t="$HOME/$rel"
        if is_repo_link "$t"; then
            do_remove "$t" || { fail "$(display_path "$t")" "could not remove stale link"; continue; }
            log "removed" "$(display_path "$t")" "${dry_prefix}not used by this host"
        fi
    done < <(LC_ALL=C comm -23 <(list_rel_paths "${all_roots[@]}") <(list_rel_paths "${ROOTS[@]}"))

    # .bak copies that are only links into the repo
    while IFS= read -r rel; do
        for b in "$HOME/$rel".bak "$HOME/$rel".bak.*; do
            if is_repo_link "$b"; then
                do_remove "$b" || { fail "$(display_path "$b")" "could not remove"; continue; }
                log "removed" "$(display_path "$b")" "${dry_prefix}backup was only a repo link"
            fi
        done
    done < <(list_rel_paths "${all_roots[@]}")
}

# ---------------------------------------------------------------------------
# Argument parsing
# ---------------------------------------------------------------------------
usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS] [HOST]

Sync dotfiles from the repo's home/ directory to \$HOME via symlinks.
With HOST, hosts/HOST/home/ is synced too, overriding files from home/.
Available hosts: $(ls "$HOSTS_DIR" 2>/dev/null | tr '\n' ' ')

The host is remembered in $(display_path "$HOST_FILE"), so later runs
need no argument. Without a saved host, one named like \$(hostname -s)
is used if it exists. When the host changes, links into this repo that
the new host doesn't use (and .bak copies that are only links into the
repo) are removed.

Options:
  -s, --skip-existing   Skip files that already exist (mutually exclusive with -o)
  -o, --overwrite       Overwrite existing files without backup (mutually exclusive with -s)
  -f, --files PATHS...  Only sync specific files (paths relative to home/)
  -H, --host NAME       Same as giving HOST; can come after --files
      --no-host         Common files only, and forget the saved host
  -p, --prune           Remove stale links into the repo even if the host didn't change
  -n, --dry-run         Show what would be done without making changes
  -h, --help            Show this help

Examples:
  $(basename "$0")
  $(basename "$0") drpepper-t14s
  $(basename "$0") --skip-existing
  $(basename "$0") --overwrite --dry-run
  $(basename "$0") --files .zshrc .config/nvim/init.lua
EOF
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -s|--skip-existing)
                [[ "$MODE" == "overwrite" ]] && err "-s and -o are mutually exclusive"
                MODE="skip"
                shift
                ;;
            -o|--overwrite)
                [[ "$MODE" == "skip" ]] && err "-s and -o are mutually exclusive"
                MODE="overwrite"
                shift
                ;;
            -f|--files)
                shift
                [[ $# -eq 0 ]] && err "--files requires at least one path argument"
                while [[ $# -gt 0 && "$1" != -* ]]; do
                    TARGET_FILES+=("$1")
                    shift
                done
                ;;
            -H|--host)
                [[ $# -lt 2 ]] && err "--host requires a name"
                [[ -n "$HOST" && "$HOST" != "$2" ]] && err "only one host allowed (got '$HOST' and '$2')"
                HOST="$2"
                shift 2
                ;;
            --no-host)
                NO_HOST=true
                shift
                ;;
            -p|--prune)
                PRUNE=true
                shift
                ;;
            -n|--dry-run)
                DRY_RUN=true
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            -*)
                err "unknown option: $1"
                ;;
            *)
                [[ -n "$HOST" ]] && err "only one host allowed (got '$HOST' and '$1')"
                HOST="$1"
                shift
                ;;
        esac
    done
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
    parse_args "$@"

    [[ ! -d "$DOTS_HOME" ]] && err "home/ directory not found at $DOTS_HOME"
    $NO_HOST && [[ -n "$HOST" ]] && err "--no-host and a host can't be combined"
    ROOTS=("$DOTS_HOME")

    # Pick the host: argument, else saved, else one named like this machine
    local saved_host="" have_saved=false explicit=false
    if [[ -f "$HOST_FILE" ]]; then
        have_saved=true
        saved_host="$(cat "$HOST_FILE")"
    fi
    if [[ -n "$HOST" ]] || $NO_HOST; then
        explicit=true
    elif $have_saved; then
        HOST="$saved_host"
        if [[ -n "$HOST" && ! -d "$HOSTS_DIR/$HOST/home" ]]; then
            echo "warning: saved host '$HOST' is no longer in hosts/, using common files only" >&2
            HOST=""
        fi
    else
        local this_host
        this_host="$(hostname -s 2>/dev/null || hostname)"
        [[ -n "$this_host" && -d "$HOSTS_DIR/$this_host/home" ]] && HOST="$this_host"
    fi

    if [[ -n "$HOST" ]]; then
        [[ -d "$HOSTS_DIR/$HOST/home" ]] \
            || err "no host '$HOST' in hosts/ (available: $(ls "$HOSTS_DIR" 2>/dev/null | tr '\n' ' '))"
        ROOTS+=("$HOSTS_DIR/$HOST/home")
    fi

    local files=()

    if [[ ${#TARGET_FILES[@]} -gt 0 ]]; then
        for f in "${TARGET_FILES[@]}"; do
            local src
            src="$(resolve_file "$f")"
            [[ -z "$src" ]] && err "'$f' not found in repo"
            files+=("$src")
        done
    else
        # Every home-relative path in any root, each resolved to the
        # highest-priority root that has it (no associative arrays, so
        # this runs on macOS's bash 3.2)
        local rel
        while IFS= read -r rel; do
            files+=("$(resolve_file "$rel")")
        done < <(list_rel_paths "${ROOTS[@]}")
    fi

    if [[ ${#files[@]} -eq 0 ]]; then
        echo "No files found in $DOTS_HOME"
        exit 0
    fi

    # Clean up after a host switch, an explicit host (first run), or --prune.
    # Never when the host was only guessed as none, so a missing state file
    # can't strip a host's links.
    local cleanup=false
    if [[ ${#TARGET_FILES[@]} -eq 0 ]]; then
        if $PRUNE || $explicit || { $have_saved && [[ "$saved_host" != "$HOST" ]]; }; then
            cleanup=true
        fi
    fi

    local header="Syncing dotfiles -> \$HOME"
    [[ -n "$HOST" ]] && header="$header  (host: $HOST)"
    $DRY_RUN && header="$header  [dry run]"
    echo "$header"
    echo ""

    for f in "${files[@]}"; do
        sync_file "$f"
    done

    $cleanup && prune_stale

    # Remember the host for next time (not for partial or dry runs)
    if [[ ${#TARGET_FILES[@]} -eq 0 ]] && ! $DRY_RUN && (( FAILS == 0 )); then
        if ! $have_saved || [[ "$saved_host" != "$HOST" ]]; then
            mkdir -p "$STATE_DIR" && printf '%s\n' "$HOST" > "$HOST_FILE" \
                || echo "warning: could not save host to $(display_path "$HOST_FILE")" >&2
        fi
    fi

    echo ""
    if (( FAILS > 0 )); then
        echo "Done with $FAILS failure(s)." >&2
        exit 1
    fi
    echo "Done."
}

main "$@"
