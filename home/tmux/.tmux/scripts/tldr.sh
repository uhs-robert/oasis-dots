#!/usr/bin/env bash
# Shows the tldr page named in the @tldr_page server option. The menu stores the typed name there instead of
# putting it on a command line, where a quote or a $ in it would break the parse.
page=$(tmux show-option -gqv @tldr_page)
[[ -n $page ]] || exit 0
# Not a plain pipe into less: the pager's success would hide a tldr failure (missing page, no network) and the
# pane would close before the error can be read. Capturing first lets tool.sh see the failure; quitting less early
# on a long page still counts as success.
if ! text=$(tldr --color "$page" 2>&1); then
  printf '%s\n' "$text"
  exit 1
fi
printf '%s\n' "$text" | less -R
exit 0
