#!/usr/bin/env bash
set -euo pipefail

verify="$(cd "$(dirname "$0")/.." && pwd)/.github/scripts/verify-release-assets.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
tag=v4.0.0
for name in x86_64-linux aarch64-linux riscv64-linux x86_64-macos aarch64-macos x86_64-freebsd aarch64-freebsd; do
  printf '%s\n' "$tag" > "smbwebclient-$name"
  touch "smbwebclient-$name.o" "libsmb2-$name.a"
done
for name in x86_64-windows aarch64-windows; do
  printf '%s\n' "$tag" > "smbwebclient-$name.exe"
  touch "smbwebclient-$name.a" "libsmb2-$name.a"
done
printf '#!/bin/sh\necho "smbwebclient %s"\n' "$tag" > smbwebclient-x86_64-linux
touch LICENSE LICENCE-LGPL-2.1.txt NOTICE-LGPL.txt RELINK.md libsmb2-source.tar.gz smbwebclient.1.gz
sums() { rm -f sha256sums.txt; sha256sum -- * > sha256sums.txt; }
check() { bash "$verify" . "$tag" "$1" >/dev/null; }
reject() { if check "$1"; then exit 1; fi; }
sums
check false
reject true
for pair in amd64:x86_64 arm64:aarch64; do
  touch "smbwebclient_4.0.0_${pair%%:*}.deb" "smbwebclient-4.0.0-1.${pair##*:}.rpm" "smbwebclient_4.0.0_${pair##*:}.apk"
done
sums
check true
reject false
sed -i '/  LICENSE$/d' sha256sums.txt
reject true
sums
echo tampered > LICENSE
reject true
sums
printf '%s\n' v3.0.0 > smbwebclient-aarch64-macos
sums
reject true
printf '%s\n' "$tag" > smbwebclient-aarch64-macos
printf '#!/bin/sh\necho "smbwebclient %s-rc.2"\n' "$tag" > smbwebclient-x86_64-linux
sums
reject true
echo "Release asset verification tests PASS"
