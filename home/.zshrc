# --- ENV --- (exported vars live in ~/.zshenv)
# History Settings
HISTFILE=~/.history
HISTSIZE=100000
SAVEHIST=100000

# --- ZSH ---
setopt share_history
setopt histignorealldups
setopt hist_ignore_space    # a leading space keeps a command out of history
setopt hist_reduce_blanks
setopt extended_history     # timestamps in the history file
setopt interactive_comments
setopt prompt_subst
unsetopt BEEP

# Navigation & Logic
setopt autocd
setopt autopushd
setopt pushd_ignore_dups
setopt CORRECT
setopt EXTENDED_GLOB

# --- COMPLETION ---
# dump and cache under ~/.cache instead of $HOME
_zcache="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
[[ -d $_zcache ]] || mkdir -p "$_zcache"
autoload -Uz compinit && compinit -d "$_zcache/zcompdump"
zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path "$_zcache"
unset _zcache
_comp_options+=(globdots)

# Colors: GNU dircolors fills LS_COLORS for ls and the completion menu;
# without it (macOS) BSD ls colors via CLICOLOR
if (( $+commands[dircolors] )); then
    eval "$(dircolors -b)"
elif (( $+commands[gdircolors] )); then
    eval "$(gdircolors -b)"
else
    export CLICOLOR=1
fi

# Visual Menu & Colors
zstyle ':completion:*' menu select
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}

# Case-insensitive completion & matching middle of words
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*' 'l:|=* r:|=*'

# Group results by type with nice headers
zstyle ':completion:*' group-name ''
zstyle ':completion:*:descriptions' format '%F{yellow}-- %d --%f'

# Bash-style word navigation
autoload -Uz select-word-style && select-word-style bash

# --- KEYBINDS ---
# emacs keymap on purpose: with EDITOR=vim, zsh would pick vi mode by itself
bindkey -e

autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search

# bind a widget to each non-empty sequence: the terminfo entry for the key
# first, then the raw sequences terminals commonly send
_bindkeys() {
    local widget=$1 seq; shift
    for seq in "$@"; do [[ -n $seq ]] && bindkey -- "$seq" $widget; done
}

# Up/Down search history for what you've already typed
_bindkeys up-line-or-beginning-search   "$terminfo[kcuu1]" '^[[A' '^[OA'
_bindkeys down-line-or-beginning-search "$terminfo[kcud1]" '^[[B' '^[OB'

# Home/End/Delete
_bindkeys beginning-of-line "$terminfo[khome]" '^[[H' '^[OH' '^[[1~' '^A'
_bindkeys end-of-line       "$terminfo[kend]"  '^[[F' '^[OF' '^[[4~' '^E'
_bindkeys delete-char       "$terminfo[kdch1]" '^[[3~'

# Word movement: Alt/Ctrl + Left/Right (plus Alt+B/F)
_bindkeys backward-word "$terminfo[kLFT3]" "$terminfo[kLFT5]" '^[[1;3D' '^[[1;5D' '^[b'
_bindkeys forward-word  "$terminfo[kRIT3]" "$terminfo[kRIT5]" '^[[1;3C' '^[[1;5C' '^[f'

# Shift+Tab walks the completion menu backwards
_bindkeys reverse-menu-complete "$terminfo[kcbt]" '^[[Z'

# Word deletion: Alt+Backspace / Alt+D
bindkey '^[^?' backward-kill-word
bindkey '^[d'  forward-kill-word
unfunction _bindkeys

# terminfo key codes are what the terminal sends in "application mode", so
# switch it on while zle edits a line and back off before a command runs
if (( ${+terminfo[smkx]} && ${+terminfo[rmkx]} )); then
    autoload -Uz add-zle-hook-widget
    _keypad_on()  { echoti smkx }
    _keypad_off() { echoti rmkx }
    add-zle-hook-widget zle-line-init   _keypad_on
    add-zle-hook-widget zle-line-finish _keypad_off
fi

# --- ALIASES & FUNCTIONS ---
# Core
alias yerb='systemd-inhibit --what=idle:sleep --mode=block --why="Yerba matte in system" sleep infinity'
# GNU ls has --color/-v; BSD ls (macOS) uses -G
if ls --color=auto -d . &>/dev/null; then
    alias ls='ls --color=auto -hv'
else
    alias ls='ls -Gh'
fi
alias grep='grep --color=auto'
alias g='grep'
diff --color=auto /dev/null /dev/null &>/dev/null && alias diff='diff --color=auto'
alias l='ls'
alias ll='ls -l'
alias la='ls -lA'
alias mv='mv -i'
alias ff='find . | grep -E'
alias d='dirs -v'
alias t='tmux'
alias v='vim'

# Git Logic
alias gs='git status'
alias ga='git add'
alias gps='git push'
alias gpl='git pull'
alias gco='git commit'
alias gch='git checkout'
alias gcl='git clone'
alias gb='git branch'
alias gd='git diff'

# clawd
alias clauded='claude --dangerously-skip-permissions'

# wireguard VPN
alias wgup='sudo wg-quick up'
alias wgdown='sudo wg-quick down'

# --- VISUAL ---
# Use built-in vcs_info for faster Git branch detection
autoload -Uz vcs_info
zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:git:*' formats '(%b) '

# Runs before every prompt display
autoload -Uz add-zsh-hook
_prompt_precmd() {
    vcs_info
    print -Pn "\e]2;%3~\a" # window title: last 3 path components
}
add-zsh-hook precmd _prompt_precmd

# The Visual Prompt (user@host shown over ssh)
[[ -n $SSH_CONNECTION ]] && _prompt_host='%F{yellow}%n@%m%f ' || _prompt_host=''
PROMPT="$_prompt_host"'%F{blue}%B%~%b%f %F{white}${vcs_info_msg_0_}%f
%F{green}:%f '


# install fonts for this user, e.g. install-font **/*.(ttf|otf)
install-font() { mkdir -p ~/.local/share/fonts && cp -- "$@" ~/.local/share/fonts/ && fc-cache -f; }

# --- LOCAL ---
# machine-specific overrides, not tracked in dots
[[ -r ~/.zshrc.local ]] && source ~/.zshrc.local

# greeting only in top-level shells (not tmux panes or nested shells)
[[ -z $TMUX && $SHLVL -eq 1 ]] && (( $+commands[fastfetch] )) && fastfetch

# opencode
export PATH=/home/chi/.opencode/bin:$PATH
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion
