const std = @import("std");

// libsmb2 7.0.0 core sources (lib/CMakeLists.txt SMB2_CORE_SOURCES),
// excluding krb5-wrapper.c: Kerberos is optional and the spike uses
// built-in NTLMSSP only. No config.h is generated: compat.h defaults apply.
const smb2_sources = [_][]const u8{
    "aes.c",          "aes_apple.c",        "aes_reference.c", "aes128ccm.c",
    "alloc.c",        "asn1-ber.c",         "compat.c",        "errors.c",
    "hmac-md5.c",     "hmac.c",             "init.c",          "libsmb2.c",
    "md4c.c",         "md5.c",              "ntlmssp.c",       "pdu.c",
    "quic.c",         "sha1.c",             "sha224-256.c",    "sha384-512.c",
    "smb2-cmd-cancel.c", "smb2-cmd-close.c", "smb2-cmd-create.c", "smb2-cmd-echo.c",
    "smb2-cmd-error.c", "smb2-cmd-flush.c", "smb2-cmd-ioctl.c", "smb2-cmd-lock.c",
    "smb2-cmd-logoff.c", "smb2-cmd-negotiate.c", "smb2-cmd-notify-change.c", "smb2-cmd-oplock-break.c",
    "smb2-cmd-query-directory.c", "smb2-cmd-query-info.c", "smb2-cmd-read.c", "smb2-cmd-session-setup.c",
    "smb2-cmd-set-info.c", "smb2-cmd-tree-connect.c", "smb2-cmd-tree-disconnect.c", "smb2-cmd-write.c",
    "smb2-data-file-info.c", "smb2-data-filesystem-info.c", "smb2-data-reparse-point.c", "smb2-data-security-descriptor.c",
    "smb2-share-enum.c", "smb2-signing.c", "smb3-seal.c", "smbdirect.c",
    "socket.c", "spnego-wrapper.c", "sync.c", "timestamps.c", "unicode.c", "usha.c",
};

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const dep = b.dependency("libsmb2", .{ .target = target, .optimize = optimize });

    const lib_mod = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true });
    const lib = b.addLibrary(.{ .name = "smb2", .linkage = .static, .root_module = lib_mod });
    if (target.result.os.tag == .windows and target.result.abi == .gnu) {
        // First, so config/asprintf.h shadows libsmb2's shim (see that file).
        lib_mod.addIncludePath(b.path("config"));
    }
    lib_mod.addIncludePath(dep.path("include"));
    lib_mod.addIncludePath(dep.path("include/smb2"));
    lib_mod.addIncludePath(dep.path("lib"));
    lib_mod.addIncludePath(b.path("config"));

    var cflags: std.ArrayList([]const u8) = .empty;
    cflags.appendSlice(b.allocator, &.{ "-std=gnu99", "-DHAVE_CONFIG_H" }) catch @panic("oom");
    if (target.result.os.tag == .windows) {
        // compat.h keys its Windows branch off _WINDOWS/__MINGW32__ (zig
        // defines neither); disable zig-mingw's asprintf/vasprintf decls,
        // which collide with libsmb2's bundled asprintf.h shim.
        // gnu11: libsmb2 headers typedef t_socket twice (legal since C11).
        // -include winsock2.h: zig's windows.h errors if winsock comes later.
        // -U_GNU_SOURCE: drops zig-mingw asprintf/vasprintf decls that clash
        // with libsmb2's bundled asprintf.h shim.
        cflags.appendSlice(b.allocator, &.{ "-D_WINDOWS", "-std=gnu11", "-include", "spike_preinclude.h" }) catch @panic("oom");
    }
    lib_mod.addCSourceFiles(.{ .root = dep.path("lib"), .files = &smb2_sources, .flags = cflags.items });

    if (target.result.os.tag == .windows) {
        lib_mod.linkSystemLibrary("ws2_32", .{});
        lib_mod.linkSystemLibrary("bcrypt", .{});
        lib_mod.addCSourceFile(.{ .file = b.path("src/winshim.c"), .flags = &.{ "-std=gnu11" } });
    }
    b.installArtifact(lib);

    const exe_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    const exe = b.addExecutable(.{ .name = "smb-spike", .root_module = exe_mod });
    exe_mod.addIncludePath(dep.path("include"));
    exe_mod.linkLibrary(lib);
    b.installArtifact(exe);

    const run = b.addRunArtifact(exe);
    b.step("run", "Run the spike").dependOn(&run.step);
}
