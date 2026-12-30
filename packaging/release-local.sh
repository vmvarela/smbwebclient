#!/usr/bin/env bash
# Local multi-target release build: stages binaries, LGPL static libs,
# licences and SHA256SUMS into dist/ at the repo root.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VERSION="${VERSION:-$(git describe --tags --always --dirty 2>/dev/null || echo dev)}"

DIST="$ROOT/dist"
rm -rf -- "$DIST"
mkdir -p "$DIST"

# triple:arch:os:ext (ext empty unless windows; .pdb is never staged)
TARGETS=(
  "x86_64-linux-musl:x86_64:linux:"
  "aarch64-linux-musl:aarch64:linux:"
  "x86_64-macos:x86_64:macos:"
  "aarch64-macos:aarch64:macos:"
  "x86_64-windows-gnu:x86_64:windows:.exe"
  "aarch64-windows-gnu:aarch64:windows:.exe"
)

for entry in "${TARGETS[@]}"; do
  IFS=: read -r triple arch os ext <<<"$entry"
  echo "==> $triple (version $VERSION)"
  zig build -Dtarget="$triple" -Doptimize=ReleaseSafe -Dversion="$VERSION"
  zig build objects -Dtarget="$triple" -Doptimize=ReleaseSafe
  cp "zig-out/bin/smbwebclient$ext" "$DIST/smbwebclient-$arch-$os$ext"
  cp zig-out/lib/libsmb2.a "$DIST/libsmb2-$arch-$os.a"
done

cp LICENSE "$DIST/LICENSE"
cp zig-out/lib/LICENCE-LGPL-2.1.txt "$DIST/LICENCE-LGPL-2.1.txt"

(
  cd "$DIST"
  if command -v shasum >/dev/null 2>&1; then
    hash_cmd=(shasum -a 256)
  else
    hash_cmd=(sha256sum)
  fi
  files=$(find . -maxdepth 1 -type f ! -name SHA256SUMS -print | sed 's|^\./||' | LC_ALL=C sort)
  "${hash_cmd[@]}" $files > SHA256SUMS
)

echo "==> staged in $DIST"
ls -l "$DIST"
