# SMB compatibility matrix (Zig backend + libsmb2 7.0.0)

Date: 2026-12-30 · Host: macOS arm64 · Zig 0.17.1 · libsmb2 7.0.0 (repository pin)

Clients and servers tested (disposable containers, synthetic credentials
provided only through environment variables/shell arguments, never committed;
fixtures and containers removed after testing):

- **Samba 4.17.12** — local image `smbwebclient-test-samba:bookworm-local`
  (the same as spike/pass 1-3), custom `smb.conf` with `src`/ `dst` shares.
- **Samba 4.12.2** — image `dperson/samba:latest` with its default
  configuration and `src`/`dst` shares configured via flags.
- `smbwebclient serve` on loopback, real HTTP (Bearer/JSON), same credentials
  on both servers.

## HTTP matrix by server

Actual HTTP status returned by `smbwebclient` (relevant detail in parentheses).
Copy is asynchronous: the table shows the HTTP status when creating the job
and its final state.

| Operation | Samba 4.17.12 | Samba 4.12.2 (`dperson/samba:latest`) |
| --- | --- | --- |
| login + enumerate shares | 200 (`src`, `dst`, `IPC$`) | 200 (`src`, `dst`, `IPC$`) |
| list root | 200 | 200 |
| list subdirectory | 200 | 200 |
| download (hash) | 200 (identical hash) | 200 (identical hash) |
| upload | 200 | 400 (see diagnosis) |
| mkdir | 200 | 200 |
| rename file | 200 | 400 |
| rename directory | 200 | 400 |
| delete → trash | 200 (128-bit hex `id`) | 400 |
| restore | 200 | 400 |
| purge file | 200 | 400 |
| purge tree | 200 | 400 |
| copy cross-share | 202 → job `done` (`error:null`) | 202 → job `error` (`error:"bad request"`) |
| Unicode name | download 200 + upload 200 (hash OK) | download 200 (hash OK) + upload 400 |

Notes:
- In 4.12.2, HTTP 400 for write/rename/unlink corresponds to
  `STATUS_NOT_SUPPORTED` returned by Samba; the API responds with HTTP 400
  without exposing the raw NTSTATUS to the client. Upload fails during the
  final rename of the temporary file (same cause); mkdir does not use SET_INFO
  and works; copy creates the job (202), but the worker fails when renaming
  the temporary file (`error:"bad request"`).
- **Windows/macOS servers**: not tested in this December 30 matrix. See the
  native Windows CI update below.

## Control using `smbclient` on Samba 4.12.2 (same credentials/share)

Inside the `dperson/samba:latest` container (which includes `smbclient`),
against the same `dst` share and synthetic user:

```sh
smbclient //127.0.0.1/dst -U alice%<ALICE_PASSWORD> \
  -c 'ls ctrl1.txt; rename ctrl1.txt ctrl2.txt; ls ctrl2.txt; del ctrl1.txt'
```

Result (`rc=0`, but both commands fail on the server and the file remains):

```text
NT_STATUS_NOT_SUPPORTED renaming files \ctrl1.txt -> \ctrl2.txt
NT_STATUS_NOT_SUPPORTED deleting remote file \ctrl1.txt
```

Also tested with `-m SMB2_10`, `SMB3_00`, `SMB3_02` and `SMB3_11`:
same `NT_STATUS_NOT_SUPPORTED` in all cases (the server rejects NT1/SMB2_02
because `server min protocol = SMB2_10`). **The rename/unlink failure on
4.12 is not specific to libsmb2**: Samba's own client fails too.

## Diagnostic experiment: limit the dialect (temporary, outside the tree)

A temporary copy of the repository was made outside the working tree and
removed after testing; the repository was unchanged. Only the copy of
`src/smb.zig` was patched: `smb2_set_version(ctx, <value>)` in `newContext`
and logging `smb2_get_dialect(ctx)` after connecting. A temporary binary
was compiled and tested with rename (HTTP `/api/rename`) and unlink
(HTTP `/api/trash/purge` on a trashed file, which calls `smb2_unlink`)
against both servers:

| Server | Dialect cap | Negotiated dialect (`smb2_get_dialect`) | rename HTTP | unlink HTTP |
| --- | --- | --- | --- | --- |
| 4.17.12 | `SMB2_VERSION_ANY3` | `0x0311` | 200 | 200 |
| 4.17.12 | `SMB2_VERSION_0302` | `0x0302` | 200 | 200 |
| 4.12.2 | `SMB2_VERSION_ANY3` | `0x0311` | 400 | 400 |
| 4.12.2 | `SMB2_VERSION_0302` | `0x0302` | 400 | 400 |

The result does not change with the dialect: neither 3.0.2 nor 3.1.1 avoids
`STATUS_NOT_SUPPORTED` on 4.12.

Additional diagnosis (same 4.12.2 container, `-g 'vfs objects ='` to disable
the default VFS stack): `smbclient` rename and delete work, and the temporary
binary using `ANY3` also returns 200 for rename and unlink. The default
`smb.conf` of `dperson/samba:latest` includes
`vfs objects = catia fruit recycle streams_xattr`; user xattrs are not
supported on Docker Desktop (macOS) bind mounts (`setxattr` on
`/shares` returns `ENOTSUP`). That VFS stack causes Samba 4.12 to return
`STATUS_NOT_SUPPORTED` for operations involving SET_INFO/disposition.
The dialect and the format of libsmb2 PDUs are not the cause.

## References to the pinned libsmb2 7.0.0 source

- **rename**: `smb2_rename_async()` calls `smb2_new_name_async()` with
  `SMB2_FILE_RENAME_INFORMATION` (`0x0A`, `include/smb2/smb2.h:572`), which
  sends a compound CREATE + SET_INFO + CLOSE with
  `replace_if_exist = 0` — `lib/libsmb2.c:3420-3431` (and
  `smb2_new_name_async` ~`lib/libsmb2.c:3313-3412`; encoding in
  `lib/smb2-cmd-set-info.c`).
- **unlink/rmdir**: `smb2_unlink_internal()` opens with
  `create_options = SMB2_FILE_DELETE_ON_CLOSE | SMB2_FILE_OPEN_REPARSE_POINT`
  and a compound CLOSE (without SET_INFO); `smb2_unlink_async` uses
  `is_dir=0` and `smb2_rmdir_async` uses `is_dir=1` —
  `lib/libsmb2.c:2495-2568` (adjacent `smb2_unlink/rmdir_async` to ~2580).

## Conclusion

- **Samba 4.17.12**: compatible with the full cycle (files, directories,
  trash, cross-share copy, Unicode).
- **Samba 4.12.2 (`dperson/samba:latest`)**: login/read/download/mkdir work;
  rename and unlink (therefore upload, trash and copy) return
  `STATUS_NOT_SUPPORTED` → HTTP 400 / job `error`. The cause is isolated to
  the container's default VFS stack on a bind mount without xattrs, not the
  SMB dialect or libsmb2 (smbclient fails too; disabling `vfs objects` works).
- Client behavior is unchanged and libsmb2 is not forked: the failure is
  specific to the server/environment of that 4.12 image. There is no evidence
  of a client problem for Samba 4.12 on native Linux (ext4 with xattrs) or with
  appropriate `vfs objects`. To run a functional 4.12 container on macOS
  Docker Desktop, use `-g 'vfs objects ='` or a Linux volume with xattrs.

## Update: mandatory signing (#34)

The matrix above covers the December 30 review; it has not been repeated
against Samba 4.12.2. PR #49 CI verifies
Samba 4.17.12 with optional signing: the client requires signing, rejects
an unsigned guest session accepted by `smbclient`, and verifies upload and
download on a share requiring SMB3 encryption. Encryption is not forced
globally by smbwebclient; require it on the server/share when confidentiality
is needed.


## Update: native Windows SMB server (#39)

[CI run 53066949817](https://github.com/vmvarela/smbwebclient/actions/runs/53066949817)
on January 1, 2027, tested the x86_64 Windows build against the native
LanmanServer service on the standard GitHub-hosted Windows Server 2025
Datacenter runner (10.0.26100). `Get-SmbOpenFile` correlated the active upload
handle to `Get-SmbSession`, which reported SMB 3.1.1. No Samba, mock, or mapped
Windows SMB client was involved.

| Scenario | Result |
| --- | --- |
| Local-user authentication and share enumeration | Pass |
| Upload, download, listing and rename (independent NTFS SHA-256 checks) | Pass |
| File deletion, restore, purge and isolation between two accounts | Pass |
| Directory deletion and restore (including empty directory, no legacy override) | Pass |
| Cross-share directory copy, rename and nested directory restore | Pass |
| NTFS access restrictions | Pass |
| Alternate data stream and writable junction target preservation | Pass |
| Logout and token invalidation | Pass |

The native suite runs in the existing Windows CI job, with random synthetic
credentials, two temporary shares, a loopback connection, and a temporary
inbound SMB firewall block. It uses no extra infrastructure.

The test exposed two interoperability defects: the Windows process needed
explicit Winsock initialization; and directory restoration needed the parent
directory to allow the server's own rename operation. The latter retries only
a definitive sharing violation and retains a no-share-delete handle, verifies
parent identity, and keeps the archive until publication is verified. See
[MS-FSA FileRenameInformation](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-fsa/87f86c9b-6c2a-4803-84b7-131a74a434fa)
and [FSCTL_SET_REPARSE_POINT](https://learn.microsoft.com/en-us/windows-hardware/drivers/ifs/fsctl-set-reparse-point).

The test covers local accounts and a local SMB connection on Windows Server
2025 x86_64. It does not establish interoperability with all Windows versions,
domain environments, macOS SMB servers, remote networks, or a native ARM64
Windows runtime. The Windows HTTP body/read-write idle socket timeout warning
observed during debugging remains separate from the absolute header deadline.


## Update: AES-GMAC signing review (#52)

[Samba's CVE-2026-126983 advisory](https://www.samba.org/samba/security/CVE-2026-126983.html)
describes a nonce-reuse flaw specific to AES-GMAC signing, including SMB3
multichannel session binding. The pinned libsmb2 7.0.0 source (tag commit
[`62a861a`](https://github.com/sahlberg/libsmb2/tree/62a861a043fadb69ee375464efb17e94099f8f76))
was checked rather than inferring the signing algorithm from the dialect:

- [Negotiation](https://github.com/sahlberg/libsmb2/blob/62a861a043fadb69ee375464efb17e94099f8f76/lib/smb2-cmd-negotiate.c#L177-L194)
  sends preauthentication and encryption contexts, not a signing algorithm
  list. The [reply parser](https://github.com/sahlberg/libsmb2/blob/62a861a043fadb69ee375464efb17e94099f8f76/lib/smb2-cmd-negotiate.c#L425-L431)
  does not select a signing algorithm.
- [Signature computation](https://github.com/sahlberg/libsmb2/blob/62a861a043fadb69ee375464efb17e94099f8f76/lib/smb2-signing.c#L411-L482)
  uses AES-128-CMAC for SMB 3.x and HMAC-SHA256 for SMB 2.x, including the
  optional accelerated/OpenSSL paths. There is no GMAC signing implementation.
  The [final session setup signature check](https://github.com/sahlberg/libsmb2/blob/62a861a043fadb69ee375464efb17e94099f8f76/lib/libsmb2.c#L1061-L1091)
  rejects a mismatched signature; it does not switch algorithms.
- The client does not advertise multichannel in its
  [connection negotiation](https://github.com/sahlberg/libsmb2/blob/62a861a043fadb69ee375464efb17e94099f8f76/lib/libsmb2.c#L1364-L1383).

This matches the [SMB signing specification](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-smb2/5b570c0b-0854-4324-8fb5-d410692dde3e):
SMB 3.x without a selected signing algorithm uses AES-CMAC. The implicated
AES-GMAC signing path is not reachable with this pinned client. No production
change or new dependency is required. The S9 Samba regression observes the
actual unencrypted SMB 3.1.1 upload session's signing algorithm on the server.
Re-evaluate this finding when updating libsmb2. This does not establish that
other clients sharing an affected SMB server are safe; administrators should
apply the vendor's security updates and require encryption where confidentiality
is needed.
