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
# Vim-style modes. Pickers start in INSERT so typing works at once. Every mode key starts
# unbound (start:unbind) and is rebound only after esc, so none eats query text in INSERT.
# Outside INSERT the query stays visible, so every printable key without a mode action is bound
# to ignore. Else it would type into the query. fzf has no word-end action, so e is forward-word.
# Blocks use ANSI palette indices, so the terminal theme sets the shades. They follow the oasis
# lualine theme in neovim (insert = string/rose = red 41, normal = primary = blue 44).
_fzf_label_insert=$'\e[1;30;41m INSERT \e[0m'
_fzf_label_normal=$'\e[1;30;44m NORMAL \e[0m'
# VISUAL keeps its anchor row in the list label, which fzf draws only with --list-border, and
# j and k read it back from $FZF_LIST_LABEL. fzf has no variable that survives between actions.
# The block is orange: slot 11 of the oasis terminal themes (#F8B471, as in the lualine visual).
_fzf_visual_fmt='\033[1;30;48;5;11m VISUAL \033[0m'
_fzf_in_visual='[ "${FZF_BORDER_LABEL#*VISUAL}" != "$FZF_BORDER_LABEL" ]'
# ctrl-d and ctrl-u keep their INSERT meaning (delete-char/eof, unix-line-discard), because
# unbind would leave them dead. They are never unbound and pick their action by label instead.
_fzf_in_insert='[ "${FZF_BORDER_LABEL#*INSERT}" != "$FZF_BORDER_LABEL" ]'
# j and k follow yazi's visual mode: every row from the anchor to the cursor shows the opposite
# of its state before v. Moving away from the anchor flips the row the range grows over. Moving
# back flips the row it leaves. Passing the anchor works the same. Flipping twice undoes itself,
# so no snapshot of the old marks is kept. g, G, ctrl-d and ctrl-u run as that many single
# steps, built into one action string. A half page is (FZF_LINES-2)/2, which matched fzf's own
# half-page action at every height tried. down is +1 because every picker here uses
# --layout=reverse.
_fzf_step_script='if ! @VIS@; then echo $NV; exit; fi; a=$FZF_LIST_LABEL; p=$FZF_POS; c=$FZF_MATCH_COUNT; if [ $D -gt 0 ]; then room=$((c-p)); else room=$((p-1)); fi; case $W in step) N=1;; half) N=$(((FZF_LINES-2)/2)); [ $N -lt 1 ] && N=1;; *) N=$room;; esac; [ $N -gt $room ] && N=$room; out=; i=0; while [ $i -lt $N ]; do away=0; [ $p -gt $a ] && [ $D -gt 0 ] && away=1; [ $p -lt $a ] && [ $D -lt 0 ] && away=1; if [ $p -eq $a ] || [ $away = 1 ]; then out="$out+$DIR+toggle"; else out="$out+toggle+$DIR"; fi; p=$((p+D)); i=$((i+1)); done; if [ -z "$out" ]; then echo ignore; else echo ${out#+}; fi'
# v toggles VISUAL. Entering flips the anchor row. Leaving keeps every mark.
_fzf_normal_fmt='\033[1;30;44m NORMAL \033[0m'
_fzf_v_script="if @VIS@; then echo \"change-border-label(\`printf '$_fzf_normal_fmt'\`)\"; else echo \"toggle+change-border-label(\`printf '$_fzf_visual_fmt'\`)+change-list-label(\$FZF_POS)\"; fi"
# Shell text that sets $s $b $q $k $a $w to $ \ " ` ' and ~, so a transform script can print them
# without writing them. Its delimiter is ~, and quotes would end its echo.
_fzf_esc_defs='s=`printf "\044"`; b=`printf "\134"`; q=`printf "\042"`; k=`printf "\140"`; a=`printf "\047"`; w=`printf "\176"`;'
# Fills $reply with the binds for picker kind $1: default (all keys) or tab. fzf-tab keeps "/"
# for its continuous trigger, so its key list leaves "/" out. fzf-tab joins the binds with
# commas. The transforms use ~...~ because their text holds parentheses.
_fzf_vim_binds() {
  local chars='abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!#%&*+-./;<=>?@[]^_{|}$'
  local mode_keys='jkgGq0$wbehlxDiIaACSv' c nk nk_esc hard hard_esc to_insert
  local -a ign_keys
  local _fzf_step=${_fzf_step_script//@VIS@/$_fzf_in_visual}
  [[ $1 == default ]] && mode_keys+=/
  for c in ${(s::)chars}; do
    [[ $mode_keys == *"$c"* ]] && continue
    [[ $1 == tab && $c == / ]] && continue
    ign_keys+=($c)
  done
  nk=${(j:,:)${(s::)mode_keys}},${(j:,:)ign_keys},space
  # These keys cannot sit in a (...) list or inside a transform script, so they get their own
  # unbind{...} and rebind{...}. The scripts spell them as variables, set by _fzf_esc_defs.
  hard='(,),'"'"',",\,`,~,:,,'
  nk_esc=${nk//\$/\$s}
  hard_esc='(,),$a,$q,$b,$k,$w,:,,'
  to_insert="change-border-label($_fzf_label_insert)+unbind($nk_esc)+unbind{$hard_esc}"
  # In VISUAL a key that edits the query does nothing, since the anchor row would go stale.
  _fzf_guard() { print -r -- "${1}:transform~if $_fzf_in_visual; then echo ignore; else $_fzf_esc_defs echo \"$2\"; fi~" }
  reply=(
    # A caller's own --bind start:... replaces this, so its pickers keep the mode keys live.
    "start:unbind($nk)+unbind{$hard}"
    "esc:change-border-label($_fzf_label_normal)+rebind($nk)+rebind{$hard}"
    "${(j:,:)ign_keys}:ignore" "(,),',\",\\,\`,~:ignore" "::ignore" ",:ignore"
    "$(_fzf_guard i "$to_insert")" "$(_fzf_guard I "beginning-of-line+$to_insert")"
    "$(_fzf_guard a "forward-char+$to_insert")" "$(_fzf_guard A "end-of-line+$to_insert")"
    "$(_fzf_guard C "kill-line+$to_insert")" "$(_fzf_guard S "clear-query+$to_insert")"
    "$(_fzf_guard x delete-char)" "$(_fzf_guard D kill-line)"
    "v:transform~${_fzf_v_script//@VIS@/$_fzf_in_visual}~"
    'space:toggle'
    'q:abort'
    "g:transform~D=-1 DIR=up NV=first W=first; $_fzf_step~"
    "G:transform~D=1 DIR=down NV=last W=last; $_fzf_step~"
    "ctrl-d:transform~D=1 DIR=down W=half; if $_fzf_in_insert; then NV=delete-char/eof; else NV=half-page-down; fi; $_fzf_step~"
    "ctrl-u:transform~D=-1 DIR=up W=half; if $_fzf_in_insert; then NV=unix-line-discard; else NV=half-page-up; fi; $_fzf_step~"
    '0:beginning-of-line' '$:end-of-line' 'w:forward-word' 'b:backward-word' 'e:forward-word'
    'h:backward-char' 'l:forward-char'
    "j:transform~D=1 DIR=down NV=down W=step; $_fzf_step~"
    "k:transform~D=-1 DIR=up NV=up W=step; $_fzf_step~"
  )
  [[ $1 == default ]] && reply+=("$(_fzf_guard / "$to_insert")")
}
_fzf_vim_binds default
_fzf_default_binds=()
for _fzf_b in $reply; do _fzf_default_binds+=("--bind=${(qq)_fzf_b}"); done
_fzf_vim_binds tab
zstyle ':fzf-tab:*' fzf-flags --border --border-label-pos=2 --border-label=$_fzf_label_insert
zstyle ':fzf-tab:*' fzf-bindings $reply
# The border takes two rows. Without the extra pad fzf-tab hides the last two candidates.
zstyle ':fzf-tab:*' fzf-pad 4
# fzf waits 100 ms after a lone ESC byte before it treats it as the esc key, and it reads
# ESCDELAY for that wait. 10 ms makes the switch to NORMAL feel instant. fzf still waits for an
# escape sequence that has started, so arrow and alt keys are safe. ncurses programs read it too.
export ESCDELAY=10
export FZF_DEFAULT_OPTS="--height=80% --layout=reverse --border --border-label-pos=2 --border-label='$_fzf_label_insert' --preview '[ -f {} ] && { bat --style=numbers --color=always {} || sed -n \"1,200p\" -- {}; }' --preview-window=right:60%:border-left --bind=ctrl-p:toggle-preview $_fzf_default_binds"
unset _fzf_default_binds _fzf_b _fzf_label_insert _fzf_label_normal _fzf_visual_fmt _fzf_normal_fmt _fzf_in_visual _fzf_in_insert _fzf_esc_defs _fzf_step_script _fzf_v_script reply
unfunction _fzf_vim_binds _fzf_guard
export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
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
alias j='just'

jg() {
  just --justfile "$HOME/.config/just/justfile" \
       --working-directory "$HOME" \
       "$@"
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
