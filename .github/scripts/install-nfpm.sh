#!/usr/bin/env bash
set -euo pipefail

version=2.45.1
sha256=317b2747561b6329d6c5e1fe002a1a33f90b2c3c3da2b7b4fe4c3154e98c5ff8
archive="$(mktemp)"
trap 'rm -f -- "$archive"' EXIT
curl -fsSL -o "$archive" "https://github.com/goreleaser/nfpm/releases/download/v${version}/nfpm_${version}_Linux_x86_64.tar.gz"
printf '%s  %s\n' "$sha256" "$archive" | sha256sum --check
tar -xzf "$archive" -C "$1" nfpm
