# Zig FFT demo

A small, dependency-free Zig project that generates a synthetic audio signal,
writes it as mono PCM16 WAV, computes its spectrum with an in-place FFT, and
exports the result as CSV and SVG.

The implementation favors explicit ownership, simple APIs, correctness tests,
and measured optimization over extra abstraction.

## Features

- In-place radix-2 Cooley-Tukey FFT and inverse FFT
- One-shot transforms and reusable precomputed FFT plans
- Quarter-wave twiddle storage to reduce memory use
- Fused initial butterfly stages and fused multiply-add operations
- Sum-of-sines signal generation
- Mono 16-bit PCM WAV output
- Frequency, magnitude, and phase CSV output
- Standalone SVG spectrum plot
- Naive DFT reference tests and FFT/IFFT round-trip tests
- ReleaseFast benchmark for one-shot and planned transforms

## Requirements

- Zig 0.16.0 or newer within the 0.16 release line

The project has no third-party dependencies.

## Build and run

```sh
zig build
zig build run -Doptimize=ReleaseFast
```

The demo writes these files in the project directory:

- `output.wav`
- `spectrum.csv`
- `spectrum.svg`

## Test

```sh
zig build test
zig build test -Doptimize=ReleaseSafe
zig build test -Doptimize=ReleaseFast
```

Tests use Zig's leak-detecting testing allocator. They cover FFT correctness
against a naive DFT, FFT/IFFT round trips, invalid lengths, repeated allocation
lifetimes, signal generation, and all output formats.

## Benchmark

```sh
zig build bench -Doptimize=ReleaseFast
```

`one-shot` includes plan creation, twiddle generation, and the transform.
`reused plan` measures a transform using already-precomputed twiddles.
`plan ns/sample` is the planned transform time divided by the transform size.

See [benchmarks.md](benchmarks.md) for the latest recorded results and
methodology.

## Project layout

- `src/fft.zig` — FFT, IFFT, reusable plans, and correctness tests
- `src/signal.zig` — synthetic signal generation
- `src/wav.zig` — mono PCM16 WAV writer
- `src/csv.zig` — spectrum CSV writer
- `src/svg.zig` — spectrum SVG writer
- `src/main.zig` — end-to-end demo
- `src/bench.zig` — ReleaseFast benchmark

## Memory ownership

Allocators are passed explicitly. `fft.Plan.init` allocations are paired with
`deinit`, one-shot transforms release their temporary plans with `defer`, and
the executable explicitly frees generated sample and spectrum buffers. File
handles are closed with `defer` on success and error paths.

## Windows cache workaround

If repeated `zig build` invocations fail with `error: Unexpected`, point Zig's
local cache at a temporary directory before building:

```powershell
$env:ZIG_LOCAL_CACHE_DIR = "$env:TEMP\zig-local-cache"
```
