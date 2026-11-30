#!/usr/bin/env bash
# Downloads the public training data into $TRAIN_ROOT/data (about 19.5 GB). Resumable: rerun after an interruption.
# Run after setup_env.sh. Every Hugging Face source is pinned to a revision. See MANIFEST.md for sources and sizes.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/env.sh"
data="$TRAIN_ROOT/data"
hf=https://huggingface.co/datasets
mkdir -p "$data"/{features,audioset_parquet,mit_rirs,piper}

wget -c -q -P "$data/features" "$hf/davidscripka/openwakeword_features/resolve/985bf1b47e7f19c07741af82bfe32d5a9dc56096/validation_set_features.npy"
wget -c -q -P "$data/features" "$hf/davidscripka/openwakeword_features/resolve/985bf1b47e7f19c07741af82bfe32d5a9dc56096/openwakeword_features_ACAV100M_2000_hrs_16bit.npy"

for shard in 02 09; do
  wget -c -q -O "$data/audioset_parquet/bal_train_$shard.parquet" "$hf/agkphysics/AudioSet/resolve/0c609e8302cf139307f639c57652032af0a88041/data/bal_train/$shard.parquet"
done
python "$here/prep_background.py" "$data/background_16k" "$data"/audioset_parquet/*.parquet

curl -s "https://huggingface.co/api/datasets/davidscripka/MIT_environmental_impulse_responses/tree/b824a1ef2821f112fda0b9cb26e4278c62b425bb/16khz" |
  python -c "import json,sys; [print(x['path']) for x in json.load(sys.stdin)]" |
  while read -r path; do
    curl -sfL -o "$data/mit_rirs/$(basename "$path")" "$hf/davidscripka/MIT_environmental_impulse_responses/resolve/b824a1ef2821f112fda0b9cb26e4278c62b425bb/$path"
  done

wget -c -q -O "$data/piper/en_US-libritts_r-medium.pt" https://github.com/rhasspy/piper-sample-generator/releases/download/v2.0.0/en_US-libritts_r-medium.pt
cp "$TRAIN_ROOT/src/piper-sample-generator/models/en_US-libritts_r-medium.pt.json" "$data/piper/"

echo "721a66d0682c65a1b5c1da0aa109409cede1d20e28b15235c344b000cbb7654f  $data/features/openwakeword_features_ACAV100M_2000_hrs_16bit.npy
a56a8a0f8e0efb91900acc6de4c0cdf4c564842e8475a7d49b36c039e17a690f  $data/features/validation_set_features.npy
e95ee53770bf598c354a6e6dbfc95ccb259aeeb501d35a86be8a767429ab0ff6  $data/piper/en_US-libritts_r-medium.pt" | sha256sum -c -
