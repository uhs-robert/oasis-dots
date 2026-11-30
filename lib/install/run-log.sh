#!/usr/bin/env bash
# The install run log and the closing report. Sourcing defines functions only; install.sh calls them.
#
# install_run_log_reexec runs the whole installer again under script(1), which keeps a real terminal (prompts, sudo,
# pacman progress) and writes everything to a log. The inner run sees INSTALL_LOGGED and carries on. The outer run waits
# in the foreground and passes the exit code through.
#
# The inner run reports its own end (install_finish) and then writes "reported <exit code>" to a mark file. Closing the
# terminal or a signal to the process group reaches script too, which stops copying output and kills the inner shell
# without a word. So the outer run reports whenever the run did not end cleanly and the log lacks the report, and a
# signal it records itself decides the exit code.

INSTALL_LOG_KEEP=5

# State of the failing command, filled by the ERR trap and read by install_finish.
INSTALL_FAIL_RC=""
INSTALL_FAIL_AT=""
INSTALL_FAIL_CMD=""
INSTALL_SIGNAL=""
INSTALL_SIGNAL_AT=""
# Set by die, which prints its own message.
INSTALL_DIE_REPORTED=0

install_log_dir() { printf '%s' "${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"; }

# Keeps the newest INSTALL_LOG_KEEP logs. The timestamp in the name sorts oldest first.
install_prune_logs() {
  local dir=$1 logs=() i
  shopt -s nullglob
  logs=("$dir"/install-*.log)
  shopt -u nullglob
  for ((i = 0; i < ${#logs[@]} - INSTALL_LOG_KEEP; i++)); do
    rm -f -- "${logs[i]}"
  done
}

# Prints the exit code for a signal name.
install_signal_code() {
  case $1 in
  INT) echo 130 ;;
  HUP) echo 129 ;;
  TERM) echo 143 ;;
  esac
}

# The terminal may be gone (closed window), so a failed print must not stop the log append after it.
install_print_error() { printf '\n\e[31m ✗  \e[0m%s\n' "$1" >&2 || true; }

# Starts the logged run, or returns so the caller goes on without a log. It never returns after a logged run: it exits
# with the inner exit code.
install_run_log_reexec() {
  if [[ -n ${INSTALL_LOGGED:-} ]]; then
    # The inner run. The variables stay shell variables here and stop reaching children.
    export -n INSTALL_LOGGED INSTALL_RUN_LOG INSTALL_RUN_MARK
    [[ -z ${INSTALL_RUN_MARK:-} ]] || printf 'started %s\n' "$$" >"$INSTALL_RUN_MARK"
    return 0
  fi
  if [[ ! -t 0 || ! -t 1 ]]; then
    info "No terminal: running without a log"
    return 0
  fi
  if ! command -v script >/dev/null 2>&1; then
    warn "script (util-linux) not found: running without a log"
    return 0
  fi

  local dir log mark
  dir=$(install_log_dir)
  mark=$(mktemp) || {
    warn "Could not create a temporary file: running without a log"
    return 0
  }
  # mktemp creates the log exclusively and owner-only whatever the directory ACL says: it can hold anything the
  # installer printed. The time prefix keeps the names sorted for retention.
  if ! log=$(umask 077 && mkdir -p "$dir" && mktemp "$dir/install-$(date +%Y%m%d-%H%M%S)-XXXXXX.log") 2>/dev/null; then
    warn "Cannot write a log under $dir: running without a log"
    rm -f -- "$mark"
    return 0
  fi

  local command_line
  # script starts the command with SHELL set to bash (below), so the steps get the caller's SHELL back from env. Some
  # read it, such as set_default_shell comparing it with zsh.
  printf -v command_line '%q ' env SHELL="${SHELL:-$BASH}" "$BASH" "$DOTFILES_DIR/install.sh" "$@"

  # The traps only record. A foreground wait runs them after script returns, which is also when the report is due.
  local sig rc=0
  for sig in INT TERM HUP; do
    # shellcheck disable=SC2064  # sig is meant to expand now
    trap "INSTALL_SIGNAL=$sig" "$sig"
  done
  env SHELL="$BASH" INSTALL_LOGGED=1 INSTALL_RUN_LOG="$log" INSTALL_RUN_MARK="$mark" script -qefc "$command_line" "$log" || rc=$?
  trap - INT TERM HUP

  # The last line decides: "started <inner pid>" or "reported <exit code>".
  local state="" field="" line_state line_field
  while read -r line_state line_field; do
    state=$line_state field=$line_field
  done <"$mark" 2>/dev/null || true
  rm -f -- "$mark"

  if [[ -z $state && -z $INSTALL_SIGNAL ]]; then
    # script never ran the installer (no pty, bad flags), so nothing was installed and a plain run is safe.
    rm -f -- "$log"
    warn "script could not start the install: running without a log"
    return 0
  fi
  install_prune_logs "$dir"
  # Closing the terminal can kill script before it ends the inner run, and the step goes on with no terminal. The inner
  # run leads its own process group (script starts it with setsid), so one HUP to the group ends it and its children.
  if [[ $state == started && $field =~ ^[0-9]+$ && $field -gt 1 ]]; then
    kill -HUP -- "-$field" 2>/dev/null || true
  fi
  # The inner run prints its report to a terminal that script may have stopped copying, so "reported" in the mark does
  # not mean the log holds it. Every inner report ends in "Log: <path>", which the log shows when it was copied.
  local message=""
  if [[ -n $INSTALL_SIGNAL ]]; then
    rc=$(install_signal_code "$INSTALL_SIGNAL")
    message="Install interrupted by SIG$INSTALL_SIGNAL (exit $rc). Log: $log"
  elif [[ $state == reported && $field == 0 ]]; then
    :
  else
    # script exits 0 when it alone was signalled, so the inner exit code wins when it is known.
    [[ $state != reported ]] || rc=$field
    [[ $rc -ne 0 ]] || rc=1
    message="Install ended without a report (exit $rc). Log: $log"
  fi
  if [[ -n $message ]] && ! grep -qF "Log: $log" "$log" 2>/dev/null; then
    install_outer_report "$message" "$log"
  fi
  exit "$rc"
}

# Prints the message and appends it to the log, which script no longer writes.
install_outer_report() {
  install_print_error "$1"
  printf '\n%s\n' "$1" >>"$2" 2>/dev/null || true
}

# ERR trap body: remembers the failing command. Prints nothing, because the same trap runs in subshells and command
# substitutions whose failures their callers handle (run_optional_step warns, "x=$(cmd) || ..." goes on).
install_record_failure() {
  # errexit is off in a region that tolerates the failure (run_optional_step), so the parent has nothing to report.
  [[ $- == *e* ]] || return 0
  INSTALL_FAIL_RC=$1
  INSTALL_FAIL_AT="${2:-main} (${3##*/}:$4)"
  INSTALL_FAIL_CMD=$5
  # A function that ends in "return 1" fails at its call site, where the last command run was the return. The source
  # line names the call.
  if [[ $5 == return* && -r $3 ]]; then
    INSTALL_FAIL_CMD=$(sed -n "${4}p" "$3")
    INSTALL_FAIL_CMD=${INSTALL_FAIL_CMD#"${INSTALL_FAIL_CMD%%[![:space:]]*}"}
  fi
}

# INT, TERM and HUP trap body. $2 is the command that was running. An optional step names itself in its local "step"
# (dynamic scope), which says more than run_optional_step does. Exiting runs install_finish, which prints the message.
install_on_signal() {
  INSTALL_SIGNAL=$1
  INSTALL_SIGNAL_AT="${step:-${FUNCNAME[1]:-main}}: \`$2\`"
  exit "$(install_signal_code "$1")"
}

# EXIT trap body: the package report, then one closing message when the run did not end well. A message already
# printed by die stands, so only the log path follows it.
install_finish() {
  local rc=$?
  trap - EXIT ERR INT TERM HUP
  print_failed_packages
  local log_note=""
  [[ -z ${INSTALL_RUN_LOG:-} ]] || log_note=" Log: $INSTALL_RUN_LOG"
  if [[ $rc -ne 0 ]]; then
    if [[ -n $INSTALL_SIGNAL ]]; then
      install_print_error "Install interrupted by SIG$INSTALL_SIGNAL (exit $rc) during $INSTALL_SIGNAL_AT.$log_note"
    elif [[ $INSTALL_DIE_REPORTED -eq 1 ]]; then
      [[ -z $log_note ]] || printf '%s\n' "$log_note" >&2
    elif [[ -n $INSTALL_FAIL_AT ]]; then
      install_print_error "Install stopped in $INSTALL_FAIL_AT: \`$INSTALL_FAIL_CMD\` exited $INSTALL_FAIL_RC (install exit $rc).$log_note"
    else
      install_print_error "Install stopped with exit code $rc.$log_note"
    fi
  fi
  # Appended, so the start line survives a kill mid-write, and only while the outer run still reads the file.
  [[ ! -e ${INSTALL_RUN_MARK:-} ]] || printf 'reported %s\n' "$rc" >>"$INSTALL_RUN_MARK" 2>/dev/null || true
}

# Turns on the failure bookkeeping. set -E makes functions, command substitutions and subshells inherit the ERR trap.
install_traps() {
  set -E
  trap 'install_record_failure "$?" "${FUNCNAME[0]:-}" "${BASH_SOURCE[0]:-install.sh}" "$LINENO" "$BASH_COMMAND"' ERR
  trap install_finish EXIT
  trap 'install_on_signal INT "$BASH_COMMAND"' INT
  trap 'install_on_signal TERM "$BASH_COMMAND"' TERM
  trap 'install_on_signal HUP "$BASH_COMMAND"' HUP
}
