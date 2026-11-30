"""python mine.py <model.onnx> <out.npz> <n>: the highest scoring ACAV rows (training negatives) for oversampling."""
import sys, heapq, onnx, torch
from onnx import numpy_helper as nh
from lib import *
h = Head(sys.argv[1]); A = np.load(ROOT / "data/features/openwakeword_features_ACAV100M_2000_hrs_16bit.npy", mmap_mode="r")
n = int(sys.argv[3]); S = np.empty(len(A), np.float32)
for i in range(0, len(A), 65536):
    S[i:i + 65536] = h.windows(A[i:i + 65536].astype(np.float32))
top = np.sort(np.argpartition(-S, n)[:n]); np.savez(sys.argv[2], X=A[top], S=S[top]); print("kept", n, "score range", S[top].min(), np.median(S[top]), S.max(), "over .5", (S > .5).sum(), "over .9", (S > .9).sum())
