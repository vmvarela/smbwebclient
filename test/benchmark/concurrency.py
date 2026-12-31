#!/usr/bin/env python3
"""Authenticated concurrent HTTP benchmark; never deploy historical software."""
from concurrent.futures import ThreadPoolExecutor
import json
import statistics
import threading
import time
from study import Client, Memory, fixtures, percentile, WORK, OUT, RNG, FAILURES

VERSIONS = ("3.0.0", "4.0.0-dev")
COUNTS = (1, 4, 8)
REPS = 5
USERS = ("alice", "bob", "carol")


class TimedClient(Client):
    def request(self, *args, **kwargs):
        start = time.monotonic()
        result = super().request(*args, **kwargs)
        return dict(result, start=start, end=time.monotonic())


def login(version, number):
    user = USERS[number % len(USERS)]
    c = TimedClient(version, f"-{number}", user, user + "-testpass")
    for i in range(25):
        try:
            c.login()
            return c
        except Exception:
            if i == 24:
                raise
            time.sleep(1)


def stats(values):
    return dict(n=len(values), p50=round(statistics.median(values), 3),
                p95=round(percentile(values, .95), 3)) if values else dict(n=0)


def batch(version, clients, workers, kind, sample, hashes):
    barrier = threading.Barrier(workers + 1)

    def transfer(i):
        c = clients[i + 1]
        op = kind if kind != "mixed" else ("upload" if i % 2 == 0 else "download")
        barrier.wait(timeout=15)
        result = (c.upload(64, hashes, f"{kind}-{workers}-{sample}-{i}") if op == "upload"
                  else c.download(64, hashes))
        return dict(result, operation=op, slot=i + 1)

    mem = Memory({version: clients[0]})
    idle = {v: mem.read(p) for v, p in mem.paths.items()}
    listings = []
    mem.thread.start()
    try:
        with ThreadPoolExecutor(max_workers=workers) as pool:
            jobs = [pool.submit(transfer, i) for i in range(workers)]
            barrier.wait(timeout=15)
            # Separate authenticated navigation session. Only count actual overlapping requests.
            while True:
                listings.append(clients[0].list_directory(1000))
                if all(f.done() for f in jobs):
                    break
                time.sleep(.025)
            transfers = [j.result() for j in jobs]
    finally:
        mem.stop.set()
        mem.thread.join()
    overlapping = [r for r in listings if any(r["start"] < t["end"] and r["end"] > t["start"]
                                                for t in transfers)]
    if not overlapping:
        raise RuntimeError("no concurrent listing overlapped a transfer")
    span = max(t["end"] for t in transfers) - min(t["start"] for t in transfers)
    return dict(version=version, workers=workers, kind=kind, sample=sample, transfers=transfers,
                listings=overlapping, span_s=span, MiB_s=64 * workers / span,
                memory=mem.report(idle)[version])


def summary(batches, baseline):
    result = []
    for version in VERSIONS:
        for workers in COUNTS:
            for kind in ("upload", "download", "mixed"):
                selected = [b for b in batches if (b["version"], b["workers"], b["kind"])
                            == (version, workers, kind)]
                if not selected:
                    continue
                result.append(dict(version=version, workers=workers, kind=kind,
                    throughput_MiB_s=stats([b["MiB_s"] for b in selected]),
                    transfer_ms=stats([t["elapsed_s"] * 1000 for b in selected for t in b["transfers"]]),
                    list_ms=stats([l["elapsed_s"] * 1000 for b in selected for l in b["listings"]]),
                    batch_peak_anon_MiB=stats([b["memory"]["sampled_peak_anon_MiB"] for b in selected]),
                    batch_peak_total_MiB=stats([b["memory"]["sampled_peak_total_MiB"] for b in selected])))
    return dict(baseline_list_ms={v:stats([x["elapsed_s"]*1000 for x in baseline[v]]) for v in baseline}, results=result)


def main():
    hashes = fixtures()
    clients = {}
    baseline = {}
    batches = []
    preflight = []
    def checkpoint():
        findings = summary(batches, baseline)
        data = dict(method="5 randomized paired rounds, one warm-up; 1/4/8 transfers plus one listing session; 3 accounts, independent cookies/tokens; 64MiB SHA256 checked; p95 nearest rank, list samples only when overlapping; serialized version order; sampled cgroup v2 peaks; request cutoff 12 seconds; skip repeated failed combinations after two errors", hashes=hashes, **findings,
                    failures=FAILURES, batches=batches, baseline_raw=baseline, preflight=preflight)
        (OUT / "concurrency.json").write_text(json.dumps(data, indent=2))
        return data
    try:
        for v in VERSIONS:
            clients[v] = [login(v, i) for i in range(max(COUNTS)+1)]
            print(f"{v}: 9 verified independent sessions, three accounts", flush=True)
            baseline[v] = [clients[v][0].list_directory(1000) for _ in range(15)]
            for i in range(3):
                c = clients[v][i]
                for kind in ("upload", "download"):
                    try:
                        result = (c.upload(64, hashes, f"preflight-{i}") if kind == "upload"
                                  else c.download(64, hashes))
                        preflight.append(dict(version=v, user=c.user, kind=kind, **result))
                        print("PREFLIGHT_OK", v, c.user, kind, result["elapsed_s"], flush=True)
                    except Exception as e:
                        item = dict(version=v, user=c.user, kind=kind, phase="serial_preflight", error=str(e))
                        preflight.append(item)
                        FAILURES.append(item)
                        print("PREFLIGHT_FAIL", item, flush=True)
            checkpoint()
        for workers in COUNTS:
            for kind in ("upload", "download", "mixed"):
                if kind == "mixed" and workers == 1:
                    continue
                errors = {v:0 for v in VERSIONS}
                for sample in range(-1, REPS):
                    order = list(VERSIONS)
                    RNG.shuffle(order)
                    for version in order:
                        if errors[version] >= 2:
                            continue
                        try:
                            result = batch(version, clients[version], workers, kind, sample, hashes)
                            if sample >= 0:
                                batches.append(result)
                        except Exception as e:
                            errors[version] += 1
                            FAILURES.append(dict(version=version, workers=workers, kind=kind, sample=sample, error=str(e)))
                            print("FAILED", FAILURES[-1], flush=True)
                    checkpoint()
                    print(f"{workers} workers; {kind}; round {sample}", flush=True)
    finally:
        data = checkpoint()
        print("BENCHMARK_SUMMARY_START")
        print(json.dumps({k:v for k,v in data.items() if k not in ("batches","baseline_raw")}, indent=2))
        print("BENCHMARK_SUMMARY_END")
        for group in clients.values():
            for client in group:
                client.body.unlink(missing_ok=True)
    if FAILURES or len(batches) != len(VERSIONS) * (len(COUNTS)*3-1) * REPS:
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
