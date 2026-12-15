# Sourced by every zsh (interactive or not) — env vars only
export EDITOR="vim"
typeset -U path
path=("$HOME/.local/bin" "$HOME/.scripts" $path)

export NOTES_DIR="$HOME/.notes"
export VIM_ENABLE_PLUGINS=1

# machine-specific env, not tracked in dots (e.g. export VIM_ENABLE_PLUGINS=0)
[[ -r ~/.zshenv.local ]] && source ~/.zshenv.local

