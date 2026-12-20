#!/usr/bin/env bash
# Shows the tldr page named in the @tldr_page server option. The menu stores the typed name there instead of
# putting it on a command line, where a quote or a $ in it would break the parse.
page=$(tmux show-option -gqv @tldr_page)
[[ -n $page ]] || exit 0
tldr --color "$page" | less -R
