# Zig + libsmb2 feasibility spike (phase 0)

Goal: prove that this project can be rebuilt in Zig with libsmb2 as the SMB
client, as a single static binary per target, before committing to the full
migration (see issue #24).

## What this is

- `build.zig` compiles the pinned libsmb2 7.0.0 sources
  (`git+https://github.com/sahlberg/libsmb2#libsmb2-7.0.0`) into a static
  library with the Zig build system: no CMake, no `config.h` generation
  (a minimal hand-written one lives in `config/config.h`), no Kerberos
  (`krb5-wrapper.c` excluded; built-in NTLMSSP is used).
- `src/main.zig` is a small CLI over the libsmb2 sync API
  (`shares`, `ls`, `get`). Credentials come from `SMB_USER` /
  `SMB_PASSWORD` / `SMB_DOMAIN` environment variables, never argv.
  Signing is requested (`SMB2_NEGOTIATE_SIGNING_ENABLED`).
  Downloads stream through a fixed 1 MiB buffer and print a SHA-256.

## Verified (macOS arm64 host, zig 0.17.1)

Against a disposable Samba container (synthetic users, share, and files;
nothing real is committed):

- `shares` — IPC$ enumeration with real password auth.
- Wrong password is rejected (`STATUS_LOGON_FAILURE`).
- `ls` of the share root and a subdirectory. Note: the SMB root path is
  `""`, not `"."`.
- `get` of a 64 MiB file: byte-identical (SHA-256 match), bounded memory.
- Two concurrent processes with different credentials downloading at once.

Cross-compilation (compile-only evidence, from the macOS host):

| Target | Result |
| --- | --- |
| x86_64-linux-gnu | builds, and runs (verified in a Linux container) |
| aarch64-linux-gnu | builds |
| x86_64-windows-gnu | builds (see Windows notes) |
| aarch64-windows-gnu | builds (see Windows notes) |
| x86_64-macos | builds |
| aarch64-macos | builds, and runs natively |

## Windows notes

Windows is compile-verified only; there was no Windows host to run it.
Getting `*-windows-gnu` to build required, in `build.zig`/`config/`:

- `-D_WINDOWS`: libsmb2's `compat.h` keys its Windows branch off
  `_WINDOWS`/`__MINGW32__`, which zig-cc does not define.
- A pre-included `winsock2.h` shim: zig's `windows.h` errors when
  winsock2 is included after it, and `compat.h` includes `windows.h` first.
- An empty `config/asprintf.h` shadowing libsmb2's shim (windows-gnu
  only): zig's mingw `stdio.h` already declares `asprintf`/`vasprintf`.
- `src/winshim.c`: zig's mingw runtime lacks `random`, `srandom`,
  `getlogin_r`, `writev`, `readv`, which libsmb2 expects from the CRT.
- `-std=gnu11` for libsmb2 TUs: its headers typedef `t_socket` twice in
  the Windows branch (legal since C11).

The `*-windows-msvc` ABI also compiles the C sources but linking needs
Windows SDK import libraries (`ws2_32`, `bcrypt`), unavailable on this host.

## Not covered by this spike

- SMB3 encryption negotiation (signing only), write operations.
- Native runs on Windows and on Linux aarch64.
- Static linking completeness / LGPL relinkability of release artifacts.
- Performance beyond the 64 MiB local transfer above.

## Reproduce

```sh
zig build
SMB_USER=... SMB_PASSWORD=... ./zig-out/bin/smb-spike shares <host>[:<port>]
SMB_USER=... SMB_PASSWORD=... ./zig-out/bin/smb-spike ls <host>[:<port>] <share> [path]
SMB_USER=... SMB_PASSWORD=... ./zig-out/bin/smb-spike get <host>[:<port>] <share> <path> <local-out>
zig build -Dtarget=x86_64-linux-gnu --prefix out-x86_64-linux-gnu
```

Host quirk: on macOS 27.3 with zig 0.17.1, native builds fail while
parsing the SDK (`/tmp/zr_macos_sdk_wrapper`); seeding that wrapper with
symlinks to a real SDK plus its `SDKSettings.json` works around it. This
is a host/toolchain issue, not a project one.
