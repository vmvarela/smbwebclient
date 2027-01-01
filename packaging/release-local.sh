#!/usr/bin/env bash
# Local multi-target release build: stages binaries, relinkable app objects,
# LGPL static libs, licences and sha256sums.txt into dist/ at the repo root.
#
# Pass 5 hardening:
# - refuses a dirty worktree (tracked or untracked) unless ALLOW_DIRTY=1
# - builds in dist.tmp.$$ (same fs) and only swaps dist/ after full success
# - verifies the embedded version (native smoke + grep on all 6 binaries)
# Pass 6: also stages smbwebclient-<arch>-<os>.o (relink check in
# test/relink-lgpl.sh).
# Pass 7: 12 target triples; the 6 new ones are optional and cut on compile
# failure (printed with its error), while the 6 original targets are required.
# Checksums file is lowercase sha256sums.txt (package-distribution requirement).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SMOKE_PID=""
SMOKE_LOG=""
TMP_DIST=""

cleanup() {
  if [ -n "${SMOKE_PID:-}" ]; then
    kill "$SMOKE_PID" 2>/dev/null || true
    wait "$SMOKE_PID" 2>/dev/null || true
  fi
  if [ -n "${SMOKE_LOG:-}" ]; then
    rm -f -- "$SMOKE_LOG" 2>/dev/null || true
  fi
  if [ -n "${TMP_DIST:-}" ]; then
    rm -rf -- "$TMP_DIST" 2>/dev/null || true
  fi
}
trap cleanup EXIT

dirty="$(git status --porcelain)"
if [ -n "$dirty" ]; then
  if [ "${ALLOW_DIRTY:-}" = "1" ]; then
    echo "warning: worktree is dirty; continuing because ALLOW_DIRTY=1" >&2
  else
    echo "error: worktree is dirty (commit/stash changes or set ALLOW_DIRTY=1)" >&2
    echo "$dirty" >&2
    exit 1
  fi
fi

# Never append a dirty suffix: a release version must name a clean tree.
VERSION="${VERSION:-$(git describe --tags --always 2>/dev/null || echo dev)}"

DIST="$ROOT/dist"
TMP_DIST="$ROOT/dist.tmp.$$"
rm -rf -- "$TMP_DIST"
mkdir -p "$TMP_DIST"
STAGE="$TMP_DIST"

# triple:arch:os:ext (ext empty unless windows; .pdb is never staged)
TARGETS=(
  "x86_64-linux-musl:x86_64:linux:"
  "aarch64-linux-musl:aarch64:linux:"
  "x86_64-macos:x86_64:macos:"
  "aarch64-macos:aarch64:macos:"
  "x86_64-windows-gnu:x86_64:windows:.exe"
  "aarch64-windows-gnu:aarch64:windows:.exe"
  "arm-linux-musleabihf:armv7:linux:"
  "riscv64-linux-musl:riscv64:linux:"
  "x86-linux-musl:x86:linux:"
  "x86-windows-gnu:x86:windows:.exe"
  "x86_64-freebsd:x86_64:freebsd:"
  "aarch64-freebsd:aarch64:freebsd:"
)
# New targets may be cut on ReleaseSafe compile failure; originals are required.
OPTIONAL_TARGETS=(
  arm-linux-musleabihf
  riscv64-linux-musl
  x86-linux-musl
  x86-windows-gnu
  x86_64-freebsd
  aarch64-freebsd
)
is_optional_target() {
  local t
  for t in "${OPTIONAL_TARGETS[@]}"; do
    [ "$t" = "$1" ] && return 0
  done
  return 1
}

STAGED_BINS=()
for entry in "${TARGETS[@]}"; do
  IFS=: read -r triple arch os ext <<<"$entry"
  echo "==> $triple (version $VERSION)"
  if is_optional_target "$triple"; then
    target_log="$TMP_DIST/.target.log"
    if ! { zig build -Dtarget="$triple" -Doptimize=ReleaseSafe -Dversion="$VERSION" &&
           zig build objects -Dtarget="$triple" -Doptimize=ReleaseSafe -Dversion="$VERSION"; } >"$target_log" 2>&1; then
      echo "==> cutting $triple (ReleaseSafe build failed)" >&2
      sed 's/^/    /' "$target_log" >&2
      rm -f -- "$target_log"
      continue
    fi
    rm -f -- "$target_log"
  else
    zig build -Dtarget="$triple" -Doptimize=ReleaseSafe -Dversion="$VERSION"
    zig build objects -Dtarget="$triple" -Doptimize=ReleaseSafe -Dversion="$VERSION"
  fi
  bin_name="smbwebclient-$arch-$os$ext"
  cp "zig-out/bin/smbwebclient$ext" "$STAGE/$bin_name"
  relink_ext=o
  if [ "$os" = windows ]; then relink_ext=a; fi
  cp "zig-out/lib/smbwebclient.$relink_ext" "$STAGE/smbwebclient-$arch-$os.$relink_ext"
  cp zig-out/lib/libsmb2.a "$STAGE/libsmb2-$arch-$os.a"
  STAGED_BINS+=("$bin_name")
done

cp LICENSE "$STAGE/LICENSE"
cp zig-out/lib/LICENCE-LGPL-2.1.txt "$STAGE/LICENCE-LGPL-2.1.txt"
bash packaging/stage-lgpl.sh "$STAGE"

# Man page (needs scdoc + gzip; fails loudly if either is missing).
zig build man
cp zig-out/share/man/man1/smbwebclient.1.gz "$STAGE/smbwebclient.1.gz"

# Smoke: native build on this host, ephemeral port, banner has VERSION and / is 200.
echo "==> native smoke (version $VERSION)"
zig build -Doptimize=ReleaseSafe -Dversion="$VERSION"
SMOKE_LOG="$(mktemp "${TMPDIR:-/tmp}/smbwebclient-smoke.XXXXXX")"
smoke_port=""
i=0
while [ "$i" -lt 20 ]; do
  candidate=$((20000 + RANDOM % 40000))
  if ! (exec 3<>"/dev/tcp/127.0.0.1/$candidate") 2>/dev/null; then
    smoke_port="$candidate"
    break
  fi
  i=$((i + 1))
done
if [ -z "$smoke_port" ]; then
  echo "error: could not find a free ephemeral port for smoke" >&2
  exit 1
fi

SMBWEBCLIENT_PORT="$smoke_port" "$ROOT/zig-out/bin/smbwebclient" serve >"$SMOKE_LOG" 2>&1 &
SMOKE_PID=$!
smoke_ok=0
code=""
i=0
while [ "$i" -lt 100 ]; do
  if ! kill -0 "$SMOKE_PID" 2>/dev/null; then
    break
  fi
  code="$(curl -sS -o /dev/null -w '%{http_code}' "http://127.0.0.1:$smoke_port/" 2>/dev/null || true)"
  if [ "$code" = "200" ] && grep -a -F -- "$VERSION" "$SMOKE_LOG" >/dev/null 2>&1; then
    smoke_ok=1
    break
  fi
  sleep 0.1
  i=$((i + 1))
done
kill "$SMOKE_PID" 2>/dev/null || true
wait "$SMOKE_PID" 2>/dev/null || true
SMOKE_PID=""
if [ "$smoke_ok" != "1" ]; then
  echo "error: native smoke failed (version '$VERSION', last HTTP '$code')" >&2
  cat "$SMOKE_LOG" >&2 || true
  exit 1
fi

# Verify the embedded version string in every staged binary before publishing.
for bin_name in "${STAGED_BINS[@]}"; do
  if [ ! -f "$STAGE/$bin_name" ]; then
    echo "error: missing staged binary $bin_name" >&2
    exit 1
  fi
  if ! grep -a -F -- "$VERSION" "$STAGE/$bin_name" >/dev/null; then
    echo "error: version '$VERSION' not embedded in $bin_name" >&2
    exit 1
  fi
done

# GNU sort order for reproducible sha256sums.txt (layout unchanged from pass 4).
(
  cd "$STAGE"
  if command -v shasum >/dev/null 2>&1; then
    hash_cmd=(shasum -a 256)
  else
    hash_cmd=(sha256sum)
  fi
  files=$(find . -maxdepth 1 -type f ! -name sha256sums.txt -print | sed 's|^\./||' | LC_ALL=C sort)
  "${hash_cmd[@]}" $files > sha256sums.txt
)

# Only a fully successful build replaces the previous dist/.
rm -rf -- "$DIST"
mv -- "$STAGE" "$DIST"
TMP_DIST=""

# LGPL relink verification is test/relink-lgpl.sh (run after this script).
echo "==> staged in $DIST"
ls -l "$DIST"
