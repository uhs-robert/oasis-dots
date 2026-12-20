# Add deno completions to search path
if [[ ":$FPATH:" != *":$HOME/.zsh/completions:"* ]]; then export FPATH="$HOME/.zsh/completions:$FPATH"; fi

# If you come from bash you might have to change your $PATH.
# export PATH=$HOME/bin:$HOME/.local/bin:/usr/local/bin:$PATH

# Drop duplicate entries from PATH. PATH and path are tied, but the flag is
# set on both so the scalar export lines below stay deduplicated.
typeset -U PATH path

# History
HISTFILE="$HOME/.zsh_history"
HISTSIZE=10000
SAVEHIST=10000
setopt EXTENDED_HISTORY
setopt HIST_EXPIRE_DUPS_FIRST
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_SPACE
setopt HIST_VERIFY
setopt SHARE_HISTORY
setopt APPEND_HISTORY
setopt INC_APPEND_HISTORY

setopt AUTO_CD
setopt CORRECT
setopt PROMPT_SUBST
setopt INTERACTIVE_COMMENTS
# Coding agents pass globs like grep --include=*.lua unquoted; let an unmatched glob through as text, the way bash does.
[[ -n $CLAUDECODE ]] && setopt NO_NOMATCH

ZSH_AUTOSUGGEST_STRATEGY=(history completion)

# Fastfetch
ff() {
  fastfetch
}

# Show fastfetch immediately on startup if not a floating terminal
if [[ -o interactive && -n "$HYPRLAND_INSTANCE_SIGNATURE" && -z "$NO_FASTFETCH" ]]; then
  is_floating=$(hyprctl activewindow -j 2>/dev/null | jq -r '.floating // empty' 2>/dev/null)

  if [[ "$is_floating" != "true" ]]; then
    fastfetch
  fi
fi

# Inside tmux, a re-login leaves a dead Hyprland signature. Adopt the values Hyprland pushed to tmux.
# Hyprland's hyprland.lock holds the instance PID on its first line. A leftover socket file survives a crash, so test the PID
# in /proc (no subprocess) and leave shells with a live instance (for example a shadow bar shell) alone.
_tmux_refresh_hypr_env() {
  [[ -n $HYPRLAND_INSTANCE_SIGNATURE && -n $XDG_RUNTIME_DIR ]] || return # SSH or TTY attach: no desktop to follow
  local lock=$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/hyprland.lock
  [[ -r $lock ]] && local -a lock_lines=("${(@f)$(<$lock)}") && [[ -d /proc/${lock_lines[1]:-x} ]] && return
  local var line
  for var in HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS SSH_AUTH_SOCK; do
    # A session value beats the global one in new panes, so read the same order.
    line=$(tmux show-environment $var 2>/dev/null)
    [[ $line == $var=?* ]] || line=$(tmux show-environment -g $var 2>/dev/null)
    [[ $line == $var=?* ]] && export "$line"
  done
}
if [[ -o interactive && -n $TMUX ]]; then
  autoload -Uz add-zsh-hook
  add-zsh-hook precmd _tmux_refresh_hypr_env
fi

# zsh-vi-mode: keep normal blinking terminal cursor
function zvm_config() {
  ZVM_NORMAL_MODE_CURSOR=$ZVM_CURSOR_BLINKING_BLOCK
  ZVM_INSERT_MODE_CURSOR=$ZVM_CURSOR_BLINKING_BEAM
  ZVM_OPPEND_MODE_CURSOR=$ZVM_CURSOR_BLINKING_BLOCK
}

# Completion
# One dump under the cache dir. -C skips the scan and rebuild, so the full
# compinit runs only when the dump is missing, empty or older than a day.
_zcomp_dir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
[[ -d $_zcomp_dir ]] || mkdir -p "$_zcomp_dir"
_zcomp_dump="$_zcomp_dir/zcompdump"
_zcomp_fresh=( $_zcomp_dump(N.L+0mh-24) )
autoload -Uz compinit
if (( $#_zcomp_fresh )); then
  compinit -C -d "$_zcomp_dump"
else
  compinit -d "$_zcomp_dump"
  # compinit keeps the old mtime when the dump is unchanged, so refresh it.
  touch "$_zcomp_dump"
fi
unset _zcomp_dir _zcomp_dump _zcomp_fresh

# Antidote plugin manager
source "/usr/share/zsh-antidote/antidote.zsh"
antidote load "$HOME/.zsh_plugins.txt"

bindkey '^[[A' history-substring-search-up
bindkey '^[[B' history-substring-search-down

eval "$(starship init zsh)"

# User configuration

# Preferred editor for local and remote sessions
if [[ -n $SSH_CONNECTION ]]; then
  export EDITOR='nvim' # swap to vim if needed
else
  export EDITOR='nvim'
fi

# SSH: use common remote terminfo instead of foot
ssh() {
  case "$TERM" in
    kitty)
      command ssh "$@"
      ;;
    *)
      TERM=xterm-256color command ssh "$@"
      ;;
  esac
}

# SSH fuzzy host picker
ssh_hosts() {
  [[ -r "$HOME/.ssh/config" ]] || return 0
  awk '
    { sub(/#.*/, ""); sub(/^[ \t]*/, ""); sub(/^[Hh][Oo][Ss][Tt][ \t]*=[ \t]*/, "Host ") }
    tolower($1) == "host" {
      for (i = 2; i <= NF; i++) {
        host = $i
        gsub(/^[\047"]|[\047"]$/, "", host)
        if (host != "" && host !~ /[!*?\[]/ && host !~ /^-/) print host
      }
    }
  ' "$HOME/.ssh/config" | sort -u
}

s() {
  local host
  host=$(ssh_hosts | fzf --prompt='SSH > ' --height=60% --layout=reverse) || return
  [[ -n "$host" ]] && ssh "$host" "$@"
}

export VISUAL="$EDITOR"
export GIT_EDITOR="$EDITOR"
export SUDO_EDITOR="env SUDOEDIT=1 $EDITOR"
export MANPAGER='nvim +Man!'
export PAGER="less -RF --mouse"

# For nmtui
export NEWT_COLORS='root=,black window=white,black border=brown,black title=red,black textbox=white,black label=white,black entry=red,black disentry=gray,black button=black,cyan actbutton=black,cyan compactbutton=green,black listbox=white,black actlistbox=red,black sellistbox=white,green actsellistbox=black,cyan checkbox=white,black actcheckbox=black,cyan emptyscale=gray,black fullscale=black,green helpline=green,black roottext=green,black'

# Auto completion
unsetopt BEEP

# Install fzf if available
[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh
# fzf defaults and vim-style modes live in ~/.zsh/fzf.zsh (stowed from home/zsh/.zsh).
[[ -f ~/.zsh/fzf.zsh ]] && source ~/.zsh/fzf.zsh
f(){ local file; file="$(fzf)" && [[ -n $file ]] && "${EDITOR:-nvim}" -- "$file"; }

# Disable auto-pagination (prevents big dumps)
zstyle ':completion:*' list-colors ''

# Add user script directories to PATH
export PATH="$PATH:$HOME/.local/share/dotfiles/repos/rob-bin/bin/"
export PATH="$HOME/.config/hypr/scripts:$PATH"
export PATH="$HOME/.tmuxifier/bin:$PATH"

# Add language directories to PATH
export PATH="$HOME/.local/share/npm/bin:$PATH"
export PATH="$HOME/go/bin:$PATH"
# Ruby user gem executables. Globs every installed version and skips silently
# when Ruby is absent, so this file stays portable across machines.
for _gem_bin in "$HOME"/.local/share/gem/ruby/*/bin(N/) "$HOME"/.gem/ruby/*/bin(N/); do
  export PATH="$_gem_bin:$PATH"
done
unset _gem_bin
# export PATH="$HOME/.cargo/bin:$PATH"
export PATH="$HOME/.local/bin:$PATH"
export PATH="$PATH:$HOME/.lmstudio/bin"

# Load aliases & functions from GitHub-controlled script
if [[ -f "$HOME/.local/share/dotfiles/repos/rob-bin/lib/functions.sh" ]]; then
  source "$HOME/.local/share/dotfiles/repos/rob-bin/lib/functions.sh"
fi
alias src='source ~/.zshrc'

# Load user-specific scripts from ~/.bashrc.d
for rc in ~/.bashrc.d/*(.N); do source "$rc"; done

command -v tmuxifier >/dev/null && eval "$(tmuxifier init -)"

# pnpm
export PNPM_HOME="$HOME/.local/share/pnpm"
case ":$PATH:" in
  *":$PNPM_HOME:"*) ;;
  *) export PATH="$PNPM_HOME:$PATH" ;;
esac
# pnpm end

# yazi
function y() {
	local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
	YAZI_CWD_FILE="$tmp" command yazi "$@" --cwd-file="$tmp"
	IFS= read -r -d '' cwd < "$tmp"
	[ "$cwd" != "$PWD" ] && [ -d "$cwd" ] && builtin cd -- "$cwd"
	rm -f -- "$tmp"
}
# yazi end

# Zoxide
command -v zoxide >/dev/null && eval "$(zoxide init zsh)"
# Zoxide end

# Lsd
alias ls='lsd'
alias l='ls -l'
alias la='ls -a'
alias lla='ls -la'
alias lt='ls --tree'
# Lsd end

# tdf, oasis moonlight dark
alias tdf='tdf -w 1E2A38 -b F5F5DC'

# Just
# A bare `just` at a terminal opens the recipe chooser. Anything else (an argument, a pipe, a script, an agent)
# gets plain just, so a caller that expects the justfile's own default recipe still gets it. The function keeps the
# name `just`, so its completion and the j alias both reach it.
just() {
  if (( $# == 0 )) && [[ -t 0 && -t 1 ]]; then
    command just --choose
  else
    command just "$@"
  fi
}

alias j='just'

# The justfile and folder are flags, not JUST_JUSTFILE and JUST_WORKING_DIRECTORY: a recipe inherits those and a `just`
# it starts in a project would read this justfile. The chooser's preview runs `just --show` in $HOME, where it finds no
# justfile, so for that one call the preview in JUST_CHOOSER (.zshenv) gets the same two flags.
jg() {
  local global="$HOME/.config/just/justfile"
  local -a flags=(--justfile "$global" --working-directory "$HOME")
  if (( $# == 0 )) && [[ -t 0 && -t 1 ]]; then
    local preview_flags="--justfile \"$global\" --working-directory \"$HOME\""
    JUST_CHOOSER=${JUST_CHOOSER/just --unstable/just $preview_flags --unstable} just "${flags[@]}" --choose
  else
    just "${flags[@]}" "$@"
  fi
}

_jg() {
  local -a recipes
  recipes=(${=$(jg --summary 2>/dev/null)})
  compadd -- "${recipes[@]}"
}

compdef _jg jg
# Just End

# IntelliShell
export INTELLI_HOME="$HOME/.local/share/intelli-shell"
export INTELLI_SEARCH_HOTKEY='^G'
# export INTELLI_VARIABLE_HOTKEY='^l'
# export INTELLI_BOOKMARK_HOTKEY='^b'
# export INTELLI_FIX_HOTKEY='^x'
# export INTELLI_SKIP_ESC_BIND=0
# alias is="intelli-shell"
export PATH="$INTELLI_HOME/bin:$PATH"
[[ -f ~/.config/secrets/intellishell.env ]] && source ~/.config/secrets/intellishell.env
command -v intelli-shell >/dev/null && eval "$(intelli-shell init zsh)"

# Machine-local additions kept outside this repo
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local

# Agent shims (the optional agents package) go first on PATH, after every other change to it, so `claude` and the
# other agents run capped in agents.slice. An entry inherited from Hyprland is moved to the front, not doubled.
_agent_shims="$HOME/.local/share/agent-shims/bin"
[[ -d $_agent_shims ]] && path=("$_agent_shims" "${(@)path:#$_agent_shims}")
unset _agent_shims
