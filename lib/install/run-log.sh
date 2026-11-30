#!/usr/bin/env bash
# The install run log and the closing report. Sourcing defines functions only; install.sh calls them.
#
# install_run_log_reexec runs the whole installer again under script(1), which keeps a real terminal (prompts, sudo,
# pacman progress) and writes everything to a log. The inner run sees INSTALL_LOGGED and carries on. The outer run waits
# for it and passes its exit code through.
#
# The inner run reports its own end (install_finish). The outer run reports only when the inner run could not: it was
# killed outright, or the outer shell itself was signalled before the inner run said anything. They talk through a mark
# file whose first word is "started" or "reported".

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

# Prints the signal name for the exit code a signal gives (128 plus its number).
install_signal_code() {
  case $1 in
  INT) echo 130 ;;
  HUP) echo 129 ;;
  TERM) echo 143 ;;
  esac
}

# Starts the logged run, or returns so the caller goes on without a log. It never returns after a logged run: it exits
# with the inner exit code.
install_run_log_reexec() {
  local arg
  if [[ -n ${INSTALL_LOGGED:-} ]]; then
    # The inner run: tell the outer run it started, and where to send signals.
    [[ -z ${INSTALL_RUN_MARK:-} ]] || printf 'started %s\n' "$$" >"$INSTALL_RUN_MARK"
    return 0
  fi
  for arg in "$@"; do
    case $arg in -h | --help) return 0 ;; esac
  done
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
  log="$dir/install-$(date +%Y%m%d-%H%M%S).log"
  mark=$(mktemp) || {
    warn "Could not create a temporary file: running without a log"
    return 0
  }
  # Mode 600 from the start: the log can hold anything the installer printed.
  if ! (umask 077 && mkdir -p "$dir" && : >"$log") 2>/dev/null; then
    warn "Cannot write a log under $dir: running without a log"
    rm -f -- "$mark"
    return 0
  fi
  install_prune_logs "$dir"

  local command_line
  printf -v command_line '%q ' "$BASH" "$DOTFILES_DIR/install.sh" "$@"

  # Background, so this shell can catch a signal while it waits: a foreground wait defers traps until it ends. Bash
  # ignores INT and QUIT for a background job and takes stdin from /dev/null, so both are undone here. Without the
  # terminal as stdin, script would not put it in raw mode and Ctrl-C would hit this shell, not the install.
  (
    trap - INT QUIT
    exec env INSTALL_LOGGED=1 INSTALL_RUN_LOG="$log" INSTALL_RUN_MARK="$mark" script -qefc "$command_line" "$log"
  ) <&0 &
  local script_pid=$! rc=0 sig outer_signal=""
  for sig in INT TERM HUP; do
    # shellcheck disable=SC2064  # sig is meant to expand now
    trap "install_forward_signal $sig $script_pid '$mark'" "$sig"
  done
  while true; do
    rc=0
    wait "$script_pid" || rc=$?
    kill -0 "$script_pid" 2>/dev/null || break
  done
  trap - INT TERM HUP
  outer_signal=$INSTALL_SIGNAL

  local state=""
  read -r state _ <"$mark" 2>/dev/null || true
  rm -f -- "$mark"

  if [[ -z $state ]]; then
    # script never ran the installer (no pty, bad flags), so nothing was installed and a plain run is safe.
    if [[ -n $outer_signal ]]; then exit "$(install_signal_code "$outer_signal")"; fi
    rm -f -- "$log"
    warn "script could not start the install: running without a log"
    return 0
  fi
  if [[ $state != reported ]]; then
    if [[ -n $outer_signal ]]; then
      printf '\e[31m ✗  \e[0m%s\n' "Install interrupted by SIG$outer_signal (exit $rc) before it could report. Log: $log" >&2
    elif [[ $rc -ne 0 ]]; then
      printf '\e[31m ✗  \e[0m%s\n' "Install ended with exit code $rc and no report (killed?). Log: $log" >&2
    fi
  fi
  exit "$rc"
}

# Outer-run signal handler: hands the signal to the inner run once, so its own trap reports it. script would kill the
# inner shell without a word, so it only gets the signal while the inner run is not known yet.
install_forward_signal() {
  local sig=$1 script_pid=$2 mark=$3 state="" inner=""
  INSTALL_SIGNAL=$sig
  read -r state inner <"$mark" 2>/dev/null || true
  if [[ $state == started && -n $inner ]]; then
    kill -s "$sig" "$inner" 2>/dev/null || true
  else
    kill -s "$sig" "$script_pid" 2>/dev/null || true
  fi
}

# ERR trap body: remembers the failing command. Prints nothing, because the same trap runs in subshells and command
# substitutions whose failures their callers handle (run_optional_step warns, "x=$(cmd) || ..." goes on).
install_record_failure() {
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

# INT, TERM and HUP trap body. Exiting runs install_finish, which prints the one message.
install_on_signal() {
  INSTALL_SIGNAL=$1
  INSTALL_SIGNAL_AT="${FUNCNAME[1]:-main}"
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
      printf '\n\e[31m ✗  \e[0m%s\n' "Install interrupted by SIG$INSTALL_SIGNAL (exit $rc) during ${INSTALL_SIGNAL_AT:-main}.$log_note" >&2
    elif [[ $INSTALL_DIE_REPORTED -eq 1 ]]; then
      [[ -z $log_note ]] || printf '%s\n' "$log_note" >&2
    elif [[ -n $INSTALL_FAIL_AT ]]; then
      printf '\n\e[31m ✗  \e[0m%s\n' "Install stopped in $INSTALL_FAIL_AT: \`$INSTALL_FAIL_CMD\` exited $INSTALL_FAIL_RC (install exit $rc).$log_note" >&2
    else
      printf '\n\e[31m ✗  \e[0m%s\n' "Install stopped with exit code $rc.$log_note" >&2
    fi
  fi
  [[ -z ${INSTALL_RUN_MARK:-} ]] || printf 'reported\n' >"$INSTALL_RUN_MARK" 2>/dev/null || true
}

# Turns on the failure bookkeeping. set -E makes functions, command substitutions and subshells inherit the ERR trap.
install_traps() {
  set -E
  trap 'install_record_failure "$?" "${FUNCNAME[0]:-}" "${BASH_SOURCE[0]:-install.sh}" "$LINENO" "$BASH_COMMAND"' ERR
  trap install_finish EXIT
  trap 'install_on_signal INT' INT
  trap 'install_on_signal TERM' TERM
  trap 'install_on_signal HUP' HUP
}
