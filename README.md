# wavqc

Quality control for Arctic hydrophone recordings, written in Mojo. It reads a WAV file, checks it in one-second windows for clipping, dead or silent stretches and DC offset, verifies the file against the SHA-256 the archive publishes, and writes a JSON manifest of what it kept and what it flagged.

On a real 10-minute Bering Strait recording (9.8M samples), the QC pass takes 4.0 ms in Mojo and 40.2 ms in NumPy, with identical results for all 600 windows.

I built this as the code challenge for the Mojito idea in Alaska's GSoC 2027 ideas list. It lives in its own repo, separate from [Mojito](https://github.com/KathiraveluLab/Mojito).

## Why acoustic WAV

The NSF Arctic Data Center holds about 147,000 WAV files from passive acoustic moorings (Bering Strait, Beaufort Sea, Davis Strait and others), around 2.2 TB in total. The ones I checked are all 16-bit PCM mono, but the sample rate depends on the station:

| Dataset | Sample rate | File length |
|---|---|---|
| Bering Strait A2W | 16,384 Hz | 10 min |
| Beaufort Sea AON | 8,192 Hz | 10 min |
| Davis Strait C6 | 5,000 Hz | 12 min |

So the reader takes the rate from each file's header instead of assuming one. Because the format is a header followed by raw int16 samples, the reader is plain Mojo with no Python on the data path. Python is only used for hashing and writing JSON.

## Run it

Needs Linux, or macOS on Apple Silicon. Mojo has no Windows build, but WSL works.

```bash
pixi install
pixi run test        # 10 tests
./fetch_sample.sh    # downloads one 10-min recording (19.7 MB) and checks its SHA-256
pixi run qc data/120924_110000_AU_BS02.wav c28664420c5d6ba6694b48bffa2f11defc2d24f94317e32fc7baf48bb69e0b9e manifest.json
pixi run bench data/120924_110000_AU_BS02.wav
```

Output on that file:

```
file: 120924_110000_AU_BS02.wav  rate: 16384 Hz  samples: 9830400
sha256: c28664420c5d6ba6694b48bffa2f11defc2d24f94317e32fc7baf48bb69e0b9e (verified)
windows: 600  flagged: 0  by flag: {}
```

## What it checks

Each one-second window gets a sample count, the number of clipped samples, its mean and its RMS. A window is flagged as:

- `clipped` if more than 0.1% of its samples are at full scale
- `silent` if RMS is below 1, which is what a dead channel looks like
- `dc_offset` if the mean is beyond ±1000

The last window can be shorter than a second. The thresholds are starting points and aren't tuned for any instrument.

## Manifest

`manifest.json` records where the data came from and what QC did to it. Trimmed example from a test file with three planted faults:

```json
{
  "tool": "wavqc 0.1.0 (Mojo)",
  "source": {
    "file": "fake.wav",
    "sha256": "310fb0b7dd82...",
    "expected_sha256": "310fb0b7dd82...",
    "checksum_verified": true
  },
  "params": { "window_seconds": 1, "clip_level": 32767, "max_clip_fraction": 0.001, "min_rms": 1.0, "max_abs_mean": 1000.0 },
  "summary": {
    "sample_rate": 16384, "samples": 9830400, "duration_s": 600.0,
    "windows": 600, "flagged": 3, "kept": 597,
    "by_flag": { "silent": 1, "dc_offset": 1, "clipped": 1 }
  },
  "flagged_windows": [
    { "index": 10, "start_s": 10.0, "samples": 16384, "flags": ["silent"], "rms": 0.0, "mean": 0.0, "clipped_samples": 0 }
  ]
}
```

If an expected checksum is given and doesn't match, the run stops without writing a manifest.

## Benchmark

`bench/bench.mojo` runs the same QC in Mojo and NumPy on the same file, stops if any window differs, then reports the best of 5 runs. The NumPy side in `bench/ref.py` is the fastest of three versions I tried (int64 cast, float64 with einsum, int32 with einsum), so Mojo isn't racing a slow baseline.

Results on `120924_110000_AU_BS02.wav`:

| | Mojo | NumPy |
|---|---|---|
| Read file | 2.9 ms | 3.7 ms (`wave` + `frombuffer`) |
| QC, 600 windows | 4.0 ms | 40.2 ms |

Measured on my Windows laptop under WSL2 Ubuntu with Mojo 0.26.2, warm runs. The first cold read of the file took 92 ms.

One thing I found along the way: reading the file with `read_bytes()` was slower than NumPy until I passed the file size up front. Without the size, the buffer keeps growing as it reads, and the read took about 7x longer.

## Code

| File | What it does |
|---|---|
| `src/wavqc/wav.mojo` | Parses the RIFF header by walking its chunks, so extra chunks and truncated files work |
| `src/wavqc/qc.mojo` | Per-window stats with 16-wide SIMD, a scalar loop for the leftover samples, and the flag rules |
| `qc_file.mojo` | CLI: read, QC, check the SHA-256, write the manifest |
| `bench/` | Mojo vs NumPy timing with a per-window match check |
| `fetch_sample.sh` | Downloads the sample recording and verifies it |

## Testing

- `test_wav.mojo`: header parsing, an odd-sized extra chunk before `data`, truncated files, and rejecting non-WAV, stereo, 8-bit and float input.
- `test_qc.mojo`: window stats against a plain loop on data with a different value at every index (37 samples, so two SIMD chunks plus a tail), window offsets, the short last window, and each flag's threshold.

To check the tests themselves, I planted 7 bugs by hand, such as loading from the wrong index, ignoring the window start in the tail loop, off-by-one thresholds and skipping chunk padding. Each one fails at least one test. The tests and the CLI also run clean under `mojo build --sanitize address`.

## Limits

- The whole file is loaded into memory. That's fine for these 10 to 15 minute files, but the archive also has single WAV files up to 1.7 GB, which would need streaming.
- Only 16-bit PCM mono is supported. Anything else is rejected with an error.
- The manifest is plain JSON, not yet W3C PROV or RO-Crate.
- The real recording had no faults, so the flags have only been exercised on test data.

## Data

Sample recording: `120924_110000_AU_BS02.wav` from "Passive acoustic data from A2W in the Bering Strait 1 of 7", NSF Arctic Data Center, [doi:10.18739/A2094S](https://doi.org/10.18739/A2094S).

## AI use

Moderate. I used Claude to help write and debug the code and to search the Arctic Data Center catalog. I reviewed and can explain all of it.
