# If not running interactively, don't do anything (leave this at the top of this file)
[[ $- != *i* ]] && return

# All the default Omarchy aliases and functions
# (don't mess with these directly, just overwrite them here!)
# /etc/omarchy.conf is written by omarchy-dev-link. When absent, force the
# package default instead of preserving a stale inherited dev-link value before
# we decide which rc file to source.
if [[ -f /etc/omarchy.conf ]]; then
  source /etc/omarchy.conf
  export OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}"
else
  export OMARCHY_PATH=/usr/share/omarchy
fi
# Omarchy defines ga/gd as functions; drop any aliases with those names first,
# otherwise re-sourcing this file expands them inside the function definitions.
unalias ga gd 2>/dev/null || true
source "$OMARCHY_PATH/default/bash/rc"

# Add your own exports, aliases, and functions here.
#
# Make an alias for invoking commands you use constantly
# alias p='python'

if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
  export PATH="$HOME/.local/bin:$PATH"
fi

export NVM_DIR="$HOME/.config/nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

# Git aliases
alias gb='git branch'
alias gp='git pull'
alias gco='git checkout'
alias gc='git commit -m'
alias gst='git stash'
alias gstp='git stash pop'
alias gm='git merge'
alias ga='git add .'
alias g='git'
alias gl='git log --oneline --graph --decorate --all'

# History de-dup and sync
HISTCONTROL=ignoredups:erasedups
shopt -s histappend
PROMPT_COMMAND="${PROMPT_COMMAND:+$PROMPT_COMMAND; }history -a; history -n"

alias vlang='command v'
alias v='nvim'
alias vn='neovide --fork'
alias ll='ls -la'
alias ..='cd ..'
alias cls='clear'
alias zed='zeditor'
alias wu='nmcli connection up client'
alias wd='nmcli connection down client'
alias cr='cargo run'
alias cbr='cargo build release'

export PATH="/home/dayme/.cache/.bun/bin:$PATH"
export PATH="$HOME/.bun/bin:$PATH"
# opencode
export PATH=/home/dayme/.opencode/bin:$PATH
export PATH="$HOME/.cargo/bin:$PATH"

. "$HOME/.cargo/env"

# >>> grok installer >>>
export PATH="$HOME/.grok/bin:$PATH"
# <<< grok installer <<<




# Added by Antigravity CLI installer
export PATH="/home/dayme/.local/bin:$PATH"

# Blood toolchain
export PATH="$HOME/.blood/bin:$PATH"

# Load opencode secrets
if [ -f "$HOME/dev/dotfiles/opencode/.env" ]; then
    export $(grep -v '^#' "$HOME/dev/dotfiles/opencode/.env" | xargs)
fi
