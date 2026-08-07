#!/usr/bin/env bash
set -Eeuo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PASS=0
HOMES=()

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
pass() { PASS=$((PASS + 1)); printf 'ok %d - %s\n' "$PASS" "$*"; }

# new_home NAME -> path to a fresh sandbox home, cleaned up on exit.
new_home() {
  local dir
  dir=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-$1.XXXXXX")
  HOMES+=("$dir")
  printf '%s\n' "$dir"
}
cleanup() { [ "${#HOMES[@]}" -eq 0 ] || rm -rf "${HOMES[@]}"; }
trap cleanup EXIT

# sandbox HOME CMD... -> run CMD with a self-contained environment.
# XDG_* must be dropped rather than inherited: a caller that exports
# XDG_CONFIG_HOME (some CI runners do) would otherwise send the installer
# outside the sandbox and into the real home directory.
sandbox() { env -u XDG_CONFIG_HOME -u XDG_STATE_HOME HOME="$1" "${@:2}"; }

# Installs never touch packages; individual tests opt into toolchains/plugins.
install_sh() { sandbox "$1" "$ROOT/install.sh" "${@:2}" --skip-packages >/dev/null; }
uninstall_sh() { sandbox "$1" "$ROOT/uninstall.sh" "${@:2}" >/dev/null; }

count_markers() { grep -Fxc '# >>> personal dotfiles >>>' "$1" || true; }

# --- static checks ---------------------------------------------------------

bash -n "$ROOT/install.sh" "$ROOT/uninstall.sh" "$ROOT/lib.sh" \
  "$ROOT/shell/common.sh" "$ROOT/shell/bash.sh"
zsh -n "$ROOT/shell/common.sh" "$ROOT/shell/zsh.sh"
pass "shell files parse in Bash and Zsh"

if grep -R '/Users/harsh' "$ROOT" --exclude-dir=.git --exclude='install_test.sh' >/dev/null; then
  fail "repository contains a hard-coded source-machine home path"
fi
pass "no source-machine absolute paths are committed"

# --- install / uninstall round trip ----------------------------------------

home=$(new_home bash)
printf '# original bash config\nexport ORIGINAL_VALUE=1\n' > "$home/.bashrc"
cp "$home/.bashrc" "$home/original.bashrc"
install_sh "$home" --skip-toolchains --skip-plugins
[ -L "$home/.config/dotfiles" ] || fail "repository link was not created"
grep -F 'shell/bash.sh' "$home/.bashrc" >/dev/null || fail "RC block was not written"
sandbox "$home" bash --noprofile --norc -c '. "$HOME/.bashrc"; alias e >/dev/null; type cpc >/dev/null'
pass "default Bash install is functional"

install_sh "$home" bashrc --skip-toolchains --skip-plugins
install_sh "$home" bashrc --skip-toolchains --skip-plugins
[ "$(count_markers "$home/.bashrc")" = 1 ] || fail "repeat installs duplicated the managed block"
before=$(wc -l < "$home/.bashrc")
install_sh "$home" bashrc --skip-toolchains --skip-plugins
[ "$(wc -l < "$home/.bashrc")" = "$before" ] || fail "repeat installs changed the RC line count"
pass "repeat installs are byte-stable, with no blank-line drift"

uninstall_sh "$home"
cmp -s "$home/.bashrc" "$home/original.bashrc" || fail "Bash RC was not restored byte-for-byte"
[ ! -e "$home/.config/dotfiles" ] || fail "dotfiles link remains after uninstall"
[ ! -e "$home/.local/state/dotfiles" ] || fail "state directory remains after uninstall"
pass "uninstall restores the pre-install RC byte-for-byte"

# --- Zsh -------------------------------------------------------------------

home=$(new_home zsh)
install_sh "$home" zshrc --skip-toolchains --skip-plugins
grep -F 'shell/zsh.sh' "$home/.zshrc" >/dev/null || fail "Zsh RC block was not written"
sandbox "$home" zsh -f -c '. "$HOME/.zshrc"; alias e >/dev/null; type cpc >/dev/null'
uninstall_sh "$home" zshrc
[ ! -e "$home/.zshrc" ] || fail "installer-created Zsh RC remains after uninstall"
pass "Zsh install works and its created RC file is removed again"

# --- user edits are the point of block-based teardown ----------------------

home=$(new_home edits)
printf 'export BEFORE=1\n' > "$home/.bashrc"
install_sh "$home" --skip-toolchains --skip-plugins
printf 'export AFTER=1\n' >> "$home/.bashrc"
uninstall_sh "$home"
grep -Fx 'export BEFORE=1' "$home/.bashrc" >/dev/null || fail "pre-install RC content was lost"
grep -Fx 'export AFTER=1' "$home/.bashrc" >/dev/null || fail "post-install user edits were lost"
grep -F 'personal dotfiles' "$home/.bashrc" >/dev/null && fail "managed block survived uninstall"
pass "uninstall keeps user edits made after install"

# --- RC files that are symlinks --------------------------------------------

home=$(new_home symlink)
printf 'linked rc\n' > "$home/original-rc"
ln -s original-rc "$home/.bashrc"
install_sh "$home" --skip-toolchains --skip-plugins
[ -L "$home/.bashrc" ] || fail "install replaced an RC symlink with a regular file"
grep -F 'shell/bash.sh' "$home/original-rc" >/dev/null || fail "install did not write through the RC symlink"
uninstall_sh "$home"
[ -L "$home/.bashrc" ] || fail "uninstall replaced an RC symlink with a regular file"
[ "$(readlink "$home/.bashrc")" = original-rc ] || fail "RC symlink target changed"
[ "$(cat "$home/original-rc")" = 'linked rc' ] || fail "symlink target content was not restored"
pass "symlinked RC files are written through and stay symlinks"

home=$(new_home dangling)
ln -s missing-target "$home/.bashrc"
if install_sh "$home" --skip-toolchains --skip-plugins 2>/dev/null; then
  fail "install succeeded against a broken RC symlink"
fi
[ ! -e "$home/missing-target" ] || fail "install created the target of a broken RC symlink"
pass "a broken RC symlink fails the install instead of being followed"

# --- the managed link ------------------------------------------------------

home=$(new_home occupied-link)
mkdir -p "$home/.config/dotfiles"
printf 'pre-existing\n' > "$home/.config/dotfiles/keep-me"
install_sh "$home" --skip-toolchains --skip-plugins
[ -L "$home/.config/dotfiles" ] || fail "link was not created over the existing path"
backup=$(find "$home/.config" -maxdepth 1 -name 'dotfiles.backup.*' | head -1)
[ -n "$backup" ] || fail "pre-existing directory was not backed up"
[ -f "$backup/keep-me" ] || fail "pre-existing directory contents were lost"
pass "an occupied link path is moved aside, never deleted"

home=$(new_home foreign-link)
install_sh "$home" --skip-toolchains --skip-plugins
rm "$home/.config/dotfiles"
mkdir "$home/.config/dotfiles"
printf 'replacement\n' > "$home/.config/dotfiles/replacement"
uninstall_sh "$home"
[ -f "$home/.config/dotfiles/replacement" ] || fail "uninstall removed a path it did not create"
pass "uninstall leaves an unmanaged path at the link location alone"

home=$(new_home xdg)
sandbox "$home" env "XDG_CONFIG_HOME=$home/custom" "$ROOT/install.sh" \
  --skip-packages --skip-toolchains --skip-plugins >/dev/null
[ -L "$home/custom/dotfiles" ] || fail "custom XDG config link was not installed"
uninstall_sh "$home"
[ ! -e "$home/custom/dotfiles" ] || fail "uninstall recomputed XDG_CONFIG_HOME instead of using install-time state"
pass "uninstall uses the install-time XDG config path"

home=$(new_home occupied-xdg)
printf 'occupied\n' > "$home/config-path"
if sandbox "$home" env "XDG_CONFIG_HOME=$home/config-path" "$ROOT/install.sh" \
    --skip-packages --skip-toolchains --skip-plugins >/dev/null 2>&1; then
  fail "install succeeded with XDG_CONFIG_HOME occupied by a file"
fi
pass "install fails cleanly when the config home is not a directory"

# --- two shells share one link ---------------------------------------------

home=$(new_home multi)
install_sh "$home" bashrc --skip-toolchains --skip-plugins
install_sh "$home" zshrc --skip-toolchains --skip-plugins
uninstall_sh "$home" bashrc
[ -L "$home/.config/dotfiles" ] || fail "shared link was removed while Zsh remained configured"
uninstall_sh "$home" zshrc
[ ! -e "$home/.config/dotfiles" ] || fail "shared link remains after both shells were uninstalled"
pass "the shared link survives until every configured shell is uninstalled"

# --- existing tools are never touched --------------------------------------

home=$(new_home toolchains)
mkdir -p "$home/.nvm" "$home/.cargo" "$home/.local/share/fzf-git.sh" "$home/bin"
printf 'nvm() { : > "$HOME/nvm-invoked"; }\n' > "$home/.nvm/nvm.sh"
printf 'cargo data\n' > "$home/.cargo/user-data"
printf 'plugin data\n' > "$home/.local/share/fzf-git.sh/user-data"
printf '#!/bin/sh\n: > "$HOME/curl-invoked"; exit 1\n' > "$home/bin/curl"
chmod +x "$home/bin/curl"
sandbox "$home" env "PATH=$home/bin:/usr/bin:/bin" "$ROOT/install.sh" --skip-packages >/dev/null
[ ! -e "$home/nvm-invoked" ] || fail "installer ran a pre-existing NVM"
[ ! -e "$home/curl-invoked" ] || fail "installer attempted a Rust install over existing Rust data"
[ -f "$home/.cargo/user-data" ] || fail "installer touched a pre-existing Cargo directory"
[ -f "$home/.local/share/fzf-git.sh/user-data" ] || fail "installer touched a pre-existing plugin directory"
uninstall_sh "$home"
[ -f "$home/.nvm/nvm.sh" ] || fail "uninstall removed NVM"
[ -f "$home/.cargo/user-data" ] || fail "uninstall removed Rust data"
[ -f "$home/.local/share/fzf-git.sh/user-data" ] || fail "uninstall removed the plugin directory"
[ -f "$home/.config/dotfiles.local.sh" ] || fail "uninstall removed machine-local settings"
pass "existing tools and local settings survive both install and uninstall"

# --- argument handling -----------------------------------------------------

home=$(new_home args)
if install_sh "$home" fish --skip-toolchains --skip-plugins 2>/dev/null; then
  fail "invalid target unexpectedly succeeded"
fi
pass "invalid targets fail cleanly"

home=$(new_home empty)
uninstall_sh "$home" 2>/dev/null
pass "uninstall on an unconfigured home is a clean no-op"

printf '1..%d\n' "$PASS"
