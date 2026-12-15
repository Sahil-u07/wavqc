# wavqc

Quality control for Arctic hydrophone recordings, written in Mojo. It reads a WAV file, checks it in one-second windows for clipping, dead or silent stretches and DC offset, verifies the file against the checksum the archive publishes, and writes a JSON manifest of what it kept and what it flagged.

I built this as the code challenge for the Mojito idea in Alaska's GSoC 2027 ideas list. It lives in its own repo, separate from [Mojito](https://github.com/KathiraveluLab/Mojito).

## Why acoustic WAV

The NSF Arctic Data Center has about 147,000 WAV files across its passive acoustic datasets (Bering Strait, Beaufort Sea, Davis Strait and others). The ones I checked are 16-bit PCM mono, but the sample rate changes by station: 5,000 Hz at Davis Strait, 8,192 Hz in the Beaufort, 16,384 Hz at Bering Strait A2W. So the reader takes the rate from each file's header instead of assuming one.

Since the format is a header plus raw int16 samples, the reader is plain Mojo, with no Python interop on the data path. Python is only used for hashing and writing JSON.

## Run it

Needs Linux or macOS on Apple Silicon (Mojo has no Windows build; WSL works).

```bash
pixi install
pixi run test                 # 10 tests
./fetch_sample.sh             # downloads one 10-min recording and checks its SHA-256
pixi run qc data/120924_110000_AU_BS02.wav <sha256> manifest.json
pixi run bench data/120924_110000_AU_BS02.wav
```

## What it checks

Each one-second window gets a sample count, number of clipped samples, mean and RMS. A window is flagged:

- `clipped` if more than 0.1% of samples are at full scale
- `silent` if RMS is below 1 (a dead channel reads as zeros)
- `dc_offset` if the mean is beyond ±1000

The last window can be shorter than a second. These thresholds are starting points, not tuned for any instrument.

## Manifest

`manifest.json` records the file name, its SHA-256 and whether it matched the archive's value, the thresholds used, counts of kept and flagged windows, and every flagged window with its start time, flags and stats. It isn't W3C PROV or RO-Crate yet. Mapping it onto those is the next step.

## Benchmark

`bench/bench.mojo` runs the same QC in Mojo and NumPy on the same file, checks that every window matches, then reports the best of 5 runs. The NumPy version is the fastest of three I tried (see `bench/ref.py`).

Results on the real Bering Strait file:

| | Mojo | NumPy |
|---|---|---|
| Read | [fill in] | [fill in] |
| QC | [fill in] | [fill in] |

Machine: [fill in CPU]. On a synthetic file of the same size (9.8M samples) on a 2-core Xeon, QC took about 2 to 3 ms in Mojo and 40 to 50 ms in NumPy.

## Testing

- `test_wav.mojo`: header parsing, an extra odd-sized chunk before `data`, truncated files, and rejecting non-WAV, stereo, 8-bit and float input.
- `test_qc.mojo`: window stats against a plain loop on data with a different value at every index (37 samples, so two SIMD chunks plus a tail), window offsets, the short last window, and each flag's threshold.

I also planted 7 bugs by hand (wrong load index, ignoring the window start in the tail, off-by-one thresholds, skipping chunk padding, ignoring truncation) and each one fails at least one test. The tests and the CLI run clean under `--sanitize address`.

## AI use

Moderate. I used Claude to help write and debug the code and to search the Arctic Data Center catalog. I reviewed and can explain all of it.
