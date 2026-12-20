#!/usr/bin/env bash
# Runs one of the plugin manager's key-binding scripts (install, update or clean) for the Tmux menu, and says so
# when the installed TPM does not have it.
#   tpm.sh <install|update|clean>
action=${1:?install, update or clean required}
script=${TMUX_PLUGIN_MANAGER_PATH:-$HOME/.tmux/plugins/}tpm/bindings/${action}_plugins
if [[ ! -x $script ]]; then
  tmux display-message "tpm: $script is missing"
  exit 1
fi
exec "$script"
