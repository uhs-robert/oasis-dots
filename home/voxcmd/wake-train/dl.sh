#!/usr/bin/env bash
# Public downloads of the synthetic-only recipe into $WORK_DIR/dl (about 3 GB; licenses in MANIFEST.md). Resumable.
# Each source is pinned to the revision (or release) the model was built from.
set -euo pipefail # a failed download or checksum stops the run
here=$(cd "$(dirname "$0")" && pwd)
source "$here/env.sh"
d=$WORK_DIR/dl
hf=https://huggingface.co
mkdir -p "$d"/{kokoro/voices,piper,libri,ami}
k=$hf/onnx-community/Kokoro-82M-v1.0-ONNX-timestamped/resolve/dd4401a9add81ac692d20e240d22ec9dda82cc29
wget -c -q -P "$d/kokoro" "$k/onnx/model.onnx" "$k/tokenizer.json" "$k/config.json"
for v in af_alloy af_aoede af_bella af_heart af_jessica af_kore af_nicole af_nova af_river af_sarah af_sky am_adam am_echo am_eric am_fenrir am_liam am_michael am_onyx am_puck am_santa bf_alice bf_emma bf_isabella bf_lily bm_daniel bm_fable bm_george bm_lewis ef_dora em_alex em_santa ff_siwis hf_alpha hf_beta hm_omega hm_psi if_sara im_nicola pf_dora pm_alex pm_santa; do
  wget -c -q -P "$d/kokoro/voices" "$k/voices/$v.bin"
done
p=$hf/rhasspy/piper-voices/resolve/a2a2ad2739cb8a08e4fca97d6d08cd635d8333b7/en
for v in en_GB/vctk/medium en_GB/aru/medium en_US/kristin/medium en_US/john/medium en_US/norman/medium en_GB/cori/medium en_GB/alba/medium en_US/joe/medium en_US/sam/medium en_US/ljspeech/medium; do
  n=$(echo "$v" | tr / -)
  wget -c -q -P "$d/piper" "$p/$v/$n.onnx" "$p/$v/$n.onnx.json"
  wget -c -q -O "$d/piper/$n.MODEL_CARD" "$p/$v/MODEL_CARD"
done
for s in dev-clean test-clean; do wget -c -q -P "$d/libri" "https://www.openslr.org/resources/12/$s.tar.gz"; done
(cd "$d/libri" && echo "76f87d090650617fca0cac8f88b9416e0ebf80350acb97b343a85fa903728ab3  dev-clean.tar.gz
39fde525e59672dc6d1551919b1478f724438a95aa55f874b576be21967e6c23  test-clean.tar.gz" | sha256sum -c -)
n=$(find "$d/kokoro/voices" -name '*.bin' | wc -l)
[ "$n" -eq 41 ] || {
  echo "dl.sh: expected 41 Kokoro voices, found $n" >&2
  exit 1
}
n=$(find "$d/piper" -name '*.onnx' | wc -l)
[ "$n" -eq 10 ] || {
  echo "dl.sh: expected 10 Piper voices, found $n" >&2
  exit 1
}
echo ok >"$d/done"
