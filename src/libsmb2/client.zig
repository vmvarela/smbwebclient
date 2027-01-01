//! Native libsmb2 bindings, connection management and bounded I/O.

const std = @import("std");
const builtin = @import("builtin");

extern "c" fn smbwebclient_winsock_init() c_int;
extern "c" fn smbwebclient_winsock_cleanup() void;

pub fn initNetwork() !void {
    if (builtin.os.tag == .windows) {
        const rc = smbwebclient_winsock_init();
        if (rc != 0) {
            std.debug.print("Winsock initialization failed: {d}\n", .{rc});
            return error.WinsockUnavailable;
        }
    }
}

pub fn deinitNetwork() void {
    if (builtin.os.tag == .windows) smbwebclient_winsock_cleanup();
}

// Manual bindings for the pinned libsmb2 sync API (mirrors include/smb2/*.h).
pub const Context = opaque {};
pub const Fh = opaque {};
const Dir = opaque {};

pub const Stat64 = extern struct {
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

pub extern "c" fn smb2_random_bytes(buf: [*]u8, len: usize) c_int;
pub extern "c" fn smb2_init_context() ?*Context;
pub extern "c" fn smb2_destroy_context(ctx: *Context) void;
pub extern "c" fn smb2_get_error(ctx: *Context) [*:0]const u8;
pub extern "c" fn smb2_set_timeout(ctx: *Context, seconds: c_int) void;
pub extern "c" fn smb2_set_user(ctx: *Context, user: [*:0]const u8) void;
pub extern "c" fn smb2_set_domain(ctx: *Context, domain: [*:0]const u8) void;
pub extern "c" fn smb2_set_password(ctx: *Context, password: [*:0]const u8) void;
pub extern "c" fn smb2_connect_share(ctx: *Context, server: [*:0]const u8, share: [*:0]const u8, user: ?[*:0]const u8) c_int;
pub extern "c" fn smb2_disconnect_share(ctx: *Context) c_int;
pub extern "c" fn smb2_share_enum_sync(ctx: *Context, level: c_int) ?*ShareEnumReply;
pub extern "c" fn smb2_free_data(ctx: *Context, ptr: *anyopaque) void;
pub extern "c" fn smb2_opendir(ctx: *Context, path: [*:0]const u8) ?*Dir;
pub extern "c" fn smb2_readdir(ctx: *Context, dir: *Dir) ?*DirEnt;
pub extern "c" fn smb2_closedir(ctx: *Context, dir: *Dir) void;
pub extern "c" fn smb2_open(ctx: *Context, path: [*:0]const u8, flags: c_int) ?*Fh;
pub extern "c" fn smb2_close(ctx: *Context, fh: *Fh) c_int;
pub extern "c" fn smb2_fsync(ctx: *Context, fh: *Fh) c_int;
pub extern "c" fn smb2_fstat(ctx: *Context, fh: *Fh, st: *Stat64) c_int;
pub extern "c" fn smb2_stat(ctx: *Context, path: [*:0]const u8, st: *Stat64) c_int;
pub extern "c" fn smb2_pread(ctx: *Context, fh: *Fh, buf: [*]u8, count: u32, offset: u64) c_int;
pub extern "c" fn smb2_pwrite(ctx: *Context, fh: *Fh, buf: [*]const u8, count: u32, offset: u64) c_int;
pub extern "c" fn smb2_mkdir(ctx: *Context, path: [*:0]const u8) c_int;
pub extern "c" fn smb2_rmdir(ctx: *Context, path: [*:0]const u8) c_int;
pub extern "c" fn smb2_unlink(ctx: *Context, path: [*:0]const u8) c_int;
pub extern "c" fn smb2_rename(ctx: *Context, oldpath: [*:0]const u8, newpath: [*:0]const u8) c_int;
pub extern "c" fn smb2_get_max_write_size(ctx: *Context) u32;
pub extern "c" fn smb2_set_sign(ctx: *Context, required: c_int) void;
pub extern "c" fn smbwebclient_capture_open(ctx: *?*Context, path: [*:0]const u8, fh: *?*Fh, directory: c_int, want_delete: c_int) c_int;
pub const CaptureDirent = extern struct { inode: u64, attributes: u32, name: [4097]u8 };
pub extern "c" fn smbwebclient_capture_next(ctx: *?*Context, dir: *Fh, entry: *CaptureDirent, restart: c_int) c_int;
pub const DirectoryVisit = *const fn (*anyopaque, [*:0]const u8, u64, u64, u32, u32) callconv(.c) c_int;
pub extern "c" fn smbwebclient_list_open(ctx: *?*Context, path: [*:0]const u8, fh: *?*Fh) c_int;
pub extern "c" fn smbwebclient_list_batch(ctx: *?*Context, dir: *Fh, visit: DirectoryVisit, opaque_data: *anyopaque, restart: c_int) c_int;
pub extern "c" fn smbwebclient_valid_utf16_name(name: [*]const u8, len: usize) c_int;
pub extern "c" fn smbwebclient_restore_create(ctx: *?*Context, path: [*:0]const u8, fh: *?*Fh, directory: c_int) c_int;
pub extern "c" fn smbwebclient_publish_parent(ctx: *?*Context, path: [*:0]const u8, fh: *?*Fh) c_int;
pub extern "c" fn smbwebclient_restore_rename(ctx: *?*Context, fh: *Fh, path: [*:0]const u8, sharing_violation: ?*c_int) c_int;
pub extern "c" fn smbwebclient_supports_reparse(ctx: *?*Context, fh: *Fh) c_int;
pub extern "c" fn smbwebclient_capture_check_streams(ctx: *?*Context, fh: *Fh, directory: c_int) c_int;
pub extern "c" fn smbwebclient_capture_delete(ctx: *?*Context, fh: *Fh, rejected: *c_int) c_int;

pub const SMB2_SHARE_INFO_1: c_int = 1;
pub const SMB2_TYPE_DIRECTORY: u32 = 0x00000001;
pub const SMB2_SHARE_TYPE_HIDDEN: u32 = 0x80000000;
const SMB_TIMEOUT_SECONDS: c_int = 30;
const MAX_EAGAIN_RETRIES: u8 = 8;
pub const MAX_WRITE_CHUNK: usize = 1024 * 1024;

// O_* values of the C runtime libsmb2 is compiled against (not POSIX-wide).
pub const O_RDONLY: c_int = 0;
const O_WRONLY: c_int = 1;
const O_CREAT: c_int = switch (builtin.target.os.tag) {
    .macos => 0x200,
    .windows => 0x100,
    else => 0x40,
};
const O_EXCL: c_int = switch (builtin.target.os.tag) {
    .macos => 0x800,
    .windows => 0x400,
    else => 0x80,
};
pub const O_WRITE_CREATE_EXCL: c_int = O_WRONLY | O_CREAT | O_EXCL;

pub const Error = error{
    InvalidPath,
    LogonFailed,
    SigningRequired,
    AccessDenied,
    NotFound,
    Conflict,
    Unavailable,
    OutOfMemory,
    UnsupportedStreams,
    StreamCheckFailed,
};

pub const Creds = struct {
    server: []const u8,
    domain: []const u8,
    user: []const u8,
    password: []const u8,
};

fn zeroize(s: []u8) void {
    for (s) |*b| {
        const vp: *volatile u8 = @volatileCast(b);
        vp.* = 0;
    }
}

pub fn dupZ(allocator: std.mem.Allocator, s: []const u8) Error![:0]u8 {
    const buf = try allocator.allocSentinel(u8, s.len, 0);
    @memcpy(buf, s);
    return buf;
}

pub fn hasControl(s: []const u8) bool {
    for (s) |c| if (c < 0x20 or c == 0x7f) return true;
    return false;
}

pub fn validShareName(share: []const u8) bool {
    if (share.len == 0 or share.len > 255 or hasControl(share) or !std.unicode.utf8ValidateSlice(share)) return false;
    return std.mem.indexOfAny(u8, share, "/\\") == null;
}

pub fn mapStatus(status: c_int, ctx: *Context) Error {
    const err_text = std.mem.span(smb2_get_error(ctx));
    std.debug.print("smb: {s} (status {d})\n", .{ err_text, status });

    if (std.mem.indexOf(u8, err_text, "Signing requested but server") != null or
        std.mem.indexOf(u8, err_text, "Signing required by server") != null or
        std.mem.indexOf(u8, err_text, "signing is required") != null or
        std.mem.indexOf(u8, err_text, "Wrong signature") != null)
        return error.SigningRequired;
    if (std.mem.indexOf(u8, err_text, "STATUS_LOGON_FAILURE") != null or
        std.mem.indexOf(u8, err_text, "STATUS_ACCOUNT_") != null or
        std.mem.indexOf(u8, err_text, "STATUS_PASSWORD_EXPIRED") != null or
        std.mem.indexOf(u8, err_text, "STATUS_INVALID_LOGON_HOURS") != null)
        return error.LogonFailed;
    if (std.mem.indexOf(u8, err_text, "STATUS_ACCESS_DENIED") != null or
        std.mem.indexOf(u8, err_text, "STATUS_NETWORK_ACCESS_DENIED") != null)
        return error.AccessDenied;
    if (std.mem.indexOf(u8, err_text, "STATUS_OBJECT_NAME_COLLISION") != null or
        std.mem.indexOf(u8, err_text, "STATUS_FILE_EXISTS") != null)
        return error.Conflict;
    if (std.mem.indexOf(u8, err_text, "STATUS_NOT_A_DIRECTORY") != null or
        std.mem.indexOf(u8, err_text, "STATUS_PATH_NOT_COVERED") != null)
        return error.InvalidPath;
    if (std.mem.indexOf(u8, err_text, "STATUS_OBJECT_NAME_NOT_FOUND") != null or
        std.mem.indexOf(u8, err_text, "STATUS_OBJECT_PATH_NOT_FOUND") != null or
        std.mem.indexOf(u8, err_text, "STATUS_OBJECT_PATH_INVALID") != null or
        std.mem.indexOf(u8, err_text, "STATUS_NO_SUCH_FILE") != null or
        std.mem.indexOf(u8, err_text, "STATUS_BAD_NETWORK_NAME") != null)
        return error.NotFound;
    if (std.mem.indexOf(u8, err_text, "STATUS_DISK_FULL") != null)
        return error.Unavailable;

    // errno values shared by POSIX and the Windows CRT (EACCES/ENOENT/...).
    return switch (-status) {
        13 => error.AccessDenied,
        2 => error.NotFound,
        17 => error.Conflict,
        20 => error.InvalidPath,
        22 => error.InvalidPath,
        28 => error.Unavailable,
        else => error.Unavailable,
    };
}

pub fn newContext(allocator: std.mem.Allocator, creds: Creds) Error!*Context {
    if (creds.server.len == 0 or creds.server.len > 1024 or hasControl(creds.server)) return error.InvalidPath;
    if (std.mem.indexOfScalar(u8, creds.user, 0) != null or std.mem.indexOfScalar(u8, creds.domain, 0) != null) return error.InvalidPath;
    if (creds.user.len == 0 or creds.password.len == 0) return error.LogonFailed;
    const user = try dupZ(allocator, creds.user);
    const domain = try dupZ(allocator, creds.domain);
    const password = try dupZ(allocator, creds.password);
    defer zeroize(password);
    const ctx = smb2_init_context() orelse return error.OutOfMemory;
    errdefer smb2_destroy_context(ctx);
    smb2_set_timeout(ctx, SMB_TIMEOUT_SECONDS);
    smb2_set_sign(ctx, 1);
    smb2_set_user(ctx, user.ptr);
    smb2_set_domain(ctx, domain.ptr);
    smb2_set_password(ctx, password.ptr);
    return ctx;
}

pub fn connectShare(ctx: *Context, allocator: std.mem.Allocator, creds: Creds, share: []const u8) Error!void {
    const server = try dupZ(allocator, creds.server);
    const share_z = try dupZ(allocator, share);
    const rc = smb2_connect_share(ctx, server.ptr, share_z.ptr, null);
    if (rc < 0) return mapStatus(rc, ctx);
}

pub const Conn = struct {
    ctx: *Context,
    connected: bool = false,

    pub fn deinit(self: *Conn) void {
        if (self.connected) _ = smb2_disconnect_share(self.ctx);
        smb2_destroy_context(self.ctx);
    }
};

pub fn openShare(allocator: std.mem.Allocator, creds: Creds, share: []const u8) Error!Conn {
    if (!validShareName(share)) return error.InvalidPath;
    const ctx = try newContext(allocator, creds);
    errdefer smb2_destroy_context(ctx);
    try connectShare(ctx, allocator, creds, share);
    return .{ .ctx = ctx, .connected = true };
}

fn isEagain(rc: c_int) bool {
    // libsmb2's errno: Linux EAGAIN=11, macOS/BSD EAGAIN=35.
    return rc == -11 or rc == -35;
}

pub fn preadBounded(ctx: *Context, fh: *Fh, buf: []u8, offset: u64) Error!usize {
    var tries: u8 = 0;
    while (true) {
        const n = smb2_pread(ctx, fh, buf.ptr, @intCast(@min(buf.len, std.math.maxInt(u32))), offset);
        if (n >= 0) return @intCast(n);
        if (isEagain(n)) {
            tries += 1;
            if (tries > MAX_EAGAIN_RETRIES) {
                std.debug.print("smb: pread EAGAIN retries exhausted\n", .{});
                return error.Unavailable;
            }
            continue;
        }
        return mapStatus(n, ctx);
    }
}

pub fn writeChunkSize(ctx: *Context) u32 {
    const maxw = smb2_get_max_write_size(ctx);
    var chunk: u32 = @min(maxw, MAX_WRITE_CHUNK);
    if (chunk == 0) chunk = 64 * 1024;
    return chunk;
}

pub fn pwriteAll(ctx: *Context, fh: *Fh, data: []const u8, start_offset: u64, chunk: u32) Error!u64 {
    var off: usize = 0;
    var offset = start_offset;
    var tries: u8 = 0;
    while (off < data.len) {
        const want: usize = @min(data.len - off, @as(usize, chunk));
        const n = smb2_pwrite(ctx, fh, data.ptr + off, @intCast(want), offset);
        if (n < 0) {
            if (isEagain(n)) {
                tries += 1;
                if (tries > MAX_EAGAIN_RETRIES) {
                    std.debug.print("smb: pwrite EAGAIN retries exhausted\n", .{});
                    return error.Unavailable;
                }
                continue;
            }
            return mapStatus(n, ctx);
        }
        if (n == 0) return error.Unavailable;
        const written: usize = @intCast(n);
        if (written > want) return error.Unavailable;
        off += written;
        offset += @intCast(written);
        tries = 0;
    }
    return offset;
}
