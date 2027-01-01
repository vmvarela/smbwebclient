#!/usr/bin/env bash
# Stage corresponding source and practical relinking instructions for a release.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
out="$(cd "${1:?existing output directory required}" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

# Real releases build from a clean Git checkout. Local dirty builds are not
# publishable; their source archive still identifies the committed source.
git archive HEAD | tar -xf - -C "$tmp"
zig build lgpl-source --prefix "$tmp"
tar -czf "$out/libsmb2-source.tar.gz" -C "$tmp" .
cp packaging/NOTICE-LGPL.txt packaging/RELINK.md "$out/"
