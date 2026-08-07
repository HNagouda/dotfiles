# Shared interactive shell configuration for Bash and Zsh.

command_exists() { command -v "$1" >/dev/null 2>&1; }
path_prepend() {
  [ -d "$1" ] || return 0
  case ":$PATH:" in *":$1:"*) ;; *) PATH="$1:$PATH" ;; esac
}
path_append() {
  [ -d "$1" ] || return 0
  case ":$PATH:" in *":$1:"*) ;; *) PATH="$PATH:$1" ;; esac
}

# Homebrew is installed in different locations on Apple Silicon, Intel macOS, and Linux.
if ! command_exists brew; then
  for _brew in /opt/homebrew/bin/brew /home/linuxbrew/.linuxbrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$_brew" ]; then eval "$("$_brew" shellenv)"; break; fi
  done
fi

path_prepend "$HOME/.local/bin"
[ -r "$HOME/.local/bin/env" ] && . "$HOME/.local/bin/env"
export COLORTERM=truecolor
if [ -r "${DOTFILES_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles}/config/starship.toml" ]; then
  export STARSHIP_CONFIG="${DOTFILES_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles}/config/starship.toml"
fi

# Portable aliases. Tool-dependent replacements only activate when the tool exists.
alias e='exit'
command_exists code && alias c='code'
command_exists claude && alias cc='claude --dangerously-skip-permissions'
command_exists bat && alias cat='bat'
alias spy='source .venv/bin/activate'
command_exists eza && alias ls='eza --color=always --long --git --no-filesize --icons=always --no-time --no-user'
command_exists eza && alias fs='eza -la --total-size --sort=size --no-time --no-user --icons=always --color=always'
command_exists terraform && alias tf='terraform'
command_exists cargo && alias ct='cargo test'
command_exists kubectl && alias k='kubectl'

# Copy a file (or stdin) to the native clipboard: cpc file.txt, or command | cpc.
cpc() {
  if [ "$#" -gt 0 ]; then
    [ -r "$1" ] || { printf 'cpc: cannot read %s\n' "$1" >&2; return 1; }
    if command_exists pbcopy; then pbcopy < "$1"
    elif command_exists wl-copy; then wl-copy < "$1"
    elif command_exists xclip; then xclip -selection clipboard < "$1"
    else printf 'cpc: install pbcopy, wl-clipboard, or xclip\n' >&2; return 1
    fi
  else
    if command_exists pbcopy; then pbcopy
    elif command_exists wl-copy; then wl-copy
    elif command_exists xclip; then xclip -selection clipboard
    else printf 'cpc: install pbcopy, wl-clipboard, or xclip\n' >&2; return 1
    fi
  fi
}

# fzf defaults and previews.
if command_exists fd; then
  export FZF_DEFAULT_COMMAND='fd --hidden --strip-cwd-prefix --exclude .git'
  export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
  export FZF_ALT_C_COMMAND='fd --type=d --hidden --strip-cwd-prefix --exclude .git'
  _fzf_compgen_path() { fd --hidden --exclude .git . "$1"; }
  _fzf_compgen_dir() { fd --type=d --hidden --exclude .git . "$1"; }
fi

_fzf_fg='#CBE0F0'
_fzf_bg='#011628'
_fzf_bg_highlight='#143652'
_fzf_purple='#B388FF'
_fzf_blue='#06BCE4'
_fzf_cyan='#2CF9ED'
export FZF_DEFAULT_OPTS="--color=fg:${_fzf_fg},bg:${_fzf_bg},hl:${_fzf_purple},fg+:${_fzf_fg},bg+:${_fzf_bg_highlight},hl+:${_fzf_purple},info:${_fzf_blue},prompt:${_fzf_cyan},pointer:${_fzf_cyan},marker:${_fzf_cyan},spinner:${_fzf_cyan},header:${_fzf_cyan}"
_fzf_preview='if [ -d {} ]; then eza --tree --color=always {} | head -200; else bat -n --color=always --line-range :500 {}; fi'
export FZF_CTRL_T_OPTS="--preview '$_fzf_preview'"
export FZF_ALT_C_OPTS="--preview 'eza --tree --color=always {} | head -200'"
_fzf_comprun() {
  _fzf_command=$1
  shift
  case "$_fzf_command" in
    cd) fzf --preview 'eza --tree --color=always {} | head -200' "$@" ;;
    export|unset) fzf --preview "eval 'echo \${}'" "$@" ;;
    ssh) fzf --preview 'dig {}' "$@" ;;
    *) fzf --preview "$_fzf_preview" "$@" ;;
  esac
}
unset _fzf_fg _fzf_bg _fzf_bg_highlight _fzf_purple _fzf_blue _fzf_cyan

# Optional tools and SDKs are enabled only when their standard locations exist.
export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
[ -s "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
path_append "$HOME/.lmstudio/bin"
path_prepend "$HOME/.opencode/bin"
path_prepend "$HOME/.venv-vllm-metal/bin"

if command_exists brew; then
  _libpq_prefix=$(brew --prefix libpq 2>/dev/null || true)
  [ -n "$_libpq_prefix" ] && path_prepend "$_libpq_prefix/bin"
  unset _libpq_prefix
fi

case "$(uname -s)" in
  Darwin)
    export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
    if [ -x /usr/libexec/java_home ]; then
      _java_home=$(/usr/libexec/java_home -v 17 2>/dev/null || true)
      [ -n "$_java_home" ] && export JAVA_HOME="$_java_home" && path_prepend "$JAVA_HOME/bin"
      unset _java_home
    fi
    ;;
  Linux)
    export ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
    ;;
esac
path_append "$ANDROID_HOME/tools"
path_append "$ANDROID_HOME/tools/bin"
path_append "$ANDROID_HOME/platform-tools"
export PATH

# Keep private, work, and machine-specific values outside Git.
[ -r "${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles.local.sh" ] && . "${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles.local.sh"
