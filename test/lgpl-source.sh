#!/usr/bin/env bash
# Rebuild the exported corresponding source with no remote library dependency.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir "$tmp/dist" "$tmp/source"
zig build objects -Dtarget=x86_64-linux-musl -Doptimize=ReleaseSafe -Dversion=0.0.0
cp zig-out/lib/smbwebclient.o "$tmp/smbwebclient.o"
bash packaging/stage-lgpl.sh "$tmp/dist"
tar -xzf "$tmp/dist/libsmb2-source.tar.gz" -C "$tmp/source"
cd "$tmp/source"
test -s libsmb2/LICENCE-LGPL-2.1.txt
test -s "$tmp/dist/NOTICE-LGPL.txt"
test -s "$tmp/dist/RELINK.md"
python3 - <<'PY'
from pathlib import Path
import re
p = Path("build.zig.zon")
s, n = re.subn(r"(\.libsmb2\s*=\s*\.\{)\s*\.url\s*=\s*\"[^\"]+\"\s*,\s*\.hash\s*=\s*\"[^\"]+\"\s*,", r'\1 .path = "libsmb2",', p.read_text(), count=1)
assert n == 1
p.write_text(s)
PY
printf '\n__attribute__((used)) const char smbwebclient_source_marker[] = "SMBWEBCLIENT-SOURCE-REBUILD";\n' >> libsmb2/lib/libsmb2.c
zig build libsmb2 -Dtarget=x86_64-linux-musl -Doptimize=ReleaseSafe -Dversion=0.0.0
grep -aFq 'SMBWEBCLIENT-SOURCE-REBUILD' zig-out/lib/libsmb2.a
zig cc -target x86_64-linux-musl -static "$tmp/smbwebclient.o" \
  -Wl,--whole-archive zig-out/lib/libsmb2.a -Wl,--no-whole-archive -lpthread -lm -o "$tmp/relinked"
grep -aFq 'SMBWEBCLIENT-SOURCE-REBUILD' "$tmp/relinked"
"$tmp/relinked" --version | grep -Fx 'smbwebclient 0.0.0'
echo "LGPL source rebuild and relink PASS"
