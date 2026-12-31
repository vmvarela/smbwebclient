# Standalone performance study (do not merge)

Three source revisions, on one disposable Linux runner:

- v2.9.1: bdef6b9f7c7aeb7701f05fc0abfdfdcde74e395e, original standalone PHP script with external smbclient, served by PHP 5.6 + Apache (legacy runtime isolated from external network; PHP 7.4 returned an empty listing because of legacy variable syntax).
- v3.0.0: 925fcbd61f926d40ed663361e18e5fa1ad85907a, original FrankenPHP/Icewind SMB native extension. Use exact tagged-image revision if present; otherwise rebuild exact source and record resolved dependency/runtime versions.
- v4 development: 215968074a2e19b7a2bec8e772820c4198d5dc62, RC2 plus safe cleanup changes, Linux musl ReleaseSafe build using Zig 0.17.1. Not a stable release.

Run the branch-specific benchmark workflow or `bash test/benchmark/run.sh` on a disposable Ubuntu runner with Docker, Zig 0.17.1 and Python 3.11+. Set RUNNER_TEMP for local runs. Do not run these old applications on a public interface. The Samba server and three HTTP servers share a single isolated Docker network namespace. The only credentials and files are synthetic.

30 timed repetitions per listing size, five per transfer/delete size, with one warmup, seeded shuffled serial order, and independent validation of exact listing names, SHA256 transfer payloads, and deletion state. V4 delete also checks actual restoration outside the timer; older deletes are permanent. HTTP timings measure response acknowledgment, not browser rendering or follow-up page navigation, and HTML vs JSON payload sizes differ. All measured timings are curl's time_total and time_starttransfer. Memory is the sampled cgroup anonymous and total memory (incl. file cache), not browser RAM. Results and raw samples are retained as a workflow artifact; failures are explicit and failed samples do not become throughput numbers.

No production code changes, releases, PR or merge.

The original v2.9.1 streaming download returned zero bytes in run 53008939348. The next run measures downloads separately via the documented `cfgCachePath` setting (a PHP subclass only, no source modification), removing the requested cache file immediately before each timed transfer. All other v2 operations still use defaults. Report the two modes separately; do not treat the failed default download as a valid sample.
