#!/usr/bin/env bash
set -Eeuo pipefail

REPO_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=lib.sh
. "$REPO_DIR/lib.sh"

TARGET_SHELL="bash"

usage() {
  cat <<'USAGE'
Usage: ./uninstall.sh [bashrc|zshrc]

Targets (default: bashrc):
  bashrc, bash   Remove the managed block from ~/.bashrc
  zshrc, zsh     Remove the managed block from ~/.zshrc

Options:
  -h, --help     Show this help

Teardown removes the managed RC block and the ~/.config/dotfiles link, and
keeps everything else. Packages, NVM/Node, Rust, fzf-git.sh, and
dotfiles.local.sh are left in place; remove them yourself if you want them
gone. Anything you added to the RC file outside the managed block is kept.
USAGE
}

for arg in "$@"; do
  case "$arg" in
    -h|--help) usage; exit 0 ;;
    *)
      resolve_target "$arg" || {
        printf 'Unknown argument: %s\n\n' "$arg" >&2
        usage >&2
        exit 2
      }
      ;;
  esac
done

# True when the shell we are not tearing down still has the managed block.
other_shell_configured() {
  case "$TARGET_SHELL" in
    bash) other="zsh" ;;
    *) other="bash" ;;
  esac
  has_block "$(rc_file "$other")"
}

remove_block() {
  rc=$(rc_file "$TARGET_SHELL")

  if [ ! -e "$rc" ]; then
    warn "$rc does not exist; nothing to clean up there"
    return 0
  fi
  if ! has_block "$rc"; then
    warn "No managed block found in $rc; leaving it untouched"
    return 0
  fi

  body=$(strip_block "$rc")
  if [ -n "$body" ]; then
    write_rc "$rc" "$body
"
    log "Removed the managed block from $rc"
  elif [ -e "$STATE_DIR/rc-$TARGET_SHELL.created" ]; then
    rm -f "$rc"
    log "Removed $rc, which this installer created"
  else
    write_rc "$rc" ""
    log "Emptied $rc, which held only the managed block"
  fi
}

remove_link() {
  config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
  [ -r "$STATE_DIR/config-home" ] && IFS= read -r config_home < "$STATE_DIR/config-home"
  link="$config_home/dotfiles"

  if [ -L "$link" ] && [ "$(readlink "$link")" = "$REPO_DIR" ]; then
    rm "$link"
    log "Removed $link"
  elif [ -e "$link" ] || [ -L "$link" ]; then
    warn "$link was not created by this clone; leaving it untouched"
  fi

  local_config="$config_home/dotfiles.local.sh"
  [ -e "$local_config" ] && log "Kept your machine-local settings at $local_config"

  rmdir "$config_home" 2>/dev/null || true
}

remove_block
rm -f "$STATE_DIR/rc-$TARGET_SHELL.created"

if other_shell_configured; then
  log "The other shell is still configured; keeping the shared dotfiles link"
else
  remove_link
  rm -f "$STATE_DIR/config-home"
  rmdir "$STATE_DIR" 2>/dev/null || true
fi

log "Uninstall complete. Packages, toolchains, and fzf-git.sh were left installed."
