"""16 kHz wav reading for the recipe scripts."""
from pathlib import Path

import numpy as np
import scipy.io.wavfile
import scipy.signal

SAMPLE_RATE = 16000


def read_wav_16k(path: Path) -> np.ndarray:
    """Float32 mono samples in -1..1 at 16 kHz."""
    rate, data = scipy.io.wavfile.read(path)
    samples = data.astype(np.float32) / 32768.0
    if samples.ndim > 1:
        samples = samples.mean(axis=1)
    if rate != SAMPLE_RATE:
        gcd = np.gcd(rate, SAMPLE_RATE)
        samples = scipy.signal.resample_poly(samples, SAMPLE_RATE // gcd, rate // gcd).astype(np.float32)
    return samples
