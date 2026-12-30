#!/usr/bin/env bash
# LGPL relink acceptance test: relink the shipped application object against a
# locally modified copy of the shipped libsmb2.a (a marker member added) and
# verify the marker only ends up in the relinked binary.
#
# Hosts: macOS (Darwin) and Linux. Other operating systems: SKIP, rc 0.
# Requires a prior `packaging/release-local.sh` run producing dist/.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

case "$(uname -s)" in
  Darwin) host_os=macos ;;
  Linux) host_os=linux ;;
  *)
    echo "SKIP: unsupported host $(uname -s); relink test runs on Darwin/Linux only" >&2
    exit 0
    ;;
esac
case "$(uname -m)" in
  arm64|aarch64) host_arch=aarch64 ;;
  x86_64|amd64) host_arch=x86_64 ;;
  *)
    echo "SKIP: unsupported host arch $(uname -m)" >&2
    exit 0
    ;;
esac

DIST="$ROOT/dist"
if [ ! -d "$DIST" ]; then
  echo "error: $DIST not found; run ./packaging/release-local.sh first" >&2
  exit 1
fi

BIN="$DIST/smbwebclient-$host_arch-$host_os"
OBJ="$DIST/smbwebclient-$host_arch-$host_os.o"
LIB="$DIST/libsmb2-$host_arch-$host_os.a"
for f in "$BIN" "$OBJ" "$LIB"; do
  if [ ! -f "$f" ]; then
    echo "error: missing release artifact $f" >&2
    exit 1
  fi
done

if command -v shasum >/dev/null 2>&1; then
  hash_cmd=(shasum -a 256)
else
  hash_cmd=(sha256sum)
fi
check_sums() {
  (cd "$DIST" && "${hash_cmd[@]}" -c --quiet sha256sums.txt >/dev/null)
  echo "==> dist sha256sums.txt verified ($1)"
}
check_sums "before"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/smbwebclient-relink.XXXXXX")"
PID=""
cleanup() {
  if [ -n "${PID:-}" ]; then
    kill "$PID" 2>/dev/null || true
    wait "$PID" 2>/dev/null || true
  fi
  rm -rf -- "$TMP"
}
trap cleanup EXIT

# Marker member (global symbol so it is visible in the archive index).
cat >"$TMP/marker.c" <<'EOF'
__attribute__((used)) const char smbwebclient_relink_marker[] = "SMBWEBCLIENT-RELINK-MARKER";
EOF
zig cc -c "$TMP/marker.c" -o "$TMP/marker.o"

# Work on a copy; dist/ is never modified.
cp "$LIB" "$TMP/libsmb2-patched.a"
zig ar rcs "$TMP/libsmb2-patched.a" "$TMP/marker.o"

# Link-only relink of the shipped app object against the patched archive.
# --whole-archive pulls the otherwise unreferenced marker member in; Linux
# also needs -lpthread/-lm (as libsmb2/zig does) and libc is implicit.
link_extra=()
if [ "$host_os" = "linux" ]; then
  link_extra+=(-lpthread -lm)
fi
zig cc "$OBJ" -Wl,--whole-archive "$TMP/libsmb2-patched.a" -Wl,--no-whole-archive \
  ${link_extra[@]+"${link_extra[@]}"} -o "$TMP/smbwebclient-relinked"

if ! grep -a -F "SMBWEBCLIENT-RELINK-MARKER" "$TMP/smbwebclient-relinked" >/dev/null; then
  echo "error: relinked binary is missing the marker" >&2
  exit 1
fi
if grep -a -F "SMBWEBCLIENT-RELINK-MARKER" "$BIN" >/dev/null; then
  echo "error: shipped binary already contains the marker" >&2
  exit 1
fi
echo "==> marker present only in relinked binary"

# Smoke: relinked binary serves GET / 200 on an ephemeral port.
port=""
i=0
while [ "$i" -lt 20 ]; do
  candidate=$((20000 + RANDOM % 40000))
  if ! (exec 3<>"/dev/tcp/127.0.0.1/$candidate") 2>/dev/null; then
    port="$candidate"
    break
  fi
  i=$((i + 1))
done
if [ -z "$port" ]; then
  echo "error: could not find a free port" >&2
  exit 1
fi
SMBWEBCLIENT_PORT="$port" "$TMP/smbwebclient-relinked" serve >"$TMP/smoke.log" 2>&1 &
PID=$!
code=""
i=0
while [ "$i" -lt 100 ]; do
  if ! kill -0 "$PID" 2>/dev/null; then
    break
  fi
  code="$(curl -sS -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/" 2>/dev/null || true)"
  if [ "$code" = "200" ]; then
    break
  fi
  sleep 0.1
  i=$((i + 1))
done
kill "$PID" 2>/dev/null || true
wait "$PID" 2>/dev/null || true
PID=""
if [ "$code" != "200" ]; then
  echo "error: relinked binary GET / returned '$code'" >&2
  cat "$TMP/smoke.log" >&2 || true
  exit 1
fi
echo "==> relinked binary GET / 200"

check_sums "after"
echo "==> relink-lgpl OK"
