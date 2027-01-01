# Release runbook

A release or version-changing PR requires explicit maintainer approval. This
document describes the workflow; it does not authorize publication.

## Release assets

The base release contains 34 files:

- Nine executables (Linux x86_64, ARM64 and RISC-V; macOS, Windows and
  FreeBSD x86_64/ARM64), with `.exe` on Windows.
- Nine application objects (`.o`, or `.a` on Windows) and nine matching
  `libsmb2-<arch>-<os>.a` static libraries for LGPL relinking.
- `LICENSE`, `LICENCE-LGPL-2.1.txt`, `NOTICE-LGPL.txt`, `RELINK.md`,
  `libsmb2-source.tar.gz` (the hash-verified dependency and application
  build sources), `smbwebclient.1.gz` and `sha256sums.txt`.

Stable releases also include six Linux packages (DEB, RPM and APK for
amd64/arm64), for 40 total assets. Linux packages include the matching
relink objects, source, licenses and instructions under
`/usr/share/doc/smbwebclient/` (RPM/APK licenses also use
`/usr/share/licenses/smbwebclient/`).

## Publication

Workflow: [Zig Release](../.github/workflows/release.yml).

1. A PR changing the release workflow or packaging rehearses a stable
   release automatically. Manual dispatch accepts a stable `vX.Y.Z` version.
   Both use the same nine builds, six Linux packages, complete checksum
   verification, and local npm, wheel and OCI smoke tests. They never
   create a GitHub release or publish to a registry.
2. With approval, update `.github/prerelease-version` in a PR using a fresh
   `vX.Y.Z-rc.N` tag. The merge to master creates that tag. An explicitly
   authorized stable or candidate tag can also be pushed manually.
3. Before release builds, the exact commit must be in master and its
   master push CI must pass. The workflow waits up to ten minutes for CI;
   failure or missing CI blocks publication.
4. The verified 34-file candidate or 40-file stable artifact is uploaded
   to a draft only after building and checking the version, complete file
   set and hashes. The tag must refer to the built commit. The uploaded
   assets and manifest are checked again before making the draft public.
   Only OCI accepts testing; other channels remain stable-only.
   An already published version is never overwritten.

## External distribution

Credentials are managed by the maintainer. Missing optional credentials
or disabled variables skip the corresponding publisher.

| Channel | Destination | Enablement |
|---|---|---|
| APT/RPM/APK/Nix/Scoop | Pinned receivers in vmvarela's package repositories | `PACKAGE_DISTRIBUTION_TOKEN` |
| Homebrew | `vmvarela/homebrew-tap` | `PACKAGE_DISTRIBUTION_TOKEN` |
| AUR | Binary PKGBUILD | `PACKAGE_SSH_KEY` |
| WinGet | `vmvarela.smbwebclient` | `PACKAGE_DISTRIBUTION_TOKEN` |
| npm | `@vmvarela/smbwebclient` | `NPM_TRUSTED_PUBLISHING=true` |
| PyPI | `vmvarela-smbwebclient` | `PYPI_TRUSTED_PUBLISHING=true` |
| OCI | `ghcr.io/vmvarela/smbwebclient` (amd64/arm64) | `OCI_PUBLISHING=true` |

The shared `package-distribution` actions read the catalog at a pinned
commit. Update the pin only after reviewing the catalog and successful
shared CI. Native package generation must verify all configured release
assets. The shared catalog enables OCI testing releases with their exact
version tag; only a stable release can update `latest`. OCI requires host
networking because the server listens on loopback.

## Verifying a download

Download `sha256sums.txt` alongside the chosen executable. Verify the
selected file rather than requiring all other release assets:

```sh
grep '  smbwebclient-x86_64-linux$' sha256sums.txt | sha256sum -c -
./smbwebclient-x86_64-linux --version
```

On macOS, use `shasum -a 256 -c -` and the matching file name.
On Windows, compare `Get-FileHash -Algorithm SHA256` with its manifest entry.
The embedded version must match the release tag. See [RELINK](../packaging/RELINK.md)
for offline source rebuild and relinking.

## Maintenance and limitations

The weekly Zig dependency updater proposes PRs, never auto-merges them.
Its configured base must match the default branch. The current artifacts
are unsigned; macOS Gatekeeper and Windows SmartScreen may warn.
Native Windows x86_64 is tested against Windows Server 2025, including
SMB 3.1.1. Windows ARM64 is cross-compile/relink validated only. 32-bit
targets are not supported. Use an external TLS proxy for HTTPS; see
[HTTPS proxy](https-proxy.md) and [compatibility matrix](compat-matrix.md).
