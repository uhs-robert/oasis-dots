#!/usr/bin/env bash
# The wake word listener: `voxcmd wake` against a stub systemctl and the unit file,
# and `voxcmd wake listen` run in the background against a stub pw-record, inside the sandbox. The microphone is
# never opened.
#
#   home/voxcmd/tests/run-wake.sh
set -euo pipefail

tests_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source-path=SCRIPTDIR source=../../../lib/check/lock.sh
. "$tests_dir/../../../lib/check/lock.sh"
check_lock_gate "voxcmd ${0##*/}" "$0" "$@"
if [ -z "${SANDBOX_DIR:-}" ]; then
  exec "$tests_dir/sandbox.sh" "$0" "$@"
fi
# In the sandbox, so a notify-send the tests miss reaches its stub, never the desktop.

# A systemctl that keeps the unit's state in a file: start sets it, stop clears it.
systemctl_dir="$SANDBOX_DIR/wake-bin"
mkdir -p "$systemctl_dir"
cat >"$systemctl_dir/systemctl" <<'STUB'
#!/bin/sh
printf 'systemctl %s\n' "$*" >>"$SANDBOX_DIR/calls.log"
state_file="$SANDBOX_DIR/wake-unit-state"
case "$*" in
"--user start --no-block voxcmd-wake.service") echo active >"$state_file" ;;
"--user stop voxcmd-wake.service")
  [ ! -e "$SANDBOX_DIR/wake-stop-fails" ] || exit 1
  rm -f "$state_file"
  ;;
"--user is-active voxcmd-wake.service")
  if [ -e "$state_file" ]; then cat "$state_file"; else echo inactive; exit 3; fi
  ;;
esac
STUB
chmod +x "$systemctl_dir/systemctl"
PATH="$systemctl_dir:$PATH"

failures=0
total=0
check() {
  local description="$1" expected="$2" actual="$3"
  total=$((total + 1))
  if [ "$actual" != "$expected" ]; then
    printf '%s: expected "%s", got "%s"\n' "$description" "$expected" "$actual"
    failures=$((failures + 1))
  fi
}
calls() { cat "$SANDBOX_DIR/calls.log"; }
reset_calls() { : >"$SANDBOX_DIR/calls.log"; }

status=0
voxcmd wake status >/dev/null || status=$?
check "off at first" 1 "$status"

reset_calls
voxcmd wake on
check "on starts the unit without blocking" 1 "$(calls | grep -c '^systemctl --user start --no-block voxcmd-wake.service$')"
check "on shows a toast" 1 "$(calls | grep -c '^notify-send .*Wake word on')"
check "status after on" on "$(voxcmd wake status)"

reset_calls
voxcmd wake on
check "on twice does not start again" 0 "$(calls | grep -c ' start ')"

reset_calls
voxcmd wake toggle
check "toggle from on stops the unit" 1 "$(calls | grep -c '^systemctl --user stop voxcmd-wake.service$')"
check "off shows a toast" 1 "$(calls | grep -c '^notify-send .*Wake word off')"
status=0
voxcmd wake status >/dev/null || status=$?
check "status after toggle off" 1 "$status"

reset_calls
voxcmd wake toggle
check "toggle from off starts the unit" 1 "$(calls | grep -c '^systemctl --user start --no-block voxcmd-wake.service$')"

reset_calls
voxcmd wake off
check "off stops the unit" 1 "$(calls | grep -c '^systemctl --user stop voxcmd-wake.service$')"
status=0
voxcmd wake status >/dev/null || status=$?
check "status after off" 1 "$status"

voxcmd wake on
touch "$SANDBOX_DIR/wake-stop-fails"
reset_calls
status=0
voxcmd wake off || status=$?
check "a failed stop fails" 1 "$status"
check "and never claims the microphone was released" 0 "$(calls | grep -c '^notify-send .*Microphone released')"
check "but says it may still be in use" 1 "$(calls | grep -c '^notify-send .*may still be in use')"
rm -f "$SANDBOX_DIR/wake-stop-fails"
voxcmd wake off

status=0
voxcmd wake sideways 2>/dev/null || status=$?
check "an unknown argument is a usage error" 2 "$status"
package_release_dir=$(CDPATH='' cd -- "$tests_dir/../target/release" && pwd)
check "voxcmd is the Rust build" "$package_release_dir/voxcmd" "$(readlink -f "$(command -v voxcmd)")"

# ---- voxcmd internal wake-confirm: a trigger's audio, transcribed by a fake `voxtype transcribe` -------------------------------
# It prints what the real `voxtype -q transcribe` does (captured on a recorded take): progress lines on stdout naming
# the file, then a blank line and the transcript ($FAKE_TRANSCRIPT); FAKE_TRANSCRIBE=nospeech, fail or hang act out VAD
# finding nothing, an error and a stuck GPU. Without -q the real one would also log INFO lines, so the stub refuses to
# transcribe without it. `config get` answers voxtype-prompt, which builds the prompt the daemon and the
# confirmation pass (the confirmation with --wake).
transcribe_dir="$SANDBOX_DIR/transcribe-bin"
voxtype_package_bin="$tests_dir/../../voxtype/.local/bin"
mkdir -p "$transcribe_dir"
cat >"$transcribe_dir/voxtype" <<'STUB'
#!/bin/sh
if [ "$1 $2" = "config get" ]; then echo "stub base prompt."; exit 0; fi
[ "$1" = -q ] || exit 64
shift
model="" prompt=""
while :; do
  case "$1" in
  --model) model="$2"; shift 2 ;;
  --initial-prompt) prompt="$2"; shift 2 ;;
  *) break ;;
  esac
done
[ "$1" = transcribe ] || exit 64
printf 'voxtype transcribe %s riff=%s\n' "$2" "$(head -c 4 "$2")" >>"$SANDBOX_DIR/calls.log"
printf 'voxtype prompt: %s\n' "$prompt" >>"$SANDBOX_DIR/calls.log"
printf 'voxtype model: %s\n' "$model" >>"$SANDBOX_DIR/calls.log"
case "${FAKE_TRANSCRIBE:-}" in
fail) echo "Error: no model" >&2; exit 1 ;;
hang) exec sleep 30 ;;
esac
printf 'Loading audio file: "%s"\nAudio format: 16000 Hz, 1 channel(s), Int\nProcessing 63461 samples (3.97s)...\n' "$2"
if [ "${FAKE_TRANSCRIBE:-}" = nospeech ]; then echo "No speech detected, skipping transcription."; exit 0; fi
printf 'VAD: 0.54s speech (13.6%% of audio)\n\n%s\n' "$FAKE_TRANSCRIPT"
STUB
chmod +x "$transcribe_dir/voxtype"
wav="$SANDBOX_DIR/trigger.wav"
python3 -I -c 'import sys, wave
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(16000); w.writeframes(bytes(64000))' "$wav"
# confirm <transcript> [voxcmd args...]: "<exit> <output>" of `voxcmd internal wake-confirm` on the WAV, as stdin like voxcmd-wake
# passes it.
confirm() {
  local transcript="$1" output code=0
  shift
  output=$(PATH="$transcribe_dir:$voxtype_package_bin:$PATH" FAKE_TRANSCRIPT="$transcript" voxcmd internal wake-confirm "${@:-/dev/stdin}" <"$wav") || code=$?
  printf '%s %s' "$code" "$output"
}

reset_calls
check "the wake word alone is the wake word" "0 wake" "$(confirm "Cortana.")"
check "the stdin path reaches voxtype, and it reads the WAV" 1 "$(calls | grep -c '^voxtype transcribe /dev/stdin riff=RIFF$')"
check "the wake prompt is passed to voxtype transcribe" 1 "$(calls | grep -c '^voxtype prompt: stub base prompt. Voice commands start with Cortana.$')"
# The confirmation's model is base.en when its file is in the data dir, and the daemon's model (no --model) when not.
model_data="$SANDBOX_DIR/model-data"
mkdir -p "$model_data/voxtype/models"
: >"$model_data/voxtype/models/ggml-base.en.bin"
: >"$model_data/voxtype/models/ggml-tiny.en.bin"
reset_calls
check "the confirmation transcribes with base.en when its model is downloaded" "0 wake" "$(XDG_DATA_HOME="$model_data" confirm "Cortana.")"
check "and passes it to voxtype" 1 "$(calls | grep -c '^voxtype model: base.en$')"
check "VOXCMD_WAKE_CONFIRM_MODEL names another downloaded model" "0 wake" "$(XDG_DATA_HOME="$model_data" VOXCMD_WAKE_CONFIRM_MODEL=tiny.en confirm "Cortana.")"
check "and passes that one" 1 "$(calls | grep -c '^voxtype model: tiny.en$')"
reset_calls
check "without the model file the daemon's model answers, and the listener still wakes" "0 wake" "$(XDG_DATA_HOME="$SANDBOX_DIR/no-models" confirm "Cortana.")"
check "and no --model is passed" 1 "$(calls | grep -c '^voxtype model: $')"
check "the fallback is logged" 1 "$(
  XDG_DATA_HOME="$SANDBOX_DIR/no-models" VOXCMD_DEBUG=1 confirm "Cortana." >/dev/null
  grep -c 'ggml-base.en.bin is missing' "$XDG_RUNTIME_DIR/voxcmd/debug.log"
)"
check "what follows the wake word is said" "0 wake stop" "$(confirm "Cortana, stop.")"
check "an alias Whisper writes counts" "0 wake" "$(confirm "Kortana")"
check "a leading hey still counts" "0 wake" "$(confirm "Hey Cortana!")"
check "the wake word after other words counts" "0 wake open firefox" "$(confirm "So, Cortana, open Firefox.")"
check "another word is not the wake word" "1 not_wake" "$(confirm "Cortina")"
check "the wake word inside a longer word is not" "1 not_wake" "$(confirm "Cortanas")"
check "ordinary speech is not" "1 not_wake" "$(confirm "I was talking to Donna about it.")"
check "no speech is not" "1 not_wake" "$(FAKE_TRANSCRIBE=nospeech confirm "")"
check "the file name in voxtype's progress is not heard" "1 not_wake" "$(cp "$wav" "$SANDBOX_DIR/cortana.wav" && confirm "hello" "$SANDBOX_DIR/cortana.wav")"
check "a failed transcription is a failure" "2 failed" "$(FAKE_TRANSCRIBE=fail confirm "")"
status=0
PATH="$transcribe_dir:$voxtype_package_bin:$PATH" voxcmd internal wake-confirm </dev/null >/dev/null || status=$?
check "no file is a failure" 2 "$status"
started=$(date +%s)
check "a stuck transcription times out as a failure" "2 failed" "$(VOXCMD_WAKE_CONFIRM_TIMEOUT_SECS=1 FAKE_TRANSCRIBE=hang confirm "")"
check "and is not waited out" 1 "$([ $(($(date +%s) - started)) -lt 5 ] && echo 1 || echo 0)"
check "the aliases setting replaces the built-in spellings" "1 not_wake" "$(VOXCMD_WAKE_ALIASES=jarvis confirm "Kortana.")"
check "and adds its own" "0 wake" "$(VOXCMD_WAKE_ALIASES=jarvis confirm "Jarvis.")"
check "while the wake word itself always counts" "0 wake" "$(VOXCMD_WAKE_ALIASES=jarvis confirm "Cortana.")"
check "no setting changes the word" "1 not_wake" "$(VOXCMD_WAKE_WORD=jarvis confirm "Jarvis.")"
reset_calls
# Every directory holding one, not just the package's: a stowed voxtype puts it in ~/.local/bin too.
no_prompt_path=$(printf '%s' "$PATH" | tr ':' '\n' | while IFS= read -r dir; do [ -x "$dir/voxtype-prompt" ] || printf '%s\n' "$dir"; done | paste -sd:)
check "without voxtype-prompt it still transcribes, without a prompt" "wake" "$(PATH="$transcribe_dir:$no_prompt_path" FAKE_TRANSCRIPT=Cortana voxcmd internal wake-confirm /dev/stdin <"$wav")"
check "and passes none" 1 "$(calls | grep -c '^voxtype prompt: $')"
debug_log="$XDG_RUNTIME_DIR/voxcmd/debug.log"
rm -f "$debug_log"
VOXCMD_DEBUG=1 XDG_DATA_HOME="$model_data" confirm "Cortana, my secret plans." >/dev/null
VOXCMD_DEBUG=1 XDG_DATA_HOME="$model_data" confirm "another secret sentence" >/dev/null
check "the debug log has the verdicts" 2 "$(grep -c 'wake confirm: ' "$debug_log")"
check "but never what was heard" 0 "$(grep -c -i 'secret' "$debug_log")"

# ---- voxcmd internal wake-command: a command said in one breath with the wake word -----------------------------------
# command_exit <transcript>: the exit code of `voxcmd internal wake-command` on the WAV (src/voice/wake_command.rs has them).
command_exit() {
  local code=0
  PATH="$transcribe_dir:$voxtype_package_bin:$PATH" FAKE_TRANSCRIPT="$1" voxcmd internal wake-command - <"$wav" >/dev/null 2>&1 || code=$?
  printf '%s' "$code"
}
: >"$model_data/voxtype/models/ggml-large-v3-turbo.bin"
reset_calls
rm -f "$debug_log"
check "a run-in command runs" 0 "$(XDG_DATA_HOME="$model_data" command_exit "Cortana, mute.")"
check "transcribed by the voice commands' model" 1 "$(calls | grep -c '^voxtype model: large-v3-turbo$')"
check "with the wake prompt" 1 "$(calls | grep -c '^voxtype prompt: stub base prompt. Voice commands start with Cortana.$')"
reset_calls
wake_prompt=$(PATH="$transcribe_dir:$voxtype_package_bin:$PATH" voxtype-prompt --wake)
check "the whole prompt echoed is no command" 1 "$(command_exit "$wake_prompt")"
check "nor is what follows it" 1 "$(command_exit "$wake_prompt Mute.")"
check "words that match nothing are none" 1 "$(VOXCMD_DEBUG=1 command_exit "Cortana, my secret plans.")"
check "nor leave a toast" 0 "$(calls | grep -c '^notify-send')"
check "nor a word in a log" 0 "$(cat "$debug_log" "$XDG_STATE_HOME/voxcmd/no-match.log" 2>/dev/null | grep -c -i 'secret\|plans')"
# Verbs with open text: what they would say or log holds the words of a false wake.
reset_calls
rm -f "$debug_log"
for said in "remind me that secret thing" "solve that secret" "what does 5 secret mean"; do
  check "open text is no exact match: $said" 1 "$(VOXCMD_DEBUG=1 command_exit "Cortana, $said.")"
done
check "and leaves no toast, so nothing in the notification history" 0 "$(calls | grep -c '^notify-send')"
check "nor a word in a call, a log or a file" "" "$(find "$SANDBOX_DIR/calls.log" "$XDG_RUNTIME_DIR" "$XDG_STATE_HOME" -type f -exec grep -il 'secret' {} + 2>/dev/null)"
check "though it was heard" 3 "$(grep -c 'wake command: NothingToRun' "$debug_log")"
check "a numeric workspace still runs" 0 "$(SANDBOX_BINDS_JSON=$(cat "$tests_dir/fixtures/binds.json") command_exit "Cortana, focus workspace 2.")"
check "and a target from candidates" 0 "$(command_exit "Cortana, focus the laptop monitor.")"
check "and a timer's length, which its candidates check" 0 "$(command_exit "Cortana, set a timer for 5 minutes.")"
# One whole word of a long name, of one device.
pw_dump=$(cat "$tests_dir/fixtures/pw-dump.json")
check "and a word of one device's name" 0 "$(SANDBOX_PW_DUMP_JSON=$pw_dump command_exit "Cortana, switch output to speakers.")"
check "and of a paired device's" 0 "$(SANDBOX_BT_DEVICES="Device AA:BB:CC:DD:EE:FF Ann's WH-1000XM4" command_exit "Cortana, connect to WH-1000XM4.")"
check "but not of two" 1 "$(SANDBOX_BT_DEVICES=$'Device AA:BB:CC:DD:EE:FF Ann\'s WH-1000XM4\nDevice AA:BB:CC:DD:EE:00 Bob\'s WH-1000XM4' command_exit "Cortana, connect to WH-1000XM4.")"
# With no timer, which the stub systemctl above does not say.
no_timers_exit() { PATH=${PATH//"$systemctl_dir:"/} SANDBOX_TIMERS_JSON='[]' VOXCMD_DEBUG=1 command_exit "Cortana, $1."; }
reset_calls
rm -f "$debug_log"
for said in "cancel the secret surprise reminder" "cancel the reminder about the secret" "set a timer for 5 minutes called secret" \
  "set a timer for 5 minutes for the secret" "set a timer for 3 pm called secret" "set a timer for in 5 minutes secret"; do
  check "a timer's name is open text: $said" 1 "$(no_timers_exit "$said")"
done
check "and leaves no toast and no timer" 0 "$(calls | grep -c '^notify-send\|^systemd-run')"
check "nor a word in a call, a log or a file" "" "$(find "$SANDBOX_DIR/calls.log" "$XDG_RUNTIME_DIR" "$XDG_STATE_HOME" -type f -exec grep -il 'secret\|surprise' {} + 2>/dev/null)"
check "though it was heard" 6 "$(grep -c 'wake command: NothingToRun' "$debug_log")"
for said in "set a timer for 5 minutes" "set a 10 minute timer" "set a timer for in 5 minutes" "set a timer for 3 pm"; do
  check "a timer without a name runs: $said" 0 "$(no_timers_exit "$said")"
done
check "and is set" 4 "$(calls | grep -c '^systemd-run')"
check "a bare cancel with no timer runs" 0 "$(no_timers_exit "cancel the reminder")"
check "and says so" 1 "$(calls | grep -c 'Timers: cancel reminder: No timers or reminders are running')"
check "the wake word alone says so" 5 "$(command_exit "Cortana.")"

# ---- voice.env: the saved settings voxcmd reads when the environment has none -----------------------
package_dir="$(cd "$tests_dir/.." && pwd)"
voice_env="$SANDBOX_DIR/voice.env"
export VOXCMD_VOICE_ENV_FILE="$voice_env"

value_of() { voxcmd util voice-env "$1" 2>/dev/null || echo none; }

rm -f "$voice_env"
check "no file, no value" none "$(value_of VOXCMD_DUCK_MEDIA_VOLUME)"

printf 'VOXCMD_DUCK_MEDIA_VOLUME=20\n' >"$voice_env"
check "file value" 20 "$(value_of VOXCMD_DUCK_MEDIA_VOLUME)"
check "environment beats the file" 40 "$(VOXCMD_DUCK_MEDIA_VOLUME=40 value_of VOXCMD_DUCK_MEDIA_VOLUME)"

# The file is data: a line that is not KEY=NUMBER is ignored, never run.
# shellcheck disable=SC2016 # the command substitution must reach the file unexpanded
printf 'VOXCMD_DUCK_MEDIA_VOLUME=$(touch %s/ran)\nexport VOXCMD_DUCK_MEDIA_VOLUME=9\n' "$SANDBOX_DIR" >"$voice_env"
check "a command substitution is not a value" none "$(value_of VOXCMD_DUCK_MEDIA_VOLUME)"
check "nothing in the file ran" 0 "$([ -e "$SANDBOX_DIR/ran" ] && echo 1 || echo 0)"

# A number outside Settings' limits falls back to the default, as a bad word does.
printf 'VOXCMD_DUCK_MEDIA_VOLUME=150\n' >"$voice_env"
check "ducking above 100 is not a value" none "$(value_of VOXCMD_DUCK_MEDIA_VOLUME)"
printf 'VOXCMD_DUCK_MEDIA_VOLUME=30.5\n' >"$voice_env"
check "fractional ducking is not a value" none "$(value_of VOXCMD_DUCK_MEDIA_VOLUME)"

printf 'VOXCMD_WAKE_PAUSE_FOR_MEDIA=1\nVOXCMD_WAKE_PAUSE_FOR_MIC=0\n' >"$voice_env"
check "a flag of 1 is read" 1 "$(value_of VOXCMD_WAKE_PAUSE_FOR_MEDIA)"
check "a flag of 0 is read" 0 "$(value_of VOXCMD_WAKE_PAUSE_FOR_MIC)"
printf 'VOXCMD_WAKE_PAUSE_FOR_MEDIA=2\nVOXCMD_WAKE_PAUSE_FOR_MIC=0.5\n' >"$voice_env"
check "a flag of 2 is ignored" none "$(value_of VOXCMD_WAKE_PAUSE_FOR_MEDIA)"
check "a fractional flag is ignored" none "$(value_of VOXCMD_WAKE_PAUSE_FOR_MIC)"
printf 'VOXCMD_WAKE_PAUSE_FOR_MEDIA=01\nVOXCMD_WAKE_PAUSE_FOR_MIC=1.0\n' >"$voice_env"
check "a flag of 01 is ignored" none "$(value_of VOXCMD_WAKE_PAUSE_FOR_MEDIA)"
check "a flag of 1.0 is ignored" none "$(value_of VOXCMD_WAKE_PAUSE_FOR_MIC)"
printf 'VOXCMD_WAKE_SENSITIVITY=relaxed\n' >"$voice_env"
check "a level name is read" relaxed "$(value_of VOXCMD_WAKE_SENSITIVITY)"
printf 'VOXCMD_WAKE_SENSITIVITY=loud\n' >"$voice_env"
check "a word that is no level is ignored" none "$(value_of VOXCMD_WAKE_SENSITIVITY)"
printf 'VOXCMD_WAKE_SENSITIVITY=0.7\n' >"$voice_env"
check "a number is no level" none "$(value_of VOXCMD_WAKE_SENSITIVITY)"
rm -f "$voice_env"

# voxtype-daemon with a voxtype that prints its arguments.
voxtype_dir="$SANDBOX_DIR/voxtype-bin"
mkdir -p "$voxtype_dir"
cat >"$voxtype_dir/voxtype" <<'STUB'
#!/bin/sh
if [ "$1 $2" = "config get" ]; then echo base; exit 0; fi
printf '%s\n' "$*"
STUB
chmod +x "$voxtype_dir/voxtype"
daemon_args() { PATH="$voxtype_dir:$PATH" XDG_DATA_HOME="$package_dir/.local/share" XDG_CONFIG_HOME="$SANDBOX_DIR/no-config" "$tests_dir/../../voxtype/.local/bin/voxtype-daemon"; }

printf 'VOXCMD_DUCK_MEDIA_VOLUME=20\n' >"$voice_env"
check "daemon prompt is the base prompt alone" 1 "$(daemon_args | grep -cE -e '--initial-prompt base (-q )?daemon')"
check "daemon prompt has no wake word" 0 "$(daemon_args | grep -ci -e 'cortana')"
check "daemon prompt has no wake sentence" 0 "$(daemon_args | grep -c -e 'Voice commands')"
prompt_script="$tests_dir/../../voxtype/.local/bin/voxtype-prompt"
voxtype_prompt() { PATH="$voxtype_dir:$PATH" XDG_CONFIG_HOME="$SANDBOX_DIR/no-config" "$prompt_script" "$@"; }
check "voxtype-prompt --wake keeps the sentence" "base Voice commands start with Cortana." "$(voxtype_prompt --wake)"
check "an unknown voxtype-prompt argument fails" 2 "$(
  voxtype_prompt --wak >/dev/null 2>&1
  echo $?
)"
check "and prints no prompt" "" "$(voxtype_prompt --wak 2>/dev/null)"
check "daemon passes no ducking, voxtype-duck owns it" 0 "$(daemon_args | grep -c -e '--duck-media-volume')"
check "daemon passes no ducking even from the environment" 0 "$(VOXCMD_DUCK_MEDIA_VOLUME=0 daemon_args | grep -c -e '--duck-media-volume')"
rm -f "$voice_env"
unset VOXCMD_VOICE_ENV_FILE

# ---- the unit file ----------------------------------------------------------------------------------------------
unit_file="$tests_dir/../../systemd/.config/systemd/user/voxcmd-wake.service"
unit_line() { grep -c -x -F -- "$1" "$unit_file" || true; }
check "the unit runs the Rust listener" 1 "$(unit_line 'ExecStart=%h/.local/bin/voxcmd wake listen')"
check "the unit fetches the models first, ignoring a failed download" 1 "$(unit_line 'ExecStartPre=-%h/.local/bin/voxcmd wake listen --fetch-models')"
check "the unit does not restart a missing setup" 1 "$(unit_line 'RestartPreventExitStatus=78')"
check "the unit restarts a crash" 1 "$(unit_line 'Restart=on-failure')"
check "the unit keeps its start timeout for the model download" 1 "$(unit_line 'TimeoutStartSec=5min')"
check "the unit removes wake.json when it stops" 1 "$(grep -c '^ExecStopPost=.*wake.json$' "$unit_file" || true)"
check "the unit no longer runs Python" 0 "$(grep -c -i 'python\|voxcmd-wake$' "$unit_file" || true)"

# ---- voxcmd wake listen: the lifecycle, against stub pw-record, pactl and playerctl ------------------------------------
# The real listener binary runs in the background with stubs first on PATH, so the microphone is never opened: pw-record
# is a script that prints silence (or the committed clip of the word) and records its pid. It needs the two downloaded feature models.
real_home=$(getent passwd "$(id -u)" | cut -d: -f6)
feature_models="$real_home/.local/share/voxcmd-wake/models"
if [ ! -f "$feature_models/melspectrogram.onnx" ] || [ ! -f "$feature_models/embedding_model.onnx" ]; then
  printf 'skipped the listener lifecycle checks: the feature models are not in %s (voxcmd wake listen --fetch-models)\n' "$feature_models"
else
  listen_bin="$SANDBOX_DIR/listen-bin"
  pw_dir="$SANDBOX_DIR/pw"
  mkdir -p "$listen_bin" "$pw_dir"
  cat >"$listen_bin/pw-record" <<'STUB'
#!/bin/sh
# Stands in for the microphone. $SANDBOX_DIR/pw/mode: silence (the default), die (exit at once), clip (the committed
# clip of the word first) or run-in (the word and speech right after it). It writes silence in 80 ms frames after that,
# or, with $SANDBOX_DIR/pw/talking there, the same speech on and on.
d="$SANDBOX_DIR/pw"
echo "$$" >"$d/$$.pid"
printf '%s\n' "$*" >>"$d/args"
case "$(cat "$d/mode" 2>/dev/null)" in
die) exit 1 ;;
clip) cat "$d/clip.s16" ;;
run-in) cat "$d/word.s16" "$d/speech.s16" ;;
esac
while :; do
  if [ -e "$d/talking" ]; then head -c 2560 "$d/speech.s16"; else head -c 2560 /dev/zero; fi
  sleep 0.08
done
STUB
  cat >"$listen_bin/pactl" <<'STUB'
#!/bin/sh
# `pactl -f json list <what>`: no streams, or with $SANDBOX_DIR/pw/mic-busy one from another app.
if [ -e "$SANDBOX_DIR/pw/mic-busy" ]; then
  case "$4" in
  source-outputs) echo '[{"index":1,"source":1,"client":7,"properties":{"application.name":"zoom"}}]' ;;
  sources) echo '[{"index":1,"name":"alsa_input.mic","properties":{}}]' ;;
  *) echo '[]' ;;
  esac
else
  echo '[]'
fi
STUB
  cat >"$listen_bin/playerctl" <<'STUB'
#!/bin/sh
if [ -e "$SANDBOX_DIR/pw/playing" ]; then echo Playing; else echo Paused; fi
STUB
  cat >"$listen_bin/voxcmd-stub" <<'STUB'
#!/bin/sh
# The voxcmd the listener runs for the confirmation and the recording: logs each call, and answers the confirmation
# from $SANDBOX_DIR/pw/confirm-exit (0 wake word, 1 not, default 0). The clip arrives as stdin. A run-in's command is
# what $SANDBOX_DIR/pw/command says: began (and goes on for a while), alone, hang, or real (this checkout's wake-command
# with the fake voxtype above).
case "$1 $2" in
"internal wake-confirm")
  printf 'confirm %s stdin_bytes=%s stdin_head=%s\n' "$*" "$(wc -c </dev/stdin)" "$(head -c 4 /dev/stdin)" >>"$SANDBOX_DIR/pw/voxcmd-calls"
  # As long as a real one takes.
  sleep 0.4
  exit "$(cat "$SANDBOX_DIR/pw/confirm-exit" 2>/dev/null || echo 0)"
  ;;
"internal wake-command")
  echo "$$" >"$SANDBOX_DIR/pw/command.pid"
  what=$(cat "$SANDBOX_DIR/pw/command" 2>/dev/null)
  [ "$what" = real ] || cat >"$SANDBOX_DIR/pw/run-in.wav"
  printf 'command pick=%s\n' "$3" >>"$SANDBOX_DIR/pw/voxcmd-calls"
  case "$what" in
  began) printf b; exec sleep 3 ;;
  alone) exit 5 ;;
  hang) exec sleep 30 ;;
  real) PATH="$REAL_COMMAND_PATH" exec voxcmd "$@" ;;
  esac
  exit 1
  ;;
*) printf 'run %s\n' "$*" >>"$SANDBOX_DIR/pw/voxcmd-calls" ;;
esac
STUB
  chmod +x "$listen_bin"/*
  cp "$tests_dir/fixtures/wake/cortana.s16" "$pw_dir/clip.s16"
  # The word up to its trigger (frame 25), and 1.5 s of a tone paced as syllables, -15 dBFS.
  head -c $((26 * 2560)) "$pw_dir/clip.s16" >"$pw_dir/word.s16"
  python3 -I -c 'import array, math, sys
wave = [int(8000 * abs(math.sin(math.pi * 4 * i / 16000)) * math.sin(2 * math.pi * 180 * i / 16000)) for i in range(24000)]
array.array("h", wave).tofile(open(sys.argv[1], "wb"))' "$pw_dir/speech.s16"
  # The suite never reaches the microphone: refuse to go on if the stub is not what a start would run.
  [ "$(PATH="$listen_bin:$PATH" command -v pw-record)" = "$listen_bin/pw-record" ] || {
    echo 'wake lifecycle: the pw-record stub is not first on PATH, refusing to run a listener' >&2
    exit 1
  }
  wake_json="$XDG_RUNTIME_DIR/voxcmd/wake.json"
  voxtype_state="$XDG_RUNTIME_DIR/voxtype/state"
  session_json="$XDG_RUNTIME_DIR/voxcmd/session.json"
  mkdir -p "$XDG_RUNTIME_DIR/voxtype" "$XDG_RUNTIME_DIR/voxcmd"
  listener=""

  # start_listener [VAR=value...]: the listener in the background; its pid is $listener.
  start_listener() {
    rm -f "${wake_json:?}"
    env PATH="$listen_bin:$PATH" VOXCMD_WAKE_MODEL_DIR="$feature_models" VOXCMD_WAKE_VOXCMD="$listen_bin/voxcmd-stub" \
      "$@" voxcmd wake listen >"$pw_dir/listener.out" 2>&1 &
    listener=$!
  }
  # wait_for <seconds> <command...>: polls every 50 ms until the command succeeds.
  wait_for() {
    local limit="$1" started=$EPOCHREALTIME
    shift
    while ! "$@" 2>/dev/null; do
      [ "$(awk -v now="$EPOCHREALTIME" -v then="$started" -v limit="$limit" 'BEGIN { print (now - then < limit) }')" = 1 ] || return 1
      sleep 0.05
    done
  }
  wake_field() { jq -r ".$1 // \"none\"" "$wake_json" 2>/dev/null || echo unreadable; }
  armed() { [ "$(wake_field state)" = armed ]; }
  paused_for() { [ "$(wake_field state)" = paused ] && [ "$(wake_field reason)" = "$1" ]; }
  # Live pw-record stubs: a pid file whose process still exists and is not a zombie.
  live_stubs() {
    local count=0 file pid state
    for file in "$pw_dir"/*.pid; do
      [ -e "$file" ] || continue
      pid=$(basename "$file" .pid)
      state=$(awk '{ sub(/^.*\) /, ""); print substr($0, 1, 1) }' "/proc/$pid/stat" 2>/dev/null || true)
      if [ -n "$state" ] && [ "$state" != Z ]; then count=$((count + 1)); fi
    done
    echo "$count"
  }
  last_stub() { find "$pw_dir" -name '*.pid' -printf '%T@ %f\n' | sort -n | tail -n 1 | sed 's/^[^ ]* //; s/\.pid$//'; }
  stub_gone() { [ ! -e "/proc/$1" ]; }
  stop_listener() {
    if [ -n "$listener" ]; then
      kill -TERM "$listener" 2>/dev/null || true
      wait "$listener" 2>/dev/null || true
    fi
    listener=""
  }
  reset_stubs() {
    stop_listener
    rm -f "${pw_dir:?}"/*.pid "${pw_dir:?}/args" "${pw_dir:?}/mode" "${pw_dir:?}/mic-busy" "${pw_dir:?}/playing" \
      "${pw_dir:?}/voxcmd-calls" "${pw_dir:?}/confirm-exit" "${pw_dir:?}/talking" "${pw_dir:?}/command" \
      "${pw_dir:?}/command.pid" "${pw_dir:?}/run-in.wav" "${voxtype_state:?}" "${session_json:?}"
  }
  cleanup_listener() {
    stop_listener
    local file
    for file in "$pw_dir"/*.pid; do
      if [ -e "$file" ]; then kill "$(basename "$file" .pid)" 2>/dev/null || true; fi
    done
    return 0
  }
  trap cleanup_listener EXIT

  # Unit start: wake.json holds the listener's own pid and a state within 2 s, and pw-record gets the tagged raw arguments.
  reset_stubs
  start_listener
  wait_for 2 armed || true
  check "the first state is written within 2 s, with the listener's own pid" "$listener armed" "$(wake_field pid) $(wake_field state)"
  check "no reason while armed" none "$(wake_field reason)"
  check "pw-record gets the tag and the raw 16 kHz mono s16 arguments" \
    '-P { voxcmd.tag = "wake" } --rate 16000 --channels 1 --format s16 --raw -' "$(head -n 1 "$pw_dir/args")"

  # Stop: SIGTERM kills pw-record, leaves wake.json readable with the pid, and exits 0.
  stub=$(last_stub)
  kill -TERM "$listener"
  status=0
  wait "$listener" || status=$?
  listener=""
  check "SIGTERM exits 0" 0 "$status"
  check "SIGTERM leaves no pw-record" 1 "$(wait_for 2 stub_gone "$stub" && echo 1 || echo 0)"
  check "wake.json is still whole after the stop" armed "$(wake_field state)"

  # Restart: start, stop, start again: one pw-record runs.
  reset_stubs
  start_listener
  wait_for 2 armed || true
  stop_listener
  start_listener
  wait_for 2 armed || true
  check "a restart runs exactly one pw-record" 1 "$(live_stubs)"
  check "out of the two that were started" 2 "$(find "$pw_dir" -name '*.pid' | wc -l)"

  # SIGKILL: no cleanup runs, so PR_SET_PDEATHSIG has to end pw-record.
  reset_stubs
  start_listener
  wait_for 2 armed || true
  stub=$(last_stub)
  kill -KILL "$listener"
  wait "$listener" 2>/dev/null || true
  listener=""
  check "SIGKILL of the listener ends pw-record" 1 "$(wait_for 2 stub_gone "$stub" && echo 1 || echo 0)"

  # Pause releases the microphone, resume takes it again.
  reset_stubs
  start_listener
  wait_for 2 armed || true
  stub=$(last_stub)
  printf 'recording\n' >"$voxtype_state"
  check "voxtype recording pauses with its reason within 1.5 s" 1 "$(wait_for 1.5 paused_for voxtype_recording && echo 1 || echo 0)"
  check "and pw-record is gone, not even a zombie" 1 "$(wait_for 1.5 stub_gone "$stub" && echo 1 || echo 0)"
  check "so no stream is open" 0 "$(live_stubs)"
  sleep 1
  check "a paused listener starts no stream" 1 "$(wc -l <"$pw_dir/args")"
  printf 'idle\n' >"$voxtype_state"
  check "idle again: armed within 3 s" 1 "$(wait_for 3 armed && echo 1 || echo 0)"
  check "with a new pw-record" 1 "$(live_stubs)"
  check "and no reason left in wake.json" none "$(wake_field reason)"

  # The other pause checks.
  touch "$pw_dir/mic-busy"
  check "another app recording pauses with mic_in_use" 1 "$(wait_for 3 paused_for mic_in_use && echo 1 || echo 0)"
  check "and releases the stream" 0 "$(live_stubs)"
  rm -f "${pw_dir:?}/mic-busy"
  check "which ends when the app stops" 1 "$(wait_for 3 armed && echo 1 || echo 0)"
  owner_start=$(awk '{ sub(/^.*\) /, ""); print $20 }' "/proc/$$/stat")
  printf '{"owner": %s, "owner_start": "%s"}\n' "$$" "$owner_start" >"$session_json"
  check "an open voice session pauses" 1 "$(wait_for 3 paused_for session_open && echo 1 || echo 0)"
  rm -f "${session_json:?}"
  check "which ends with the session" 1 "$(wait_for 3 armed && echo 1 || echo 0)"
  reset_stubs
  start_listener VOXCMD_WAKE_PAUSE_FOR_MEDIA=1
  wait_for 2 armed || true
  touch "$pw_dir/playing"
  check "media playing pauses when asked to" 1 "$(wait_for 3 paused_for media_playing && echo 1 || echo 0)"
  reset_stubs
  touch "$pw_dir/mic-busy"
  start_listener VOXCMD_WAKE_PAUSE_FOR_MIC=0
  wait_for 2 armed || true
  sleep 1.5
  check "another app recording does not pause when switched off" armed "$(wake_field state)"

  # pw-record dies: the listener stays up, never claims a stream it lacks, and restarts it after 1 s, then 2 s.
  reset_stubs
  echo die >"$pw_dir/mode"
  start_listener
  sleep 3.6
  check "a dying pw-record leaves the listener running" 1 "$(kill -0 "$listener" 2>/dev/null && echo 1 || echo 0)"
  check "paused, and not for a pause check" "paused none" "$(wake_field state) $(wake_field reason)"
  check "restarted at 0 s, 1 s and 3 s" 3 "$(wc -l <"$pw_dir/args")"
  echo silence >"$pw_dir/mode"
  check "a pw-record that works again arms it" 1 "$(wait_for 5 armed && echo 1 || echo 0)"

  # A trigger: the stub's clip says the word, which fires at the default level, and the confirmation gets the last 2 s as
  # a WAV on stdin. `listen --start-only` runs only on a yes.
  unset VOXCMD_WAKE_SENSITIVITY VOXCMD_WAKE_THRESHOLD VOXCMD_WAKE_FRAMES
  for answer in 0 1; do
    reset_stubs
    echo clip >"$pw_dir/mode"
    echo "$answer" >"$pw_dir/confirm-exit"
    start_listener
    wait_for 8 grep -q '^confirm' "$pw_dir/voxcmd-calls" || true
    sleep 0.9
    check "a trigger is confirmed once, on /dev/stdin, with the 2 s WAV (answer $answer)" \
      "confirm internal wake-confirm /dev/stdin stdin_bytes=64044 stdin_head=RIFF" "$(grep '^confirm' "$pw_dir/voxcmd-calls" | head -n 1)"
    check "listen --start-only runs only on a yes (answer $answer)" "$((1 - answer))" "$(grep -c '^run listen --start-only$' "$pw_dir/voxcmd-calls")"
  done
  reset_stubs

  # A run-in: speech right after the word. The listener records on to the pause and hands it to wake-command.
  ready() { [ "$(wake_field state)" = ready ]; }
  not_ready() { ! ready; }
  command_calls() { grep -c '^command ' "$pw_dir/voxcmd-calls" 2>/dev/null || true; }
  listen_calls() { grep -c '^run listen --start-only$' "$pw_dir/voxcmd-calls" 2>/dev/null || true; }
  asked_for_command() { [ "$(command_calls)" -ge 1 ]; }
  asked_for_listen() { [ "$(listen_calls)" -ge 1 ]; }
  alive() { [ "$(awk '{ sub(/^.*\) /, ""); print substr($0, 1, 1) }' "/proc/$1/stat" 2>/dev/null || echo Z)" != Z ]; }
  dead() { ! alive "$1"; }
  discard_flags() { find "$XDG_RUNTIME_DIR/voxcmd" -name 'discard.*' | wc -l; }
  no_flags() { [ "$(discard_flags)" = 0 ]; }
  # run_in <what the command does> [VAR=value...]: a listener that hears one.
  run_in() {
    reset_stubs
    echo run-in >"$pw_dir/mode"
    echo "$1" >"$pw_dir/command"
    shift
    start_listener "$@"
  }

  run_in began
  check "ready shows during the capture" 1 "$(wait_for 8 ready && echo 1 || echo 0)"
  check "until the pause, when the command is asked for" 1 "$(wait_for 5 asked_for_command && echo 1 || echo 0)"
  check "with no open pick, and once" "1 command pick=-" "$(command_calls) $(grep '^command ' "$pw_dir/voxcmd-calls")"
  check "armed again" 1 "$(wait_for 1 armed && echo 1 || echo 0)"
  sleep 0.3
  check "voxtype records nothing" 0 "$(listen_calls)"
  # 2 s of ring (25 frames), 1.5 s of speech and a second of pause, to a frame or two.
  check "the WAV holds the ring, the speech and the pause" "RIFF 1" \
    "$(head -c 4 "$pw_dir/run-in.wav") $(awk -v bytes="$(wc -c <"$pw_dir/run-in.wav")" 'BEGIN { secs = (bytes - 44) / 32000; print (secs > 4.3 && secs < 4.9) }')"
  check "the ring and what followed are whole and in order" 1 "$(python3 -I -c 'import sys
wav, word, speech = (open(name, "rb").read() for name in sys.argv[1:])
print(int(wav[44:].startswith(word[-25 * 2560:] + speech)))' "$pw_dir/run-in.wav" "$pw_dir/word.s16" "$pw_dir/speech.s16")"
  command_pid=$(cat "$pw_dir/command.pid")
  stop_listener
  check "a stop leaves a command that began running" 1 "$(alive "$command_pid" && echo 1 || echo 0)"
  kill "$command_pid" 2>/dev/null || true

  run_in alone
  check "the wake word alone falls back to the recording" 1 "$(wait_for 12 asked_for_listen && echo 1 || echo 0)"
  sleep 0.5
  check "once" 1 "$(listen_calls)"

  run_in hang
  wait_for 12 asked_for_command || true
  command_pid=$(cat "$pw_dir/command.pid")
  kill -TERM "$listener"
  status=0
  wait "$listener" || status=$?
  listener=""
  check "a stop exits 0 with the child under way" 0 "$status"
  check "and ends it before it begins" 1 "$(dead "$command_pid" && echo 1 || echo 0)"

  run_in hang
  wait_for 12 asked_for_command || true
  command_pid=$(cat "$pw_dir/command.pid")
  voxcmd stop
  check "Stop Voice ends the child" 1 "$(wait_for 2 dead "$command_pid" && echo 1 || echo 0)"
  check "and leaves the listener armed" "1 armed" "$(alive "$listener" && echo 1 || echo 0) $(wake_field state)"
  check "with no flag left" 0 "$(wait_for 2 no_flags && discard_flags)"
  sleep 0.5
  check "and nothing recorded" 0 "$(listen_calls)"

  run_in began
  touch "$pw_dir/talking"
  check "a capture is under way" 1 "$(wait_for 8 ready && echo 1 || echo 0)"
  voxcmd stop
  check "Stop Voice drops a capture" 1 "$(wait_for 2 armed && echo 1 || echo 0)"
  rm -f "${pw_dir:?}/talking"
  sleep 1.5
  check "for good" "0 0" "$(command_calls) $(listen_calls)"

  run_in began
  touch "$pw_dir/talking"
  check "a capture is under way" 1 "$(wait_for 8 ready && echo 1 || echo 0)"
  stub=$(last_stub)
  printf 'recording\n' >"$voxtype_state"
  check "the voice key drops a capture" 1 "$(wait_for 2 paused_for voxtype_recording && echo 1 || echo 0)"
  check "and has the microphone" 1 "$(wait_for 2 stub_gone "$stub" && echo 1 || echo 0)"
  rm -f "${pw_dir:?}/talking" "${pw_dir:?}/mode"
  printf 'idle\n' >"$voxtype_state"
  wait_for 3 armed || true
  sleep 1.5
  check "for good" "0 0" "$(command_calls) $(listen_calls)"

  # All of it: the real wake-command with the fake voxtype, the debug log on.
  rm -f "$debug_log"
  reset_calls
  run_in real VOXCMD_DEBUG=1 "REAL_COMMAND_PATH=$transcribe_dir:$voxtype_package_bin:$PATH" "FAKE_TRANSCRIPT=Cortana, mute."
  check "a run-in runs its command" 1 "$(wait_for 15 grep -q 'wake command: Ran' "$debug_log" && echo 1 || echo 0)"
  check "from the recording on stdin" 1 "$(calls | grep -c '^voxtype transcribe /dev/stdin riff=RIFF$')"
  rm -f "$debug_log"
  reset_calls
  run_in real VOXCMD_DEBUG=1 "REAL_COMMAND_PATH=$transcribe_dir:$voxtype_package_bin:$PATH" "FAKE_TRANSCRIPT=Cortana, my secret plans."
  wait_for 15 grep -q 'wake: run-in exit Some(1)' "$debug_log" || true
  check "words that match nothing start no recording" 0 "$(listen_calls)"
  check "leave no toast" 0 "$(calls | grep -c '^notify-send')"
  check "and are in no file" "" "$(find "$SANDBOX_DIR/calls.log" "$XDG_RUNTIME_DIR" "$XDG_STATE_HOME" "$pw_dir" -type f -exec grep -il 'secret' {} + 2>/dev/null)"
  check "though they were heard" 1 "$(grep -c 'wake command: NothingToRun' "$debug_log")"
  reset_stubs

  # Missing setup: exit 78 at once, and a failed download is an error, not a hang.
  empty_models="$SANDBOX_DIR/no-models"
  mkdir -p "$empty_models"
  status=0
  VOXCMD_WAKE_MODEL_DIR="$empty_models" voxcmd wake listen 2>"$pw_dir/missing.err" || status=$?
  check "no models exits 78" 78 "$status"
  check "and says which" 1 "$(grep -c 'melspectrogram.onnx is not in' "$pw_dir/missing.err")"
  check "and never started a stream" 0 "$(find "$pw_dir" -name '*.pid' | wc -l)"
  status=0
  VOXCMD_WAKE_MODEL_DIR="$empty_models" VOXCMD_WAKE_MODEL_URL="http://127.0.0.1:1/" voxcmd wake listen --fetch-models 2>/dev/null || status=$?
  check "a failed download exits 1" 1 "$status"
  status=0
  VOXCMD_WAKE_SENSITIVITY=loud voxcmd wake listen 2>/dev/null || status=$?
  check "a bad environment setting exits 78" 78 "$status"
  cleanup_listener
  trap - EXIT
fi

if [ "$failures" -gt 0 ]; then
  printf '%d of %d wake checks failed\n' "$failures" "$total"
  exit 1
fi
printf '%d wake checks passed\n' "$total"
