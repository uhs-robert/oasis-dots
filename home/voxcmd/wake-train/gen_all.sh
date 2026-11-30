#!/usr/bin/env bash
# The TTS pools: three engine groups run side by side on one GPU, each writing gen/<engine>_<pool>.npz in $WORK_DIR.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/env.sh"
cd "$WORK_DIR" || exit 1
mkdir -p gen
(for v in en_GB-aru-medium:2500 en_US-kristin-medium:1200 en_US-john-medium:1500 en_GB-cori-medium:800 en_GB-alba-medium:800 en_US-ljspeech-medium:800; do python "$here/gen_tts.py" "piper:${v%%:*}" train "${v##*:}"; done) &
pids=($!)
(
  python "$here/gen_tts.py" piper:en_GB-vctk-medium dev 900
  for v in joe sam norman; do python "$here/gen_tts.py" "piper:en_US-$v-medium" dev 250; done
) &
pids+=($!)
(
  python "$here/gen_tts.py" kokoro dev 600
  python "$here/gen_tts.py" kokoro train 9000
) &
pids+=($!)
status=0
python "$here/gen_tts.py" libritts train 30000 || status=1
python "$here/gen_tts.py" libritts dev 800 || status=1
# `wait` with no pid returns 0 whatever the jobs did, so each one is waited for by pid.
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
[ "$status" -eq 0 ] || {
  echo "gen_all.sh: a TTS job failed" >&2
  exit 1
}
n=$(find gen -name '*_train.npz' | wc -l)
[ "$n" -ge 8 ] || {
  echo "gen_all.sh: expected 8 train pools, found $n" >&2
  exit 1
}
n=$(find gen -name '*_dev.npz' | wc -l)
[ "$n" -ge 6 ] || {
  echo "gen_all.sh: expected 6 dev pools, found $n" >&2
  exit 1
}
echo ok >gen/done
