const std = @import("std");

// Minimal manual bindings for the libsmb2 7.0.0 sync API used by the spike.
// Zig 0.17 removed @cImport; layouts mirror include/smb2/libsmb2.h and
// include/smb2/libsmb2-share-enum.h of the pinned dependency.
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
extern "c" fn smb2_pread(ctx: *Context, fh: *Fh, buf: [*]u8, count: u32, offset: u64) c_int;
extern "c" fn getenv(name: [*:0]const u8) ?[*:0]u8;
extern "c" fn fopen(path: [*:0]const u8, mode: [*:0]const u8) ?*anyopaque;
extern "c" fn fwrite(ptr: *const anyopaque, size: usize, nmemb: usize, stream: *anyopaque) usize;
extern "c" fn fclose(stream: *anyopaque) c_int;

fn envZ(key: [*:0]const u8) ?[*:0]const u8 {
    const v = getenv(key) orelse return null;
    return @ptrCast(v);
}

const SMB2_NEGOTIATE_SIGNING_ENABLED: u16 = 0x0001;
const SMB2_SHARE_INFO_1: c_int = 1;
const O_RDONLY: c_int = 0; // identical on POSIX and Windows (_O_RDONLY)

fn die(ctx: *Context, msg: []const u8) noreturn {
    std.debug.print("error: {s}: {s}\n", .{ msg, smb2_get_error(ctx) });
    std.process.exit(1);
}

fn connectShare(ctx: *Context, server: [*:0]const u8, share: [*:0]const u8) void {
    if (smb2_connect_share(ctx, server, share, null) < 0) die(ctx, "smb2_connect_share");
}

fn newContext() *Context {
    const ctx = smb2_init_context() orelse std.process.exit(1);
    if (envZ("SMB_DOMAIN")) |d| smb2_set_domain(ctx, d);
    if (envZ("SMB_USER")) |u| smb2_set_user(ctx, u);
    if (envZ("SMB_PASSWORD")) |p| smb2_set_password(ctx, p);
    smb2_set_security_mode(ctx, SMB2_NEGOTIATE_SIGNING_ENABLED);
    return ctx;
}

pub fn main(init: std.process.Init.Minimal) !void {
    var arena_it = try std.process.Args.Iterator.initAllocator(init.args, std.heap.page_allocator);
    defer arena_it.deinit();
    _ = arena_it.next(); // program name
    const cmd = arena_it.next() orelse {
        std.debug.print("usage: smb-spike <shares <server>|ls <server> <share> [path]|get <server> <share> <path> <out>>\n", .{});
        std.process.exit(2);
    };

    const ctx = newContext();
    defer smb2_destroy_context(ctx);

    if (std.mem.eql(u8, cmd, "shares")) {
        const server = arena_it.next() orelse std.process.exit(2);
        connectShare(ctx, server, "IPC$");
        defer _ = smb2_disconnect_share(ctx);
        const rep = smb2_share_enum_sync(ctx, SMB2_SHARE_INFO_1) orelse die(ctx, "smb2_share_enum_sync");
        defer smb2_free_data(ctx, rep);
        std.debug.print("shares: {d} (total {d})\n", .{ rep.entries_read, rep.total_entries });
        for (0..rep.entries_read) |i| {
            const s = rep.share_info.info_1[i];
            std.debug.print("{s}\t{d}\t{s}\n", .{ s.netname, s.type, s.remark });
        }
    } else if (std.mem.eql(u8, cmd, "ls")) {
        const server = arena_it.next() orelse std.process.exit(2);
        const share = arena_it.next() orelse std.process.exit(2);
        const path = arena_it.next() orelse ""; // SMB share root is ""
        connectShare(ctx, server, share);
        defer _ = smb2_disconnect_share(ctx);
        const dir = smb2_opendir(ctx, path) orelse die(ctx, "smb2_opendir");
        defer smb2_closedir(ctx, dir);
        while (smb2_readdir(ctx, dir)) |ent| {
            std.debug.print("{s}\t{d}\t{d}\n", .{ ent.name, ent.st.smb2_type, ent.st.smb2_size });
        }
    } else if (std.mem.eql(u8, cmd, "get")) {
        const server = arena_it.next() orelse std.process.exit(2);
        const share = arena_it.next() orelse std.process.exit(2);
        const path = arena_it.next() orelse std.process.exit(2);
        const local = arena_it.next() orelse std.process.exit(2);
        connectShare(ctx, server, share);
        defer _ = smb2_disconnect_share(ctx);
        const fh = smb2_open(ctx, path, O_RDONLY) orelse die(ctx, "smb2_open");
        defer _ = smb2_close(ctx, fh);

        const stream = fopen(local, "wb") orelse {
            std.debug.print("error: cannot create local file {s}\n", .{local});
            std.process.exit(1);
        };
        defer _ = fclose(stream);
        var hasher = std.crypto.hash.sha2.Sha256.init(.{});
        var pos: u64 = 0;
        var buf = try std.heap.page_allocator.alloc(u8, 1 << 20);
        defer std.heap.page_allocator.free(buf);
        while (true) {
            const n = smb2_pread(ctx, fh, buf.ptr, @intCast(buf.len), pos);
            if (n == -11 or n == -35) continue; // EAGAIN: Linux=11, macOS/BSD=35
            if (n < 0) die(ctx, "smb2_pread");
            if (n == 0) break;
            const data = buf[0..@intCast(n)];
            if (fwrite(data.ptr, 1, data.len, stream) != data.len) die(ctx, "fwrite local");
            hasher.update(data);
            pos += @intCast(n);
        }
        var digest: [32]u8 = undefined;
        hasher.final(&digest);
        std.debug.print("downloaded {d} bytes sha256={x}\n", .{ pos, digest });
    } else {
        std.debug.print("unknown command: {s}\n", .{cmd});
        std.process.exit(2);
    }
}
