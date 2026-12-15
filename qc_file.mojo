"""Run QC on one WAV file and write a JSON manifest.

mojo run -I src qc_file.mojo <file.wav> [expected_sha256] [manifest.json]
"""
from std.python import Python, PythonObject
from std.sys import argv
from std.time import perf_counter_ns
from wavqc import QcParams, flags, read_wav, scan


def main() raises:
    var args = argv()
    if len(args) < 2:
        raise Error(
            "usage: qc_file.mojo <file.wav> [expected_sha256] [manifest.json]"
        )
    var path = String(args[1])
    var expected = String(args[2]) if len(args) > 2 else String("")
    var out_path = String(args[3]) if len(args) > 3 else String("manifest.json")

    var hashlib = Python.import_module("hashlib")
    var json = Python.import_module("json")
    var os = Python.import_module("os")

    var t0 = perf_counter_ns()
    var wav = read_wav(path)
    var t1 = perf_counter_ns()
    var p = QcParams.defaults()
    var windows = scan(wav.samples(), wav.n_samples, wav.sample_rate, p)
    var t2 = perf_counter_ns()

    var digest = String(
        hashlib.sha256(Python.evaluate("open")(path, "rb").read()).hexdigest()
    )
    var verified = expected != "" and digest == expected
    if expected != "" and not verified:
        raise Error(
            "checksum mismatch: got " + digest + ", expected " + expected
        )

    var flagged = Python.list()
    var by_flag = Python.dict()
    for i in range(len(windows)):
        var f = flags(windows[i], p)
        if len(f) == 0:
            continue
        var names = Python.list()
        for name in f:
            names.append(name)
            by_flag[name] = by_flag.get(name, 0) + 1
        var entry = Python.dict()
        entry["index"] = i
        entry["start_s"] = Float64(windows[i].start) / Float64(wav.sample_rate)
        entry["samples"] = windows[i].count
        entry["flags"] = names
        entry["rms"] = windows[i].rms
        entry["mean"] = windows[i].mean
        entry["clipped_samples"] = windows[i].clipped
        flagged.append(entry)

    var source = Python.dict()
    source["file"] = os.path.basename(path)
    source["sha256"] = digest
    source["expected_sha256"] = expected if expected != "" else PythonObject(
        None
    )
    source["checksum_verified"] = verified

    var params = Python.dict()
    params["window_seconds"] = 1
    params["clip_level"] = p.clip_level
    params["max_clip_fraction"] = p.max_clip_fraction
    params["min_rms"] = p.min_rms
    params["max_abs_mean"] = p.max_abs_mean

    var summary = Python.dict()
    summary["sample_rate"] = wav.sample_rate
    summary["samples"] = wav.n_samples
    summary["duration_s"] = Float64(wav.n_samples) / Float64(wav.sample_rate)
    summary["windows"] = len(windows)
    summary["flagged"] = len(flagged)
    summary["kept"] = len(windows) - Int(py=len(flagged))
    summary["by_flag"] = by_flag

    var manifest = Python.dict()
    manifest["tool"] = "wavqc 0.1.0 (Mojo)"
    manifest["source"] = source
    manifest["params"] = params
    manifest["summary"] = summary
    manifest["flagged_windows"] = flagged
    var fh = Python.evaluate("open")(out_path, "w")
    json.dump(manifest, fh, indent=2)
    fh.close()

    print(
        "file:",
        source["file"],
        " rate:",
        wav.sample_rate,
        "Hz  samples:",
        wav.n_samples,
    )
    print(
        "sha256:",
        digest,
        "(verified)" if verified else "(no expected checksum given)",
    )
    print(
        "windows:",
        len(windows),
        " flagged:",
        Int(py=len(flagged)),
        " by flag:",
        by_flag,
    )
    print(
        "read:", Float64(t1 - t0) / 1e6, "ms  qc:", Float64(t2 - t1) / 1e6, "ms"
    )
    print("manifest:", out_path)
