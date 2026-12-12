# Login shells only. macOS's /etc/zprofile runs path_helper after ~/.zshenv
# and moves the system dirs in front of ours; put ours back on top.
# (path is unique via typeset -U in ~/.zshenv, so this only reorders)
path=("$HOME/.local/bin" "$HOME/.scripts" $path)

[[ -r ~/.zprofile.local ]] && source ~/.zprofile.local
