# Rebuilding and relinking the LGPL library

The archive `libsmb2-source.tar.gz` contains the exact Zig dependency selected
by the release's `build.zig.zon` hash, alongside the producer source and build
configuration. It is not necessary to download a different source version.

1. Extract the archive into an empty directory.
2. In `build.zig.zon`, replace the `libsmb2` dependency's URL and hash with
   `.path = "libsmb2"`. Modify the included `libsmb2/` sources as desired.
3. With Zig 0.17.1, run
   `zig build libsmb2 -Dtarget=<triple> -Doptimize=ReleaseSafe -Dversion=<version>`.
   This builds the modified library at `zig-out/lib/libsmb2.a`.
4. Link that library with the corresponding released application object
   (`.o` on Unix, `.a` on Windows). Use the same target as the original release.

Examples (substitute the released application object and target):

```sh
zig cc -target x86_64-linux-musl -static smbwebclient-x86_64-linux.o zig-out/lib/libsmb2.a -lpthread -lm -o smbwebclient
zig cc -target aarch64-macos smbwebclient-aarch64-macos.o zig-out/lib/libsmb2.a -o smbwebclient
zig cc -target x86_64-windows-gnu smbwebclient-x86_64-windows.a zig-out/lib/libsmb2.a -lws2_32 -lbcrypt -ladvapi32 -o smbwebclient.exe
```

The included `test/relink-lgpl.sh` demonstrates relinking a modified library.
Verify the release checksums before using the objects. The LGPL terms are in
`LICENCE-LGPL-2.1.txt`; the source archive retains upstream copyright notices.
