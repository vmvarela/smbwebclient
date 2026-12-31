# Upload profiling — 2026-12-31

Follow-up to the comparative report. Laboratory only; no production changes.

## Phase profile (run 53029999614)

15 valid samples per size/version, SHA-256 verified; same signed Samba server, sequential randomized requests. 64 MiB total p50 3.0.0: 286.312 ms, 4.0: 241.926 ms. Median 4.0 phases: open 7 ms, HTTP reads 27 ms, SMB writes 189 ms, finish 17 ms including flush 16 ms. On this runner writes dominate.

## Paired cap experiment (run 53030771973)

Same source/optimization, only write cap differs, still bounded by negotiated maximum. 15 valid samples per size/variant, all hashes verified, no failures. AMD EPYC 9V45.

| Variant | 1 MiB p50 ms | 64 MiB p50 ms | 64 MiB p95 ms | 64 MiB write ms | 64 MiB flush ms | Peak anon MiB |
|---|---:|---:|---:|---:|---:|---:|
| PHP 3.0 | 18.620 | 186.868 | 199.479 | N/D | N/D | 26.28 |
| Zig 1 MiB | 10.303 | 380.275 | 670.479 | 135 | 229 | 2.14 |
| Zig 2 MiB | 10.512 | 378.305 | 393.983 | 134 | 229 | 3.14 |
| Zig 4 MiB | 11.322 | 386.479 | 406.173 | 136 | 231 | 5.14 |

Actual chunk sizes 1/2/4 MiB; 64/32/16 write iterations respectively. No meaningful improvement in median latency. 1 MiB p95 was an outlier; only 15 samples, not evidence of a stable tail improvement. 2 and 4 MiB increase memory. Phase times use wall-clock ms with coarse per-iteration resolution, not CPU profiles; medians need not sum to total.

On the slower runner the flush was 229 ms, around 60% of the 380 ms end-to-end median, versus 16 ms on the earlier runner. The 3.0 Icewind put does not explicitly require equivalent SMB flush before publishing; equivalence of durability was not established. The comparison suggests storage flush latency explains much of the observed regression on this runner, but does not establish a universal cause.

## Decision

Keep 1 MiB cap and existing explicit flush, exclusive staging and non-overwriting publication. No PR: the larger cap adds memory with no measured median benefit. Investigate storage/network scenarios separately only where evidence warrants it. The next useful measurements are concurrent authenticated clients and deletion/recovery profiling, without weakening data integrity.

## Evidence

- [Phase profile](https://github.com/vmvarela/smbwebclient/actions/runs/53029999614), raw archive upload-profile-run-53029999614.zip, SHA-256 420f8ef417bba22f67f0983a5cde4c3ecb63bc114d5242dfd6ccc774cb26e9e7.
- [Cap experiment](https://github.com/vmvarela/smbwebclient/actions/runs/53030771973), raw archive upload-profile-run-53030771973.zip, SHA-256 974fa37ecb56ddca2bfec786c0be8054ec30f22bcf57fcce76117b95c518a248.
- Experimental branch bench/upload-profile only; master, original benchmark branch and releases unchanged.
