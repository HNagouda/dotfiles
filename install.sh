#!/usr/bin/env bash
set -Eeuo pipefail

REPO_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=lib.sh
. "$REPO_DIR/lib.sh"

TARGET_SHELL="bash"
SKIP_PACKAGES=${DOTFILES_SKIP_PACKAGES:-0}
SKIP_TOOLCHAINS=${DOTFILES_SKIP_TOOLCHAINS:-0}
SKIP_PLUGINS=${DOTFILES_SKIP_PLUGINS:-0}

FZF_GIT_REF='79e10cc'
NVM_VERSION='v0.40.3'

usage() {
  cat <<'USAGE'
Usage: ./install.sh [bashrc|zshrc] [options]

Targets (default: bashrc):
  bashrc, bash   Configure ~/.bashrc
  zshrc, zsh     Configure ~/.zshrc

Options:
  --skip-packages    Do not install Homebrew or Brewfile packages
  --skip-toolchains  Do not install NVM/Node or rustup/Rust
  --skip-plugins     Do not install fzf-git.sh
  -h, --help         Show this help

Environment equivalents: DOTFILES_SKIP_PACKAGES=1,
DOTFILES_SKIP_TOOLCHAINS=1, DOTFILES_SKIP_PLUGINS=1.

Packages and toolchains are installed only when missing, and are never
modified or removed. See ./uninstall.sh for what teardown covers.
USAGE
}

for arg in "$@"; do
  case "$arg" in
    --skip-packages) SKIP_PACKAGES=1 ;;
    --skip-toolchains) SKIP_TOOLCHAINS=1 ;;
    --skip-plugins) SKIP_PLUGINS=1 ;;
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

ensure_brew() {
  have brew && return 0

  case "$(uname -s)" in
    Darwin|Linux) ;;
    *) die "Automatic package installation supports macOS and Linux only. Re-run with --skip-packages." ;;
  esac
  have curl || die "curl is required to bootstrap Homebrew."

  log "Installing Homebrew"
  NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

  for candidate in /opt/homebrew/bin/brew /home/linuxbrew/.linuxbrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$candidate" ]; then
      eval "$("$candidate" shellenv)"
      break
    fi
  done
  have brew || die "Homebrew was installed but is not available on PATH."
}

install_packages() {
  [ "$SKIP_PACKAGES" = 1 ] && { log "Skipping packages"; return; }
  ensure_brew

  log "Installing command-line packages from Brewfile"
  brew bundle --file "$REPO_DIR/Brewfile"

  if [ "$TARGET_SHELL" = zsh ] && ! have zsh; then
    log "Installing the selected Zsh shell"
    brew install zsh
  fi

  if [ "$(uname -s)" = Darwin ] && ! brew list --cask font-hack-nerd-font >/dev/null 2>&1; then
    log "Installing a Nerd Font for eza and Starship icons"
    brew install --cask font-hack-nerd-font
  fi
}

install_plugins() {
  [ "$SKIP_PLUGINS" = 1 ] && { log "Skipping shell plugins"; return; }
  have git || { warn "git is unavailable; skipping fzf-git.sh"; return; }

  plugin_dir="$HOME/.local/share/fzf-git.sh"
  if [ -e "$plugin_dir" ]; then
    log "Keeping the existing fzf-git.sh checkout unchanged"
    return
  fi

  log "Installing fzf-git.sh"
  mkdir -p "$HOME/.local/share"
  git clone --quiet https://github.com/junegunn/fzf-git.sh.git "$plugin_dir"
  git -C "$plugin_dir" checkout --quiet "$FZF_GIT_REF" || { rm -rf "$plugin_dir"; return 1; }
}

install_toolchains() {
  [ "$SKIP_TOOLCHAINS" = 1 ] && { log "Skipping language toolchains"; return; }

  if [ -e "$HOME/.nvm" ]; then
    log "Keeping the existing NVM and Node.js setup unchanged"
  elif ! have git; then
    warn "git is unavailable; skipping NVM"
  else
    log "Installing NVM $NVM_VERSION"
    git clone --quiet --branch "$NVM_VERSION" --depth 1 https://github.com/nvm-sh/nvm.git "$HOME/.nvm"
    # shellcheck disable=SC1091
    . "$HOME/.nvm/nvm.sh"
    log "Installing the latest Node.js LTS through NVM"
    nvm install --lts
    nvm alias default 'lts/*'
  fi

  if have rustup || [ -e "$HOME/.cargo" ] || [ -e "$HOME/.rustup" ]; then
    log "Keeping the existing Rust setup unchanged"
  else
    log "Installing the stable Rust toolchain with rustup"
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile default
  fi
}

# Link the clone to a fixed path so the RC block does not depend on where the
# repository lives.
link_repo() {
  config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
  link="$config_home/dotfiles"
  mkdir -p "$config_home"

  if [ -L "$link" ] && [ "$(readlink "$link")" = "$REPO_DIR" ]; then
    :
  else
    if [ -e "$link" ] || [ -L "$link" ]; then
      backup="$link.backup.$(date +%Y%m%d%H%M%S)"
      mv "$link" "$backup"
      warn "Moved the existing $link aside to $backup"
    fi
    ln -s "$REPO_DIR" "$link"
  fi

  mkdir -p "$STATE_DIR"
  printf '%s\n' "$config_home" > "$STATE_DIR/config-home"
}

configure_shell() {
  rc=$(rc_file "$TARGET_SHELL")

  if [ -L "$rc" ] && [ ! -e "$rc" ]; then
    die "$rc is a broken symlink. Fix or remove it, then re-run."
  fi

  mkdir -p "$STATE_DIR"
  if [ ! -e "$rc" ]; then
    : > "$rc"
    : > "$STATE_DIR/rc-$TARGET_SHELL.created"
  fi

  # Rebuild the file without the managed block, then append a fresh one. The
  # $(...) capture also trims trailing blank lines, so repeat installs do not
  # accumulate whitespace.
  body=$(strip_block "$rc")
  block=$(
    printf '%s\n' "$BLOCK_START"
    printf 'export DOTFILES_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles"\n'
    printf '[ -r "$DOTFILES_DIR/shell/%s.sh" ] && . "$DOTFILES_DIR/shell/%s.sh"\n' "$TARGET_SHELL" "$TARGET_SHELL"
    printf '%s\n' "$BLOCK_END"
  )
  if [ -n "$body" ]; then
    write_rc "$rc" "$body

$block
"
  else
    write_rc "$rc" "$block
"
  fi

  log "Configured $rc"
}

create_local_config() {
  local_config="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles.local.sh"
  if [ -e "$local_config" ] || [ -L "$local_config" ]; then
    return 0
  fi

  cat > "$local_config" <<'LOCAL'
# Machine-local shell settings. This file is sourced when present and is not tracked.
# Examples:
# export WORKSPACE="$HOME/dev"
# export PATH="$HOME/a-machine-specific-tool/bin:$PATH"
LOCAL
  log "Created $local_config for machine-specific settings"
}

install_packages
install_plugins
install_toolchains
link_repo
configure_shell
create_local_config

log "Done. Start a new $TARGET_SHELL session or run: source ~/.${TARGET_SHELL}rc"
