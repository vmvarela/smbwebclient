#!/usr/bin/env bash
set -euo pipefail

cd "$1"
tag="$2"
packages="$3"
expected="$(
  for spec in x86_64-linux: aarch64-linux: riscv64-linux: x86_64-macos: aarch64-macos: \
    x86_64-windows:.exe aarch64-windows:.exe x86_64-freebsd: aarch64-freebsd:; do
    name="${spec%%:*}"; ext="${spec##*:}"
    printf '%s\n' "smbwebclient-${name}${ext}" "libsmb2-${name}.a"
    relink_ext=o
    if [ "$ext" = .exe ]; then relink_ext=a; fi
    echo "smbwebclient-${name}.$relink_ext"
    grep -aqF -- "$tag" "smbwebclient-${name}${ext}" || exit 1
  done
  printf '%s\n' LICENCE-LGPL-2.1.txt LICENSE NOTICE-LGPL.txt RELINK.md \
    libsmb2-source.tar.gz smbwebclient.1.gz sha256sums.txt
  if [ "$packages" = true ]; then
    version="${tag#v}"
    for pair in amd64:x86_64 arm64:aarch64; do
      arch="${pair%%:*}"; rpm="${pair##*:}"
      printf '%s\n' "smbwebclient_${version}_${arch}.deb" \
        "smbwebclient-${version}-1.${rpm}.rpm" "smbwebclient_${version}_${rpm}.apk"
    done
  fi
)"
actual="$(find . -mindepth 1 -maxdepth 1 -printf '%f\n' | LC_ALL=C sort)"
diff -u <(printf '%s\n' "$expected" | LC_ALL=C sort) <(printf '%s\n' "$actual")
diff -u <(printf '%s\n' "$actual" | grep -vx sha256sums.txt) <(cut -c67- sha256sums.txt | LC_ALL=C sort)
sha256sum --strict --check sha256sums.txt
chmod +x smbwebclient-x86_64-linux
[ "$(./smbwebclient-x86_64-linux --version)" = "smbwebclient $tag" ]
echo "Verified $(printf '%s\n' "$actual" | wc -l) release assets for $tag"
