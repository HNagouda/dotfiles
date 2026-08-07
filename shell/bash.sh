# Bash-specific interactive setup.
[ -r "${DOTFILES_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles}/shell/common.sh" ] && . "${DOTFILES_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles}/shell/common.sh"

if command_exists fzf; then
  eval "$(fzf --bash)"
fi
[ -r "$HOME/.local/share/fzf-git.sh/fzf-git.sh" ] && . "$HOME/.local/share/fzf-git.sh/fzf-git.sh"

[ -s "$NVM_DIR/bash_completion" ] && . "$NVM_DIR/bash_completion"
[ -r "$HOME/google-cloud-sdk/path.bash.inc" ] && . "$HOME/google-cloud-sdk/path.bash.inc"
[ -r "$HOME/google-cloud-sdk/completion.bash.inc" ] && . "$HOME/google-cloud-sdk/completion.bash.inc"

command_exists starship && eval "$(starship init bash)"
if command_exists zoxide; then
  eval "$(zoxide init bash)"
  alias cd='z'
fi
