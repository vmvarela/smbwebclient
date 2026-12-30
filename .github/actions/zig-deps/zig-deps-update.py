#!/usr/bin/env python3
"""Check stable direct git dependency releases; apply only to the local checkout.

Dependencies must use git+https://github.com/<repo>#<prefix><X.Y.Z>. Newer tags
are discovered with git ls-remote and must match <prefix><X.Y.Z> exactly, so
two-component tags (6.2) and prereleases (-rc1) are ignored.
"""
import argparse
import os
import re
import subprocess
import tempfile
from pathlib import Path

BLOCK = re.compile(
    r'(?m)^        \.(?P<name>\w+) = \.\{\n'
    r'(?:            //[^\n]*\n)*            \.url = "(?P<url>[^"]+)",\n'
    r'            \.hash = "(?P<hash>[^"]+)",\n        \},'
)
GIT = re.compile(
    r"git\+https://github\.com/(?P<repo>[\w.-]+/[\w.-]+?)(?:\.git)?"
    r"#(?P<prefix>[A-Za-z0-9._-]*?)(?P<tag>\d+\.\d+\.\d+)"
)


def version(tag):
    tail = tag.rsplit("-", 1)[-1].removeprefix("v")
    parts = tail.split(".")
    if len(parts) != 3 or not all(part.isdigit() for part in parts):
        raise ValueError(f"not a numeric version: {tag}")
    return tuple(map(int, parts))


def latest_tag(repo, prefix):
    result = subprocess.run(
        ["git", "ls-remote", "--tags", "--refs", f"https://github.com/{repo}"],
        check=True, capture_output=True, text=True,
    )
    pattern = re.compile(re.escape(prefix) + r"(\d+)\.(\d+)\.(\d+)")
    tags = []
    for line in result.stdout.splitlines():
        if "\t" not in line:
            continue
        ref = line.split("\t", 1)[1].strip()
        name = ref.removeprefix("refs/tags/")
        if pattern.fullmatch(name):
            tags.append(name)
    return max(tags, key=version) if tags else None


def candidate(url):
    match = GIT.fullmatch(url)
    if not match:
        return None
    repo, prefix, old_tag = match["repo"], match["prefix"], match["tag"]
    tag = latest_tag(repo, prefix)
    if not tag:
        return None
    old, new = version(old_tag), version(tag)
    if new <= old:
        return (old, new, url)
    return (old, new, url.rsplit("#", 1)[0] + "#" + tag)


def package_hash(url, work):
    # Fetch only, never build; do not pass GitHub tokens to the Zig subprocess.
    env = {k: v for k, v in os.environ.items() if k.lower() in {
        "path", "home", "userprofile", "systemroot", "tmp", "temp", "tmpdir",
        "ssl_cert_file", "ssl_cert_dir", "http_proxy", "https_proxy", "all_proxy", "no_proxy",
    }}
    env["ZIG_GLOBAL_CACHE_DIR"] = str(work / "cache")
    result = subprocess.run(["zig", "fetch", url], cwd=work, env=env, check=True, capture_output=True, text=True)
    value = result.stdout.strip()
    if not re.fullmatch(r"[A-Za-z0-9._+-]+", value) or len(value) < 44:
        raise ValueError(f"unexpected Zig hash: {url}")
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="Update local files (no commit or push)")
    parser.add_argument("--only", nargs="+", help="Limit to specific dependency names")
    args = parser.parse_args()
    root = Path.cwd()
    manifest_path = root / "build.zig.zon"
    manifest = manifest_path.read_text()
    edits = []
    matches = list(BLOCK.finditer(manifest))
    matched_names = {match["name"] for match in matches}
    if not args.only:
        for name in sorted(set(re.findall(r"(?m)^        \.(\w+) = \.\{", manifest)) - matched_names):
            print(f"{name}: skipped (path or unsupported dependency syntax)")
    if args.only and not set(args.only) <= matched_names:
        raise ValueError("unknown or unsupported dependency name")
    with tempfile.TemporaryDirectory(prefix="zig-deps-") as temp:
        for match in matches:
            name, url = match["name"], match["url"]
            if args.only and name not in args.only:
                continue
            if not url.startswith("git+https://github.com/"):
                print(f"{name}: skipped (unsupported URL)")
                continue
            proposed = candidate(url)
            if not proposed:
                print(f"{name}: skipped (unsupported URL)")
                continue
            old, new, new_url = proposed
            print(f"{name}: {'.'.join(map(str, old))} -> {'.'.join(map(str, new))}" + (" (no update)" if new <= old else ""))
            if not args.apply or new <= old:
                continue
            hash_value = package_hash(new_url, Path(temp))
            edits.extend([(match.start("url"), match.end("url"), new_url), (match.start("hash"), match.end("hash"), hash_value)])
        if edits:
            for start, end, value in sorted(edits, reverse=True):
                manifest = manifest[:start] + value + manifest[end:]
            manifest_path.write_text(manifest)


if __name__ == "__main__":
    main()
