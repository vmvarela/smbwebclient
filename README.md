<p align="center">
  <a href="https://github.com/vmvarela/smbwebclient/actions/workflows/ci.yml"><img src="https://github.com/vmvarela/smbwebclient/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/vmvarela/smbwebclient/actions/workflows/release.yml"><img src="https://github.com/vmvarela/smbwebclient/actions/workflows/release.yml/badge.svg" alt="Zig Release"></a>
  <a href="https://github.com/vmvarela/smbwebclient/blob/next/LICENSE"><img src="https://img.shields.io/github/license/vmvarela/smbwebclient" alt="License"></a>
</p>

# smbwebclient

A web-based file browser for SMB/CIFS network shares, written in Zig with a
single native binary and an embedded web UI. It links libsmb2 statically and
serves HTTP on loopback (`127.0.0.1`) only.

## Installation

Prebuilt binaries are published as GitHub Releases. Each release ships 9
targets:

- `smbwebclient-{x86_64,aarch64}-{linux,macos}`
- `smbwebclient-{x86_64,aarch64}-windows.exe`
- `smbwebclient-riscv64-linux`
- `smbwebclient-{x86_64,aarch64}-freebsd`

Stable releases additionally include `.deb`, `.rpm` and `.apk` packages for
`amd64`/`x86_64` and `arm64`/`aarch64`.

The full release layout (34 files) also includes the application objects
`smbwebclient-<arch>-<os>.o` (`.a` on Windows), the static libraries `libsmb2-<arch>-<os>.a`,
`LICENSE`, `LICENCE-LGPL-2.1.txt`, `NOTICE-LGPL.txt`, `RELINK.md`,
`libsmb2-source.tar.gz`, the gzipped man page `smbwebclient.1.gz`
(generated from `man/smbwebclient.1.scd` with `scdoc`) and `sha256sums.txt`
(checksums of all published release assets, including stable Linux packages,
except the checksum file itself).

```bash
# Verify the downloaded executable (Linux)
grep '  smbwebclient-x86_64-linux$' sha256sums.txt | sha256sum -c -
# macOS: use shasum -a 256 -c - and the matching filename
```

## Usage

Just run the binary — it starts the server and opens your browser:

```bash
./smbwebclient-x86_64-linux
./smbwebclient-x86_64-macos
smbwebclient-x86_64-windows.exe
```

Other commands:

```bash
./smbwebclient-x86_64-linux serve        # start without opening a browser
./smbwebclient-x86_64-linux --discover   # find SMB servers on the local network
./smbwebclient-x86_64-linux --help       # show help
./smbwebclient-x86_64-linux --version    # show version
```

On the login screen, **Find on local network** lists the SMB servers
announced on your LAN; pick one and sign in. Servers that do not announce
themselves will not appear — you can always type the address manually.

The server listens on `127.0.0.1` (port 8080 by default). Set
`SMBWEBCLIENT_PORT` to choose another port:

```bash
SMBWEBCLIENT_PORT=18080 ./smbwebclient-x86_64-linux serve
```

The server speaks plain HTTP and listens on loopback only; do not expose it
directly to the network. HTTP request headers must complete within 10 seconds
of acceptance, independent of partial progress. Bounded JSON and form bodies
have a separate 10-second deadline; streaming file transfers are not subject to it. For HTTPS, terminate TLS in an external
reverse proxy (Caddy) in front of it — see [docs/https-proxy.md](docs/https-proxy.md)
(including its real-origin caveat). SMB server compatibility notes are in
[docs/compat-matrix.md](docs/compat-matrix.md).
All SMB connections (including login, browsing, transfers and trash) require
SMB signing and nonempty user/password credentials. Anonymous/guest sessions and servers
that cannot authenticate signed traffic are unsupported. Failed and in-progress
login attempts share a process-wide budget of five; five failures within a minute
block new attempts for 30 seconds. SMB signing protects integrity, not confidentiality;
libsmb2 automatically uses SMB3 encryption when the server or share requires it.
For confidentiality, configure the SMB server/share to require encryption;
smbwebclient does not expose a client-side mandatory-encryption switch.

### Browsing shares

Use **+** to open the current folder in another tab. Right-click a folder to
open it in a new tab or pin it to Quick access. Click the pin beside a shortcut
to remove it. Middle-click a tab to close it. With a tab focused, use Left
and Right to switch tabs or Delete to close it. Tabs keep separate navigation
histories and search filters. Tabs and pins are cleared on logout or reload.
The browser remembers the choice of Details or Large icons.

Use the chevrons in the navigation pane to browse folders without changing
the active tab. Each branch loads on demand and shows up to 100 more folders
at a time. Use Left and Right to collapse or expand a branch and Up and Down
to move between folders. Enter opens a folder and middle-click opens it in
a new tab. On narrow screens, open the pane with the button next to Back.
Drag files or folders onto a navigation folder to move within a share or copy
between shares. Hold Ctrl (or Alt) to copy within a share; drag local files or
folders there to upload them. Ctrl+C/Ctrl+V also copies within the same share,
and pasting into the same folder chooses an unused copy name. Existing files are
never overwritten by a copy.

When the file list has focus, type the first letters of a name to select it.
Repeat a single letter to cycle through matches. Going back or up to the
parent folder selects the folder you just left.

Click the empty area of the address bar to edit a path. Enter a path from
the share root or a UNC path such as `\\NAS.local\Projects\Design` on the
connected server. Use the same hostname or IP address as at login, including
any nonstandard port. The default port 445 is optional. Search filters only
the current listing.

| Shortcut | Action |
| --- | --- |
| Alt + Left / Right / Up | Go back, forward or up one level |
| Backspace | Go back outside text fields |
| Alt + D | Edit the address |
| F3 or Ctrl + F | Search the current listing |
| Escape in search | Clear the search filter |
| F5 | Refresh the listing |
| Arrows, Home, End | Move within the listing. Hold Shift to extend selection |
| F2 | Rename the selected item. Enter confirms and Escape cancels |
| Ctrl + Shift + N | Name a new folder in place. Enter creates it and Escape cancels |

Some browsers reserve shortcuts for their own controls.

Downloads use the browser’s native download manager without buffering the
whole file in JavaScript. Cancel downloads there; download errors open in a
separate tab rather than replacing the file browser.

Directory copies require nonzero directory file IDs; ambiguous identity matches
across shares are rejected, even when share names differ. Directory copies are
limited to 10,000 entries (including directories) because creation handles remain
open until publication. Larger trees must be split into
smaller operations; servers may impose lower handle limits.

### Recoverable trash (file phase)

Deleted files are captured and verified locally before removal from the SMB
share. The local trash uses a private directory on the machine running the
client. Set `SMBWEBCLIENT_TRASH_DIR` to an absolute path on a local filesystem;
by default it uses `$HOME/.local/state/smbwebclient/trash` (Linux and FreeBSD),
`$HOME/Library/Application Support/smbwebclient/trash` (macOS), or
`%LOCALAPPDATA%/smbwebclient/trash` (Windows). The directory is created with
restrictive permissions; the process account and host administrators are trusted.

The trash is scoped to the signed SMB connection's server address, share, account and
domain, independently of password changes and server restarts. A reassigned server address
or account can inherit its former trash: administrators must clear or segregate that data
before reusing identifiers. Keep the same account spelling for case-sensitive servers. The layout uses bounded readable names and
unique IDs, with a `metadata.json` storing the original path and digest. SMB users
cannot modify this local metadata through the application; restore requests cannot
supply an alternate destination. The digest checks content integrity, not authenticity
against modifications by the trusted process account or host administrators. Keep
an eye on available disk space. Each file is limited to 512 MiB; a directory
operation is limited to 10,000 entries (including directories) and 64 levels.
Browsing limits a directory to 20,000 entries and 4 MiB of names; directory
copy planning also caps names at 4 MiB across the tree. Invalid Unicode names
are rejected instead of being silently rewritten.
If private storage or verified capture fails, the source is not deleted. Files with additional or unverifiable data streams are
rejected. Some SMB servers (including older Samba) expose symbolic links as
ordinary files. Such links cannot be reliably identified by SMB attributes or
file IDs; the local copy may contain the linked file rather than the link.
Directory deletion uses a verified local TAR archive; deletion and restoration
run as background jobs. A conflicting file deletion, restore or purge returns
an error immediately; retry after the current trash operation finishes.
Restoring a directory stages a new tree, never
overwrites the original destination, and retains the archive until publication
is verified. Copy jobs check the published identity and size of individual
files using their retained handle, and verify directory contents and tree
structure. Once publication has occurred, verification runs to completion
even if cancellation is requested. On uncertain publication, inspect the
destination and any staging entries before retrying. Interrupted uploads,
copies or restores clean up only objects whose original creation handles are
still open. If cleanup cannot be proved safe, a hidden
`.smbwebclient-copy-*` or `.smbwebclient-tmp-*` entry may remain for an
administrator to inspect and remove manually while no operation is active.
A recoverable deletion of a directory containing such staging reports a conflict
rather than silently omitting that content.
Servers must report reparse-point support. For older Samba with link traversal
disabled, the administrator can explicitly list trusted shares in
`SMBWEBCLIENT_LEGACY_SAFE_SHARES` (comma-separated `server[:port]/share`, exact
share names, no wildcards). Configure `follow symlinks = no` on each listed
share or inherit it from global Samba settings. Verify the effective value on
the Samba host with `testparm -s --section-name=SHARE --parameter-name="follow symlinks"`
and reconnect after changes. Never list a share that follows links. If a server
hides inaccessible children, deletion may be partial: only verified archived
items are removed, the untouched children remain, and the archive is retained.
Resolve the remaining destination before retrying restoration.
Restores never overwrite existing files and use the
permissions of the destination; original ACLs may not be retained. Old remote
`.smbwebclient-trash` directories are not migrated or purged automatically.
Interrupted captures can leave uncommitted entry directories without a `ready` marker.
Administrators can remove those while smbwebclient is stopped; they are not
eligible for restoration.

## Build from source

Requires Zig 0.17.1.

```bash
zig build -Doptimize=ReleaseSafe
./zig-out/bin/smbwebclient serve
```

The man page source is `man/smbwebclient.1.scd`; `zig build man` (needs
`scdoc` and `gzip`) generates `zig-out/share/man/man1/smbwebclient.1.gz`.

Tests and release tooling:

```bash
zig build test --summary all       # unit tests
python3 test/explorer.py           # offline UI test (Python Playwright + Chromium)
./packaging/release-local.sh       # local multi-target release build into dist/
./test/relink-lgpl.sh              # LGPL relink check (needs dist/ from above)
./test/e2e.sh                      # end-to-end suite (needs Docker for Samba)
```

To reproduce the Explorer checks on Linux, use the installed Chrome or
Chromium executable and the same Playwright version as CI. The first run
exercises the JavaScript fallback and the second uses the Zig navigation
module. Both runs mock the SMB API locally.

```bash
python3 -m venv /tmp/smbwebclient-ui
source /tmp/smbwebclient-ui/bin/activate
python -m pip install -r test/requirements-explorer.txt
export CHROME_BIN="$(command -v google-chrome || command -v chromium)"
python test/explorer.py
zig build-exe src/wasm_api.zig -target wasm32-freestanding -O ReleaseSmall -fno-entry -rdynamic -femit-bin="$VIRTUAL_ENV/app.wasm"
SMBWEBCLIENT_TEST_WASM="$VIRTUAL_ENV/app.wasm" python test/explorer.py
```

The Windows CI job also runs `test/e2e-windows.ps1` against the native SMB
server on a disposable GitHub-hosted runner.

See [docs/release.md](docs/release.md) for the release runbook, verification
steps and the relink recipe.

## LGPL / libsmb2

The binaries statically link libsmb2 (LGPL-2.1). Releases publish the
application object `smbwebclient-<arch>-<os>.o` (`.a` on Windows) and the static library
`libsmb2-<arch>-<os>.a` so libsmb2 can be replaced and the binary relinked
without rebuilding the application. The corresponding source archive includes
the pinned library and build configuration. The recipe and flags are in
[packaging/RELINK.md](packaging/RELINK.md); `test/relink-lgpl.sh` is the executable
example.

## Limitations

- **Unsigned artifacts**: macOS (Gatekeeper) and Windows (SmartScreen) warn
  when running the binaries; there is no signing or notarization.
- **Windows** x86_64 is tested natively against Windows Server 2025 (SMB 3.1.1),
  including file and directory trash. Windows ARM64 is cross-compile/relink
  verified only; other Windows server versions and macOS SMB servers are not
  covered by the native suite. Windows HTTP body/read-write idle socket timeouts
  remain unverified. Absolute HTTP header and small-body deadlines are tested separately.
- **32-bit targets are cut**: `armv7`, `x86-linux` and `x86-windows` fail to
  build on 32-bit because of 64-bit atomics in `src/smb.zig` (lines 1365 and
  1264). Supported targets are the 64-bit ones listed above.
- **Loopback HTTP only**: no in-process TLS; use an external TLS proxy (see
  [docs/https-proxy.md](docs/https-proxy.md)).

## License

MIT License — Copyright (c) 2003-2025 Victor M. Varela. See [LICENSE](LICENSE).
libsmb2 is licensed under LGPL-2.1; see `LICENCE-LGPL-2.1.txt` in the release
assets.

Author: Victor M. Varela <vmvarela@gmail.com>
