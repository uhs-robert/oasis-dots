# shellcheck shell=bash
# Loads the fzf look and vim modes (fzf.zsh) into a non-zsh popup picker: source this, then call
# load_fzf_env. A tmux popup runs sh, so the interactive shell's exports are missing, and the
# tmux server's copy is stale when the server outlives a config change. Always reload.
# -f skips zshrc and plugins; 0x1f splits the two values because the opts contain newlines.
load_fzf_env() {
  local loaded sep=$'\037'
  loaded=$(zsh -fc 'source ~/.zsh/fzf.zsh >/dev/null 2>&1; print -rn -- "$FZF_DEFAULT_OPTS"$'"'\\037'"'"$ESCDELAY"' 2>/dev/null) || return 0
  [[ -n $loaded ]] || return 0
  export FZF_DEFAULT_OPTS=${loaded%%"$sep"*} ESCDELAY=${loaded##*"$sep"}
}
