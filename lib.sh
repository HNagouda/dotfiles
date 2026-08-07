# Shared helpers for install.sh and uninstall.sh.
# Both scripts must agree on the block markers and on how the block is removed,
# so that logic lives here rather than being duplicated.

BLOCK_START='# >>> personal dotfiles >>>'
BLOCK_END='# <<< personal dotfiles <<<'

STATE_DIR=${DOTFILES_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles}

log() { printf '[dotfiles] %s\n' "$*"; }
warn() { printf '[dotfiles] WARNING: %s\n' "$*" >&2; }
die() { printf '[dotfiles] ERROR: %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

# rc_file bash|zsh -> path of the RC file that target uses.
rc_file() {
  case "$1" in
    zsh) printf '%s\n' "$HOME/.zshrc" ;;
    *) printf '%s\n' "$HOME/.bashrc" ;;
  esac
}

# has_block FILE -> true when FILE contains the managed block.
has_block() {
  [ -f "$1" ] && grep -Fxq "$BLOCK_START" "$1"
}

# strip_block FILE -> FILE's contents with the managed block removed.
# Callers capture this with $(...), which also trims trailing blank lines.
strip_block() {
  [ -f "$1" ] || return 0
  awk -v start="$BLOCK_START" -v end="$BLOCK_END" '
    $0 == start { skip = 1; next }
    $0 == end   { skip = 0; next }
    !skip       { print }
  ' "$1"
}

# write_rc FILE CONTENT
# Truncates and rewrites through any symlink so a symlinked RC file stays a
# symlink and keeps its original mode and owner.
write_rc() {
  printf '%s' "$2" > "$1"
}

# resolve_target ARG -> sets TARGET_SHELL, or returns 1 when ARG is not a target.
resolve_target() {
  case "$1" in
    bash|bashrc) TARGET_SHELL="bash" ;;
    zsh|zshrc) TARGET_SHELL="zsh" ;;
    *) return 1 ;;
  esac
}
