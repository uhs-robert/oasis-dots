# Non-interactive shells (commands over ssh) never read .zshrc, so the PATH entry lives here too.
(( ${path[(Ie)$HOME/.local/bin]} )) || path+=("$HOME/.local/bin")

# Single-select, so one Enter never runs several recipes. In .zshenv, not .zshrc: a tmux menu starts
# `just --choose` through tool.sh in `zsh -c` (default-shell), which reads .zshenv but not .zshrc.
export JUST_CHOOSER="fzf --preview 'just --unstable --color always --show {}'"
