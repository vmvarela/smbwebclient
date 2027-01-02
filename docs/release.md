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

1. Release Drafter updates the release notes on ordinary merges. Nothing
   is published.
2. With approval, set `.github/release-version` in a PR to a fresh
   `vX.Y.Z-rc.N` or `vX.Y.Z`. Merging to master triggers publication;
   manually pushed version tags are also supported.
3. The exact commit must pass master CI. The matrix builds executables
   and relink objects; assembly verifies the base assets, builds the
   six Linux packages for a stable version, tests relinking and verifies
   the complete checksums.
4. Release Drafter prepares the notes and attaches the assets to a draft.
   The workflow checks the uploaded names and hashes before publishing.
   A published version or tag pointing to a different commit is rejected.
5. Distribution starts only once the release is public. OCI accepts
   testing releases; other channels remain stable-only.

A manual run (with a version input), or a PR changing release workflow
or packaging, rehearses the same build and uses Release Drafter in
dry-run mode. It never creates a tag, release or registry publication.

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
shared CI. The APT/RPM/APK/Nix/Scoop receivers are notified with the generic
`repository_dispatch` event type `update-package` and
`client_payload.package=smbwebclient` plus `client_payload.version`, per
section 4 of `docs/receivers.md` in `vmvarela/package-distribution`; there is
no per-project `update-smbwebclient` event, and the receivers do not listen
for one. Native package generation must verify all configured release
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
