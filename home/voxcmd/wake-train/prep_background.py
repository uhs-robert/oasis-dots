"""Converts AudioSet parquet shards to 16 kHz mono 16-bit wav files, the background-noise folder of the recipe.

    python -I prep_background.py <out_dir> <shard.parquet> [<shard.parquet> ...]
"""
import io
import sys
from pathlib import Path

import numpy as np
import pyarrow.parquet as pq
import scipy.io.wavfile
import scipy.signal
import soundfile


def main(out_dir: str, shards: list[str]) -> None:
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    written = 0
    for shard in shards:
        parquet = pq.ParquetFile(shard)
        for group in range(parquet.num_row_groups):
            for row in parquet.read_row_group(group, columns=["video_id", "audio"]).to_pylist():
                samples, rate = soundfile.read(io.BytesIO(row["audio"]["bytes"]), dtype="float32", always_2d=True)
                mono = samples.mean(axis=1)
                if rate != 16000:
                    gcd = np.gcd(rate, 16000)
                    mono = scipy.signal.resample_poly(mono, 16000 // gcd, rate // gcd)
                pcm = (np.clip(mono, -1, 1) * 32767).astype(np.int16)
                scipy.io.wavfile.write(out / f"{row['video_id']}.wav", 16000, pcm)
                written += 1
    print(f"{written} clips -> {out}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2:])
