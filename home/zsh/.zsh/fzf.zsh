# fzf defaults, vim-style modes and the fzf-tab binds. Sourced from ~/.zshrc after fzf's own
# shell integration, so the exports below win.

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
