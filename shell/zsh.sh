# Zsh-specific interactive setup.
[ -r "${DOTFILES_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles}/shell/common.sh" ] && . "${DOTFILES_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles}/shell/common.sh"

if command_exists fzf; then
  eval "$(fzf --zsh)"
fi
[ -r "$HOME/.local/share/fzf-git.sh/fzf-git.sh" ] && . "$HOME/.local/share/fzf-git.sh/fzf-git.sh"

[ -r "$HOME/google-cloud-sdk/path.zsh.inc" ] && . "$HOME/google-cloud-sdk/path.zsh.inc"
[ -r "$HOME/google-cloud-sdk/completion.zsh.inc" ] && . "$HOME/google-cloud-sdk/completion.zsh.inc"

command_exists starship && eval "$(starship init zsh)"
if command_exists zoxide; then
  eval "$(zoxide init zsh)"
  alias cd='z'
fi
