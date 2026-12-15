"""Mojo vs NumPy on the same file: checks per-window results match, then times both.

mojo run -I src bench/bench.mojo <file.wav>
"""
from std.python import Python
from std.sys import argv
from std.time import perf_counter_ns
from wavqc import QcParams, read_wav, scan


def main() raises:
    var path = String(argv()[1])
    Python.add_to_path("bench")
    var npref = Python.import_module("ref")
    var time = Python.import_module("time")
    var p = QcParams.defaults()

    var best_read = Float64(1e18)
    var best_mojo = Float64(1e18)
    for _ in range(5):
        var t0 = perf_counter_ns()
        var wav = read_wav(path)
        var t1 = perf_counter_ns()
        var w = scan(wav.samples(), wav.n_samples, wav.sample_rate, p)
        var t2 = perf_counter_ns()
        best_read = min(best_read, Float64(t1 - t0) / 1e6)
        best_mojo = min(best_mojo, Float64(t2 - t1) / 1e6)
        _ = w^

    var best_np_read = Float64(1e18)
    var best_np = Float64(1e18)
    var loaded = npref.load(path)
    var stats = npref.window_stats(loaded[0], loaded[1], p.clip_level)
    for _ in range(5):
        var a = time.perf_counter_ns()
        loaded = npref.load(path)
        var b = time.perf_counter_ns()
        stats = npref.window_stats(loaded[0], loaded[1], p.clip_level)
        var c = time.perf_counter_ns()
        best_np_read = min(best_np_read, Float64(py=b - a) / 1e6)
        best_np = min(best_np, Float64(py=c - b) / 1e6)

    # Same answers, window by window.
    var wav = read_wav(path)
    var w = scan(wav.samples(), wav.n_samples, wav.sample_rate, p)
    if len(w) != Int(py=len(stats[0])):
        raise Error("window count differs")
    for i in range(len(w)):
        if w[i].clipped != Int(py=stats[0][i]):
            raise Error("clipped count differs at window " + String(i))
        if (
            abs(w[i].mean - Float64(py=stats[1][i])) > 1e-9
            or abs(w[i].rms - Float64(py=stats[2][i])) > 1e-9
        ):
            raise Error("mean or rms differs at window " + String(i))

    print("samples:", wav.n_samples, " windows:", len(w), " (all match NumPy)")
    print(
        "read  Mojo:",
        best_read,
        "ms   NumPy (wave + frombuffer):",
        best_np_read,
        "ms",
    )
    print(
        "QC    Mojo SIMD:",
        best_mojo,
        "ms   NumPy:",
        best_np,
        "ms   (best of 5)",
    )
