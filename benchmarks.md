# Benchmarks

## Latest results

Recorded on 2026-08-06 with Zig 0.16.0 using:

```sh
zig build bench -Doptimize=ReleaseFast
```

| N | One-shot | Reused plan | Plan ns/sample |
|---:|---:|---:|---:|
| 1,024 | 0.007 ms | 0.004 ms | 4.20 ns |
| 4,096 | 0.031 ms | 0.023 ms | 5.52 ns |
| 16,384 | 0.185 ms | 0.136 ms | 8.33 ns |
| 65,536 | 1.017 ms | 0.839 ms | 12.80 ns |
| 262,144 | 6.595 ms | 5.301 ms | 20.22 ns |
| 1,048,576 | 71.443 ms | 71.030 ms | 67.74 ns |

These values are machine-dependent and should be used to compare revisions on
the same system, not as universal performance guarantees.

## What is measured

- **One-shot:** allocation, twiddle generation, FFT, and temporary-plan cleanup
- **Reused plan:** FFT only, using a precomputed twiddle table
- **Plan ns/sample:** reused-plan time divided by `N`

Each size uses two independent buffers initialized with identical values. The
one-shot and planned measurements alternate execution order between
repetitions to reduce ordering and thermal bias. The benchmark reports the
minimum of five repetitions to reduce scheduler noise.

## Optimization notes

The FFT currently uses:

- An iterative in-place radix-2 decimation-in-time transform
- A reusable plan for fixed transform lengths
- A quarter-wave twiddle table instead of storing `N / 2` values
- A fused length-2 and length-4 opening pass
- Direct butterflies for unit and quarter-turn twiddles
- Explicit fused multiply-add operations for general complex multiplication

Correctness is checked against a naive O(N²) DFT for small inputs and through
FFT/IFFT round trips before benchmark results are accepted.
