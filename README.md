# Personal dotfiles

Portable Bash/Zsh setup extracted from my original macOS `~/.zshrc`. The bootstrap installs the CLI dependencies, keeps machine-specific paths out of Git, and adds a small managed block to the selected shell RC file.

## What it installs

- **Homebrew** on macOS or Linux (when missing)
- `bat`, `eza`, `fd`, `fzf`, `git`, `jq`, `ripgrep`, `starship`, `tree`, and `zoxide`
- `libpq`, Terraform, and `kubectl` for aliases and development work
- `xclip` and `wl-clipboard` on Linux
- Hack Nerd Font on macOS (for prompt/eza icons)
- Pinned `fzf-git.sh`
- Zsh when it is selected but not already available
- NVM plus the current Node.js LTS, and stable Rust via rustup

Everything above is installed only when it is missing. The installer never upgrades, reconfigures, or removes a tool you already have.

## Install

```bash
git clone <your-git-url> ~/dev/gen/dotfiles
cd ~/dev/gen/dotfiles

# Default: configure ~/.bashrc
./install.sh

# Or configure ~/.zshrc
./install.sh zshrc
```

Accepted target names are `bash`, `bashrc`, `zsh`, and `zshrc`. The default is always `bashrc` when no target is supplied.

Useful controls:

```bash
./install.sh zshrc --skip-packages
./install.sh bashrc --skip-toolchains
./install.sh bashrc --skip-plugins
./install.sh --help
```

The script is idempotent: it rewrites only its marked block, so running it repeatedly leaves the RC file byte-identical. The repository is linked at `${XDG_CONFIG_HOME:-~/.config}/dotfiles`, so the RC block does not depend on the clone path. If something already occupies that path, it is moved aside to `dotfiles.backup.<timestamp>` rather than replaced.

> Homebrew's first installation can request administrator access for platform prerequisites. Automatic package installation supports macOS and Linux; on another Unix, install dependencies yourself and run with `--skip-packages`.

## Machine-local configuration

Hard-coded paths from the original machine (username, LM Studio, Google Cloud SDK, Android SDK, Java, OpenCode, and vLLM environments) are guarded or derived from `$HOME`. Put secrets, work settings, or one-machine-only values in:

```text
~/.config/dotfiles.local.sh
```

The installer creates that untracked file if it does not exist, and never touches it again.

## Uninstall

```bash
# Clean up ~/.bashrc
./uninstall.sh

# Clean up ~/.zshrc instead
./uninstall.sh zshrc
```

Teardown is deliberately narrow. It does two things:

1. Removes the managed block from the RC file. Everything else in that file is kept, including edits you made after installing. If the installer created the RC file and the block was all it held, the file is removed.
2. Removes the `~/.config/dotfiles` link, once no configured shell still uses it.

It leaves everything else alone: Homebrew and its packages, NVM, Node, Rust, `fzf-git.sh`, and `dotfiles.local.sh`. Those are shared system tools rather than dotfiles, and something else on your machine probably depends on them by now. Remove them yourself if you want them gone:

```bash
brew uninstall bat eza fd fzf jq ripgrep starship tree zoxide   # pick from Brewfile
rm -rf ~/.nvm ~/.local/share/fzf-git.sh
rustup self uninstall
```

(Do not reach for `brew bundle cleanup` here — it removes everything *not* listed in the Brewfile, which is the opposite of what you want.)

An earlier version of this repo tried to reverse those installs automatically, tracking checksums and package journals to decide what was safe to delete. It roughly tripled the size of the scripts and still could not answer the question reliably, so it is gone.

## Layout

```text
.
├── Brewfile
├── config/starship.toml
├── lib.sh
├── install.sh
├── uninstall.sh
├── shell/
│   ├── bash.sh
│   ├── common.sh
│   └── zsh.sh
└── tests/install_test.sh
```

- `lib.sh`: block markers and the RC-editing helpers shared by both scripts
- `common.sh`: aliases, PATH setup, portable clipboard helper, fzf theme/previews, and guarded optional SDK paths
- `bash.sh` / `zsh.sh`: native fzf completion, fzf-git, gcloud completion, Starship, and zoxide initialization
- `dotfiles.local.sh`: private per-machine extension point, intentionally outside the repository

### Clipboard helper

The old `xclip`-only alias is now portable:

```bash
cpc notes.txt
printf 'hello' | cpc
```

It chooses `pbcopy`, `wl-copy`, or `xclip` in that order.

## Verify

Tests use temporary home directories and never install packages or alter your real shell files:

```bash
./tests/install_test.sh
```

CI runs the same suite on Ubuntu and macOS.

## Original setup cleanup

The original `~/.zshrc` worked on one Mac but included absolute user-home paths, unguarded command initialization, an X11-only clipboard alias, macOS-only Java discovery, and Zsh-only fzf setup. This repository separates shared and shell-specific logic, checks optional tools before loading them, and preserves a local override file rather than committing machine-specific state.
