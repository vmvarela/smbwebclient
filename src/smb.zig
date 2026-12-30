//! libsmb2 7.0.0 sync wrapper. One context per operation (never shared
//! across threads); credentials are passed per call; every context is
//! disconnected and destroyed. No process exit for worker errors.

const std = @import("std");

// Manual bindings for the pinned libsmb2 sync API (mirrors include/smb2/*.h).
const Context = opaque {};
const Fh = opaque {};
const Dir = opaque {};

const Stat64 = extern struct {
    smb2_type: u32,
    smb2_nlink: u32,
    smb2_ino: u64,
    smb2_size: u64,
    smb2_atime: u64,
    smb2_atime_nsec: u64,
    smb2_mtime: u64,
    smb2_mtime_nsec: u64,
    smb2_ctime: u64,
    smb2_ctime_nsec: u64,
    smb2_btime: u64,
    smb2_btime_nsec: u64,
    smb2_attributes: u32,
    smb2_reparse_tag: u32,
};

const DirEnt = extern struct {
    name: [*:0]const u8,
    st: Stat64,
};

const ShareInfo1 = extern struct {
    netname: [*:0]const u8,
    type: u32,
    remark: [*:0]const u8,
};

const ShareEnumReply = extern struct {
    level: u32,
    entries_read: u32,
    total_entries: u32,
    share_info: extern union { info_1: [*]const ShareInfo1 },
};

extern "c" fn smb2_init_context() ?*Context;
extern "c" fn smb2_destroy_context(ctx: *Context) void;
extern "c" fn smb2_get_error(ctx: *Context) [*:0]const u8;
extern "c" fn smb2_set_timeout(ctx: *Context, seconds: c_int) void;
extern "c" fn smb2_set_user(ctx: *Context, user: [*:0]const u8) void;
extern "c" fn smb2_set_domain(ctx: *Context, domain: [*:0]const u8) void;
extern "c" fn smb2_set_password(ctx: *Context, password: [*:0]const u8) void;
extern "c" fn smb2_set_security_mode(ctx: *Context, mode: u16) void;
extern "c" fn smb2_connect_share(ctx: *Context, server: [*:0]const u8, share: [*:0]const u8, user: ?[*:0]const u8) c_int;
extern "c" fn smb2_disconnect_share(ctx: *Context) c_int;
extern "c" fn smb2_share_enum_sync(ctx: *Context, level: c_int) ?*ShareEnumReply;
extern "c" fn smb2_free_data(ctx: *Context, ptr: *anyopaque) void;
extern "c" fn smb2_opendir(ctx: *Context, path: [*:0]const u8) ?*Dir;
extern "c" fn smb2_readdir(ctx: *Context, dir: *Dir) ?*DirEnt;
extern "c" fn smb2_closedir(ctx: *Context, dir: *Dir) void;
extern "c" fn smb2_open(ctx: *Context, path: [*:0]const u8, flags: c_int) ?*Fh;
extern "c" fn smb2_close(ctx: *Context, fh: *Fh) c_int;
extern "c" fn smb2_fstat(ctx: *Context, fh: *Fh, st: *Stat64) c_int;
extern "c" fn smb2_pread(ctx: *Context, fh: *Fh, buf: [*]u8, count: u32, offset: u64) c_int;

const SMB2_NEGOTIATE_SIGNING_ENABLED: u16 = 0x0001;
const SMB2_SHARE_INFO_1: c_int = 1;
const SMB2_TYPE_DIRECTORY: u32 = 0x00000001;
const SMB2_SHARE_TYPE_HIDDEN: u32 = 0x80000000;
const O_RDONLY: c_int = 0;
const SMB_TIMEOUT_SECONDS: c_int = 30;
const MAX_EAGAIN_RETRIES: u8 = 8;
const MAX_PATH_LEN: usize = 4096;

pub const Error = error{
    InvalidPath,
    LogonFailed,
    AccessDenied,
    NotFound,
    Unavailable,
    OutOfMemory,
};

pub const Creds = struct {
    server: []const u8,
    domain: []const u8,
    user: []const u8,
    password: []const u8,
};

pub const ShareType = enum { disk, print, device, ipc };

pub const Share = struct {
    name: []const u8,
    type: ShareType,
    hidden: bool,
};

pub const Entry = struct {
    name: []const u8,
    is_dir: bool,
    size: u64,
};

fn zeroize(s: []u8) void {
    for (s) |*b| {
        const vp: *volatile u8 = @volatileCast(b);
        vp.* = 0;
    }
}

fn dupZ(allocator: std.mem.Allocator, s: []const u8) Error![:0]u8 {
    const buf = try allocator.allocSentinel(u8, s.len, 0);
    @memcpy(buf, s);
    return buf;
}

fn hasControl(s: []const u8) bool {
    for (s) |c| if (c < 0x20 or c == 0x7f) return true;
    return false;
}

fn validShareName(share: []const u8) bool {
    if (share.len == 0 or share.len > 255 or hasControl(share)) return false;
    return std.mem.indexOfAny(u8, share, "/\\") == null;
}

/// Sanitize arbitrary bytes to valid UTF-8, replacing each invalid byte with U+FFFD.
pub fn sanitizeUtf8(allocator: std.mem.Allocator, bytes: []const u8) Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try appendSanitized(&out, allocator, bytes);
    return out.toOwnedSlice(allocator);
}

fn appendSanitized(out: *std.ArrayList(u8), allocator: std.mem.Allocator, bytes: []const u8) Error!void {
    var i: usize = 0;
    while (i < bytes.len) {
        const seq_len = std.unicode.utf8ByteSequenceLength(bytes[i]) catch {
            try out.appendSlice(allocator, "\u{FFFD}");
            i += 1;
            continue;
        };
        if (i + seq_len > bytes.len or !std.unicode.utf8ValidateSlice(bytes[i .. i + seq_len])) {
            try out.appendSlice(allocator, "\u{FFFD}");
            i += 1;
            continue;
        }
        try out.appendSlice(allocator, bytes[i .. i + seq_len]);
        i += seq_len;
    }
}

/// Canonicalize a share-relative path: reject NUL/control, >4096 bytes, and
/// "."/".." segments. Root is "". Segments are joined with a backslash.
pub fn canonicalizePath(allocator: std.mem.Allocator, raw: []const u8) Error![]u8 {
    if (raw.len > MAX_PATH_LEN) return error.InvalidPath;
    if (hasControl(raw)) return error.InvalidPath;
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    var it = std.mem.tokenizeAny(u8, raw, "/\\");
    while (it.next()) |seg| {
        if (std.mem.eql(u8, seg, ".") or std.mem.eql(u8, seg, "..")) return error.InvalidPath;
        if (out.items.len > 0) try out.append(allocator, '\\');
        try appendSanitized(&out, allocator, seg);
    }
    return out.toOwnedSlice(allocator);
}

fn mapStatus(status: c_int, ctx: *Context) Error {
    const err_text = std.mem.span(smb2_get_error(ctx));
    std.debug.print("smb: {s} (status {d})\n", .{ err_text, status });

    if (std.mem.indexOf(u8, err_text, "STATUS_LOGON_FAILURE") != null or
        std.mem.indexOf(u8, err_text, "STATUS_ACCOUNT_") != null or
        std.mem.indexOf(u8, err_text, "STATUS_PASSWORD_EXPIRED") != null or
        std.mem.indexOf(u8, err_text, "STATUS_INVALID_LOGON_HOURS") != null)
        return error.LogonFailed;
    if (std.mem.indexOf(u8, err_text, "STATUS_ACCESS_DENIED") != null or
        std.mem.indexOf(u8, err_text, "STATUS_NETWORK_ACCESS_DENIED") != null)
        return error.AccessDenied;
    if (std.mem.indexOf(u8, err_text, "STATUS_OBJECT_NAME_NOT_FOUND") != null or
        std.mem.indexOf(u8, err_text, "STATUS_OBJECT_PATH_NOT_FOUND") != null or
        std.mem.indexOf(u8, err_text, "STATUS_OBJECT_PATH_INVALID") != null or
        std.mem.indexOf(u8, err_text, "STATUS_NO_SUCH_FILE") != null or
        std.mem.indexOf(u8, err_text, "STATUS_BAD_NETWORK_NAME") != null)
        return error.NotFound;

    // errno values shared by POSIX and the Windows CRT (EACCES/ENOENT/...).
    return switch (-status) {
        13 => error.AccessDenied,
        2, 20 => error.NotFound,
        22 => error.InvalidPath,
        else => error.Unavailable,
    };
}

fn newContext(allocator: std.mem.Allocator, creds: Creds) Error!*Context {
    if (creds.server.len == 0 or creds.server.len > 1024 or hasControl(creds.server)) return error.InvalidPath;
    if (std.mem.indexOfScalar(u8, creds.user, 0) != null or std.mem.indexOfScalar(u8, creds.domain, 0) != null) return error.InvalidPath;
    const user = try dupZ(allocator, creds.user);
    const domain = try dupZ(allocator, creds.domain);
    const password = try dupZ(allocator, creds.password);
    defer zeroize(password);
    const ctx = smb2_init_context() orelse return error.OutOfMemory;
    errdefer smb2_destroy_context(ctx);
    smb2_set_timeout(ctx, SMB_TIMEOUT_SECONDS);
    smb2_set_security_mode(ctx, SMB2_NEGOTIATE_SIGNING_ENABLED);
    smb2_set_user(ctx, user.ptr);
    smb2_set_domain(ctx, domain.ptr);
    smb2_set_password(ctx, password.ptr);
    return ctx;
}

fn connectShare(ctx: *Context, allocator: std.mem.Allocator, creds: Creds, share: []const u8) Error!void {
    const server = try dupZ(allocator, creds.server);
    const share_z = try dupZ(allocator, share);
    const rc = smb2_connect_share(ctx, server.ptr, share_z.ptr, null);
    if (rc < 0) return mapStatus(rc, ctx);
}

pub fn enumShares(allocator: std.mem.Allocator, creds: Creds) Error![]Share {
    const ctx = try newContext(allocator, creds);
    defer smb2_destroy_context(ctx);
    try connectShare(ctx, allocator, creds, "IPC$");
    defer _ = smb2_disconnect_share(ctx);

    const rep = smb2_share_enum_sync(ctx, SMB2_SHARE_INFO_1) orelse return mapStatus(0, ctx);
    defer smb2_free_data(ctx, rep);

    var shares: std.ArrayList(Share) = .empty;
    errdefer shares.deinit(allocator);
    var i: u32 = 0;
    while (i < rep.entries_read) : (i += 1) {
        const info = rep.share_info.info_1[i];
        const raw_type = info.type;
        const stype: ShareType = switch (raw_type & 0x3) {
            0 => .disk,
            1 => .print,
            2 => .device,
            else => .ipc,
        };
        try shares.append(allocator, .{
            .name = try sanitizeUtf8(allocator, std.mem.span(info.netname)),
            .type = stype,
            .hidden = (raw_type & SMB2_SHARE_TYPE_HIDDEN) != 0,
        });
    }
    return shares.toOwnedSlice(allocator);
}

pub fn list(allocator: std.mem.Allocator, creds: Creds, share: []const u8, path: []const u8) Error![]Entry {
    if (!validShareName(share)) return error.InvalidPath;
    const cpath = try canonicalizePath(allocator, path);
    const cpath_z = try dupZ(allocator, cpath);

    const ctx = try newContext(allocator, creds);
    defer smb2_destroy_context(ctx);
    try connectShare(ctx, allocator, creds, share);
    defer _ = smb2_disconnect_share(ctx);

    const dir = smb2_opendir(ctx, cpath_z.ptr) orelse return mapStatus(0, ctx);
    defer smb2_closedir(ctx, dir);

    var entries: std.ArrayList(Entry) = .empty;
    errdefer entries.deinit(allocator);
    while (smb2_readdir(ctx, dir)) |ent| {
        const raw = std.mem.span(ent.name);
        if (std.mem.eql(u8, raw, ".") or std.mem.eql(u8, raw, "..")) continue;
        try entries.append(allocator, .{
            .name = try sanitizeUtf8(allocator, raw),
            .is_dir = ent.st.smb2_type == SMB2_TYPE_DIRECTORY,
            .size = ent.st.smb2_size,
        });
    }
    return entries.toOwnedSlice(allocator);
}

pub const DownloadFile = struct {
    ctx: *Context,
    fh: *Fh,
    size: u64,

    pub fn close(self: *DownloadFile) void {
        _ = smb2_close(self.ctx, self.fh);
        _ = smb2_disconnect_share(self.ctx);
        smb2_destroy_context(self.ctx);
    }

    pub fn readAt(self: *DownloadFile, buf: []u8, offset: u64) Error!usize {
        var tries: u8 = 0;
        while (true) {
            const n = smb2_pread(self.ctx, self.fh, buf.ptr, @intCast(@min(buf.len, std.math.maxInt(u32))), offset);
            if (n >= 0) return @intCast(n);
            if (n == -11 or n == -35) { // EAGAIN: Linux=11, macOS/BSD=35
                tries += 1;
                if (tries > MAX_EAGAIN_RETRIES) {
                    std.debug.print("smb: pread EAGAIN retries exhausted\n", .{});
                    return error.Unavailable;
                }
                continue;
            }
            return mapStatus(n, self.ctx);
        }
    }
};

/// Open a file for download and stat it before any HTTP headers are sent.
pub fn openDownload(allocator: std.mem.Allocator, creds: Creds, share: []const u8, path: []const u8) Error!DownloadFile {
    if (!validShareName(share)) return error.InvalidPath;
    const cpath = try canonicalizePath(allocator, path);
    if (cpath.len == 0) return error.InvalidPath;
    const cpath_z = try dupZ(allocator, cpath);

    const ctx = try newContext(allocator, creds);
    var connected = false;
    errdefer {
        if (connected) _ = smb2_disconnect_share(ctx);
        smb2_destroy_context(ctx);
    }

    try connectShare(ctx, allocator, creds, share);
    connected = true;

    const fh = smb2_open(ctx, cpath_z.ptr, O_RDONLY) orelse return mapStatus(0, ctx);
    errdefer _ = smb2_close(ctx, fh);

    var st: Stat64 = undefined;
    const frc = smb2_fstat(ctx, fh, &st);
    if (frc < 0) return mapStatus(frc, ctx);
    if (st.smb2_type == SMB2_TYPE_DIRECTORY) return error.NotFound;

    return .{ .ctx = ctx, .fh = fh, .size = st.smb2_size };
}

test "canonicalizePath: root and separators" {
    const alloc = std.testing.allocator;
    const root = try canonicalizePath(alloc, "");
    defer alloc.free(root);
    try std.testing.expectEqualStrings("", root);

    const nested = try canonicalizePath(alloc, "/dir//sub/file.txt");
    defer alloc.free(nested);
    try std.testing.expectEqualStrings("dir\\sub\\file.txt", nested);

    const back = try canonicalizePath(alloc, "a\\b");
    defer alloc.free(back);
    try std.testing.expectEqualStrings("a\\b", back);
}

test "canonicalizePath: rejects dot segments, control, too long" {
    const alloc = std.testing.allocator;
    try std.testing.expectError(error.InvalidPath, canonicalizePath(alloc, "."));
    try std.testing.expectError(error.InvalidPath, canonicalizePath(alloc, "a/../b"));
    try std.testing.expectError(error.InvalidPath, canonicalizePath(alloc, "a/\x00b"));
    try std.testing.expectError(error.InvalidPath, canonicalizePath(alloc, "a\nb"));
    const long = try alloc.alloc(u8, MAX_PATH_LEN + 1);
    defer alloc.free(long);
    @memset(long, 'a');
    try std.testing.expectError(error.InvalidPath, canonicalizePath(alloc, long));
}

test "sanitizeUtf8: invalid bytes become U+FFFD" {
    const alloc = std.testing.allocator;
    const out = try sanitizeUtf8(alloc, "ok\xff\xfe");
    defer alloc.free(out);
    try std.testing.expectEqualStrings("ok\u{FFFD}\u{FFFD}", out);
    const valid = try sanitizeUtf8(alloc, "caf\xc3\xa9");
    defer alloc.free(valid);
    try std.testing.expectEqualStrings("caf\u{e9}", valid);
}
