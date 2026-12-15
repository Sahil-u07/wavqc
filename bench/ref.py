"""NumPy reference for wavqc: same per-window stats, used for checking and timing.

This is the fastest of three NumPy versions I tried (int64 cast, float64 + einsum,
int32 + einsum), so the comparison is against reasonable NumPy, not a slow one.
"""
import wave

import numpy as np


def load(path):
    with wave.open(path, "rb") as w:
        return np.frombuffer(w.readframes(w.getnframes()), dtype="<i2"), w.getframerate()


def _stats(block, clip_level):
    b32 = block.astype(np.int32)
    sums = block.sum(axis=1, dtype=np.int64)
    sq = np.einsum("ij,ij->i", b32, b32, dtype=np.int64)
    clip = np.count_nonzero(np.abs(b32) >= clip_level, axis=1)
    return clip, sums, sq


def window_stats(x, window, clip_level):
    """Per window: clipped count, mean, rms. The last window may be shorter."""
    n_full = len(x) // window
    clip, sums, sq = _stats(x[: n_full * window].reshape(n_full, window), clip_level)
    counts = np.full(n_full, window)
    tail = x[n_full * window :]
    if len(tail):
        c, s, q = _stats(tail.reshape(1, -1), clip_level)
        clip, sums, sq = np.append(clip, c), np.append(sums, s), np.append(sq, q)
        counts = np.append(counts, len(tail))
    return clip, sums / counts, np.sqrt(sq / counts)
