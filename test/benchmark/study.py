#!/usr/bin/env python3
"""Measure successful web requests, not browser rendering or protocol microbenchmarks."""
import hashlib
import json
import math
import os
from pathlib import Path
import random
import re
import shutil
import statistics
import subprocess
import sys
import threading
import time
from urllib.parse import urlencode

WORK = Path(sys.argv[1])
OUT = WORK / "out"
SHARE = WORK / "share"
TRASH = WORK / "trash"
VERSIONS = ["2.9.1", "3.0.0", "4.0.0-dev"]
CONTAINERS = dict(zip(VERSIONS, ("smbbench-2", "smbbench-3", "smbbench-4")))
PORTS = dict(zip(VERSIONS, (18079, 18080, 18081)))
MIB = 1024 * 1024
USER, PASSWORD = "alice", "alice-testpass"
RNG = random.Random(20261231)
CSRF = re.compile(rb'name="csrf_token"\s+value="([^"]+)"')
FIXTURE_NAME = re.compile(rb"bench-\d{4}\.txt")
RECORDS = []
FAILURES = []
OUT.mkdir(exist_ok=True)


def digest(path):
    with open(path, "rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def folder(path):
    path.mkdir(parents=True, exist_ok=True)
    path.chmod(0o777)
    return path


def write_file(path, data):
    path.write_bytes(data)
    path.chmod(0o666)


def fixtures():
    for count in (100, 1000):
        dest = folder(SHARE / f"list{count}")
        for i in range(count):
            write_file(dest / f"bench-{i:04d}.txt", b"fixture\n")
    files = folder(SHARE / "files")
    for size in (1, 64):
        path = files / f"{size}m.bin"
        # Unique random bytes prevent compression/dedup shortcuts; same data for every version.
        write_file(path, os.urandom(size * MIB))
    for version in VERSIONS:
        folder(SHARE / "writes" / version)
        folder(SHARE / "deletes" / version)
    return {size: digest(files / f"{size}m.bin") for size in (1, 64)}


class Client:
    def __init__(self, version, slot="", user=USER, password=PASSWORD):
        self.version = version
        self.user, self.password = user, password
        self.base = f"http://127.0.0.1:{PORTS[version]}"
        self.body = WORK / f"http-{version}{slot}.body"
        self.cookie = WORK / f"cookie-{version}{slot}"
        self.token = None
        self.csrf = None

    def request(self, path, args=(), status=(200,)):
        cmd = ["curl", "--silent", "--show-error", "--noproxy", "*",
               "--connect-timeout", "5", "--max-time", "12", "--http1.1",
               "-H", "Accept-Language: en", "-H", "Accept-Encoding: identity",
               "-b", str(self.cookie), "-c", str(self.cookie),
               "-o", str(self.body), "-w", "%{http_code} %{time_total} %{time_starttransfer} %{size_download}"]
        if self.version == "2.9.1":
            cmd += ["-u", self.user + ":" + self.password]
        if self.token:
            cmd += ["-H", "Authorization: Bearer " + self.token]
        p = subprocess.run(cmd + list(args) + [self.base + path], text=True, capture_output=True)
        if p.returncode:
            raise RuntimeError(f"curl {p.returncode}: {p.stderr.strip()[:250]}")
        code, elapsed, ttfb, downloaded = p.stdout.split()
        if int(code) not in status:
            raise RuntimeError(f"HTTP {code}: {self.body.read_bytes()[:150]!r}")
        return {"elapsed_s": float(elapsed), "ttfb_s": float(ttfb), "response_bytes": int(downloaded)}

    def route(self, path, download=False):
        if self.version == "2.9.1":
            return "/smbwebclient.php?" + urlencode({"path": "WORKGROUP/127.0.0.1/bench/" + path})
        params = {"path": "127.0.0.1/bench/" + path}
        if download:
            params["download"] = "1"
        return "/index.php?" + urlencode(params)

    def json_call(self, path, data):
        return self.request(path, ["-H", "Content-Type: application/json", "--data-binary", json.dumps(data)])

    def login(self):
        if self.version == "4.0.0-dev":
            self.json_call("/api/login", {"server": "127.0.0.1", "domain": "", "user": self.user, "password": self.password})
            obj = json.loads(self.body.read_bytes())
            assert any(s["name"] == "bench" for s in obj["shares"]), "bench share absent"
            self.token = obj["token"]
        elif self.version == "3.0.0":
            self.request(self.route("list100"))
            match = CSRF.search(self.body.read_bytes())
            if not match:
                raise RuntimeError("v3 login CSRF token absent")
            self.request(self.route("list100"), ["--data-urlencode", "swcUser=" + self.user,
                         "--data-urlencode", "swcPw=" + self.password, "--data-urlencode",
                         "csrf_token=" + match.group(1).decode(),
                         "--data-urlencode", "swcSubmit=Login", "--data-urlencode", "swcLang=en",
                         "--data-urlencode", "swcTheme=windows"], status=(302, 303))
            self.request(self.route("list100"))
            match = CSRF.search(self.body.read_bytes())
            if not match:
                raise RuntimeError("v3 authenticated CSRF token absent")
            self.csrf = match.group(1).decode()
        # v2 uses its original HTTP Basic authentication and direct workgroup/share path.
        self.list_directory(100)

    def list_directory(self, count):
        name = f"list{count}"
        if self.version == "4.0.0-dev":
            result = self.request("/api/list?" + urlencode({"share": "bench", "path": name}))
            actual = {e["name"] for e in json.loads(self.body.read_bytes())["entries"]}
        else:
            result = self.request(self.route(name))
            actual = {v.decode() for v in FIXTURE_NAME.findall(self.body.read_bytes())}
        expected = {f"bench-{i:04d}.txt" for i in range(count)}
        if actual != expected:
            raise RuntimeError(f"listing returned {len(actual)}/{count} expected names")
        return result

    def download(self, size, hashes):
        path = f"files/{size}m.bin"
        if self.version == "4.0.0-dev":
            result = self.request("/api/download?" + urlencode({"share": "bench", "path": path}))
        elif self.version == "2.9.1":
            # Original direct streaming fails; measure documented disk cache with a cold file.
            subprocess.run(["docker", "exec", CONTAINERS[self.version], "rm", "-f",
                            "/tmp/swc-benchmark-cache/WORKGROUP/127.0.0.1/bench/" + path], check=True)
            result = self.request(self.route(path, download=True).replace("smbwebclient.php", "benchmark-download.php", 1))
        else:
            result = self.request(self.route(path, download=True))
        if self.body.stat().st_size != size * MIB or digest(self.body) != hashes[size]:
            raise RuntimeError(f"download content mismatch ({self.body.stat().st_size} bytes)")
        return result

    def upload(self, size, hashes, sample):
        parent = f"writes/{self.version}"
        name = f"upload-{size}-{sample}.bin"
        path = SHARE / parent / name
        source = SHARE / "files" / f"{size}m.bin"
        if self.version == "4.0.0-dev":
            result = self.request("/api/upload?" + urlencode({"share": "bench", "path": parent, "name": name}),
                                  ["--data-binary", "@" + str(source)])
        else:
            action = "NewFileAction" if self.version == "2.9.1" else "upload"
            args = ["-F", "action=" + action, "-F", f"file=@{source};filename={name};type=application/octet-stream"]
            if self.csrf:
                args += ["-F", "csrf_token=" + self.csrf]
            result = self.request(self.route(parent), args, status=(302, 303))
        if not path.is_file() or path.stat().st_size != size * MIB or digest(path) != hashes[size]:
            raise RuntimeError("upload did not publish the correct file")
        path.unlink()
        return result

    def delete(self, size, hashes, sample):
        parent = f"deletes/{self.version}"
        name = f"delete-{size}-{sample}.bin"
        path = SHARE / parent / name
        shutil.copyfile(SHARE / "files" / f"{size}m.bin", path)
        path.chmod(0o666)
        if self.version == "4.0.0-dev":
            result = self.json_call("/api/delete", {"share": "bench", "path": parent + "/" + name, "is_dir": False})
            entry = json.loads(self.body.read_bytes())["id"]
        else:
            action = "DeleteSelectedAction" if self.version == "2.9.1" else "delete"
            field = "selected[]" if self.version == "2.9.1" else "items[]"
            args = ["--data-urlencode", "action=" + action, "--data-urlencode", field + "=" + name]
            if self.csrf:
                args += ["--data-urlencode", "csrf_token=" + self.csrf]
            result = self.request(self.route(parent), args, status=(302, 303))
        if path.exists():
            raise RuntimeError("delete left original on share")
        if self.version == "4.0.0-dev":
            # Validate recoverability independently, after the measured delete.
            self.json_call("/api/trash/restore", {"share": "bench", "id": entry, "is_dir": False})
            if not path.is_file() or digest(path) != hashes[size]:
                raise RuntimeError("trash restore content mismatch")
            path.unlink()
        return result


def cgroup(container):
    pid = subprocess.check_output(["docker", "inspect", "-f", "{{.State.Pid}}", container], text=True).strip()
    path = next(x.split(":", 2)[2] for x in Path(f"/proc/{pid}/cgroup").read_text().splitlines() if x.startswith("0::"))
    return Path("/sys/fs/cgroup") / path.lstrip("/")


class Memory:
    def __init__(self, clients):
        self.paths = {}
        self.samples = {}
        self.stop = threading.Event()
        for v in clients:
            try:
                path = cgroup(CONTAINERS[v])
                self.read(path)
                self.paths[v] = path
                self.samples[v] = []
            except Exception as e:
                FAILURES.append({"version": v, "operation": "memory", "error": str(e)})
        self.thread = threading.Thread(target=self.sample, daemon=True)

    def read(self, path):
        fields = dict(x.split() for x in (path / "memory.stat").read_text().splitlines())
        return int(fields["anon"]), int((path / "memory.current").read_text())

    def sample(self):
        while not self.stop.is_set():
            for v, path in self.paths.items():
                try:
                    self.samples[v].append(self.read(path))
                except OSError:
                    pass
            self.stop.wait(0.02)

    def report(self, idle):
        out = {}
        for v, samples in self.samples.items():
            if samples:
                anon, total = zip(*samples)
                out[v] = {"idle_anon_MiB": round(idle[v][0] / MIB, 2),
                          "idle_total_MiB": round(idle[v][1] / MIB, 2),
                          "sampled_peak_anon_MiB": round(max(anon) / MIB, 2),
                          "sampled_peak_total_MiB": round(max(total) / MIB, 2),
                          "samples": len(samples)}
        return out


def record_failure(version, operation, error, sample=None):
    item = {"version": version, "operation": operation, "sample": sample, "error": str(error)}
    FAILURES.append(item)
    print("FAILED", json.dumps(item), flush=True)


def measure(clients, hashes):
    # Per workload, one warm-up and interleaved repetitions in reproducible random order.
    workloads = [("list100", 100, 30), ("list1000", 1000, 30),
                 ("download1MiB", 1, 5), ("download64MiB", 64, 5),
                 ("upload1MiB", 1, 5), ("upload64MiB", 64, 5),
                 ("delete1MiB", 1, 5), ("delete64MiB", 64, 5)]
    for operation, size, repetitions in workloads:
        usable = set(clients)
        for i in range(-1, repetitions):
            order = sorted(usable)
            RNG.shuffle(order)
            for v in order:
                client = clients[v]
                try:
                    if operation.startswith("list"):
                        result = client.list_directory(size)
                    elif operation.startswith("download"):
                        result = client.download(size, hashes)
                    elif operation.startswith("upload"):
                        result = client.upload(size, hashes, i)
                    else:
                        result = client.delete(size, hashes, i)
                    if i >= 0:
                        RECORDS.append({"version": v, "operation": operation, "sample": i, **result})
                except Exception as e:
                    record_failure(v, operation, e, i)
                    usable.remove(v)
        print(f"Finished {operation}", flush=True)


def percentile(values, p):
    return sorted(values)[math.ceil(len(values) * p) - 1]


def summary():
    results = []
    for operation in dict.fromkeys(r["operation"] for r in RECORDS):
        for v in VERSIONS:
            data = [r for r in RECORDS if r["operation"] == operation and r["version"] == v]
            if not data:
                continue
            elapsed = [r["elapsed_s"] * 1000 for r in data]
            ttfb = [r["ttfb_s"] * 1000 for r in data]
            row = {"version": v, "operation": operation, "n": len(data),
                   "p50_ms": round(statistics.median(elapsed), 3),
                   "p95_ms": round(percentile(elapsed, .95), 3),
                   "min_ms": round(min(elapsed), 3), "max_ms": round(max(elapsed), 3),
                   "ttfb_p50_ms": round(statistics.median(ttfb), 3),
                   "response_bytes_median": statistics.median(r["response_bytes"] for r in data)}
            if operation.startswith(("upload", "download")):
                size = int(re.search(r"\d+", operation).group())
                row["MiB_s_median"] = round(statistics.median(size / r["elapsed_s"] for r in data), 2)
            results.append(row)
    return results


def main():
    hashes = fixtures()
    clients = {}
    if sys.argv[2] != "1":
        record_failure("2.9.1", "setup", "legacy image build failed; see runner log")
    # Wait for the shared Samba and each server, including successful behavioural preflight.
    for version in VERSIONS:
        if version == "2.9.1" and sys.argv[2] != "1":
            continue
        client = Client(version)
        for i in range(25):
            try:
                if version == "4.0.0-dev":
                    client.request("/")
                else:
                    client.request(client.route("list100"), status=(200, 302, 401))
                break
            except Exception:
                time.sleep(1)
        try:
            client.login()
            clients[version] = client
            print(f"Verified authentication/listing: {version}", flush=True)
        except Exception as e:
            record_failure(version, "preflight", e)
    memory = Memory(clients)
    time.sleep(1)
    idle = {v: memory.read(p) for v, p in memory.paths.items()}
    memory.thread.start()
    try:
        measure(clients, hashes)
    finally:
        memory.stop.set()
        memory.thread.join()
    results = {"method": "same isolated loopback Samba, serial randomized order, 1 warmup per group, validate hashes and paths outside timed curl request; PHP page HTML vs Zig JSON, no browser rendering; delete v4 is recoverable, PHP permanent; timings represent operation acknowledgement before redirect; v2.9.1 downloads use documented cold local cache mode because default streaming returned zero bytes in run 53008939348", "hashes": hashes,
               "results": summary(), "memory": memory.report(idle), "failures": FAILURES, "raw": RECORDS}
    (OUT / "results.json").write_text(json.dumps(results, indent=2))
    print("BENCHMARK_SUMMARY_START")
    print(json.dumps({k: v for k, v in results.items() if k != "raw"}, indent=2))
    print("BENCHMARK_SUMMARY_END")
    for client in clients.values():
        client.body.unlink(missing_ok=True)
    if not {"3.0.0", "4.0.0-dev"} <= clients.keys() or not RECORDS:
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
