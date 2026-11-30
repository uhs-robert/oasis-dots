#!/usr/bin/env bash
# The TTS pools: three engine groups run side by side on one GPU, each writing gen/<engine>_<pool>.npz in $WORK_DIR.
here=$(cd "$(dirname "$0")" && pwd)
source "$here/env.sh"
cd "$WORK_DIR" || exit 1
mkdir -p gen
(for v in en_GB-aru-medium:2500 en_US-kristin-medium:1200 en_US-john-medium:1500 en_GB-cori-medium:800 en_GB-alba-medium:800 en_US-ljspeech-medium:800; do python "$here/gen_tts.py" "piper:${v%%:*}" train "${v##*:}"; done) &
(
  python "$here/gen_tts.py" piper:en_GB-vctk-medium dev 900
  for v in joe sam norman; do python "$here/gen_tts.py" "piper:en_US-$v-medium" dev 250; done
) &
(
  python "$here/gen_tts.py" kokoro dev 600
  python "$here/gen_tts.py" kokoro train 9000
) &
python "$here/gen_tts.py" libritts train 30000
python "$here/gen_tts.py" libritts dev 800
wait
echo ok >gen/done
