//! Local trash storage primitives. Callers must supply a verified private
//! directory and authenticated identity; this module does not authorize SMB
//! users or remove remote data.
const std = @import("std");
const builtin = @import("builtin");
const Io = std.Io;
const Sha256 = std.crypto.hash.sha2.Sha256;

fn scopeKey(part: []const u8) [64]u8 {
    var digest: [32]u8 = undefined;
    Sha256.hash(part, &digest, .{});
    return std.fmt.bytesToHex(digest, .lower);
}

fn dirPermissions() Io.Dir.Permissions {
    return if (builtin.os.tag == .windows) .default_dir else .fromMode(0o700);
}

fn filePermissions() Io.File.Permissions {
    return if (builtin.os.tag == .windows) .default_file else .fromMode(0o600);
}

extern "c" fn smbwebclient_private_dir(dir: Io.Dir.Handle, created: c_int) c_int;
extern "c" fn smbwebclient_sync_dir(dir: Io.Dir.Handle) c_int;

pub fn openPrivateRoot(io: Io, path: []const u8, create: bool) !Io.Dir {
    if (!Io.Dir.path.isAbsolute(path)) return error.InvalidPath;
    const cwd = Io.Dir.cwd();
    if (!create) return checkedDir(cwd, io, path, false);
    // Only directories newly created by us need their parent namespace synced.
    var existing_parent = Io.Dir.path.dirname(path);
    while (existing_parent) |name| {
        const opened = cwd.openDir(io, name, .{}) catch |err| {
            if (err != error.FileNotFound) return err;
            existing_parent = Io.Dir.path.dirname(name);
            continue;
        };
        opened.close(io);
        break;
    }
    const created = (try cwd.createDirPathStatus(io, path, dirPermissions())) == .created;
    errdefer if (created) {
        cwd.deleteDir(io, path) catch {};
        var parent = Io.Dir.path.dirname(path);
        while (parent) |name| : (parent = Io.Dir.path.dirname(name)) {
            if (existing_parent) |existing| if (std.mem.eql(u8, name, existing)) break;
            cwd.deleteDir(io, name) catch break;
        }
    };
    const dir = try checkedDir(cwd, io, path, created);
    errdefer dir.close(io);
    if (created) {
        var parent = Io.Dir.path.dirname(path);
        while (parent) |name| : (parent = Io.Dir.path.dirname(name)) {
            const opened = try cwd.openDir(io, name, .{ .iterate = true });
            defer opened.close(io);
            try syncDir(opened, io);
            if (existing_parent) |existing| if (std.mem.eql(u8, name, existing)) break;
        }
    }
    return dir;
}

fn privateChild(root: Io.Dir, io: Io, key: []const u8) !Io.Dir {
    const created = blk: {
        root.createDir(io, key, dirPermissions()) catch |err| {
            if (err == error.PathAlreadyExists) break :blk false;
            return err;
        };
        break :blk true;
    };
    const dir = checkedDir(root, io, key, created) catch |err| blk: {
        if (builtin.os.tag != .windows or created or err != error.UnsafePermissions) return err;
        const empty = try root.openDir(io, key, .{ .iterate = true, .follow_symlinks = false });
        defer empty.close(io);
        var it = empty.iterate();
        if (try it.next(io) != null) return err;
        // A crash between creating an empty child and protecting its ACL is recoverable.
        break :blk try checkedDir(root, io, key, true);
    };
    errdefer dir.close(io);
    try syncDir(root, io);
    return dir;
}

// ASCII labels keep the host filesystem independent of SMB name rules.
fn label(allocator: std.mem.Allocator, name: []const u8, suffix: []const u8) ![]u8 {
    var slug: [32]u8 = undefined;
    const n = @min(name.len, slug.len);
    for (name[0..n], 0..) |ch, i| {
        slug[i] = if (std.ascii.isAlphanumeric(ch) or ch == '-' or ch == '_' or ch == '.') ch else '_';
    }
    if (n > 0 and slug[n - 1] == '.') slug[n - 1] = '_';
    return std.fmt.allocPrint(allocator, "x-{s}-{s}", .{ slug[0..n], suffix });
}

pub fn openScope(root: Io.Dir, io: Io, allocator: std.mem.Allocator, server: []const u8, share: []const u8, domain: []const u8, user: []const u8, create: bool) !Io.Dir {
    var current = root;
    var owned = false;
    defer if (owned) current.close(io);
    const host = try std.ascii.allocLowerString(allocator, server);
    defer allocator.free(host);
    for ([_][]const u8{ host, share, domain, user }) |part| {
        const hash = scopeKey(part);
        const name = try label(allocator, part, hash[0..32]);
        defer allocator.free(name);
        const next = if (create) try privateChild(current, io, name) else try checkedDir(current, io, name, false);
        if (owned) current.close(io);
        current = next;
        owned = true;
    }
    owned = false;
    return current;
}

fn checkedDir(parent: Io.Dir, io: Io, name: []const u8, created: bool) !Io.Dir {
    const dir = try parent.openDir(io, name, .{ .iterate = true, .follow_symlinks = false });
    errdefer dir.close(io);
    if (smbwebclient_private_dir(dir.handle, @intFromBool(created)) == 0) return error.UnsafePermissions;
    return dir;
}

fn syncDir(dir: Io.Dir, io: Io) !void {
    // A file sync by itself does not make its directory entries durable.
    // Any unsupported flush is an error, not permission to delete the source.
    if (builtin.os.tag == .windows) {
        if (smbwebclient_sync_dir(dir.handle) == 0) return error.SyncFailed;
        return;
    }
    const opened = try dir.openDir(io, ".", .{ .iterate = true, .follow_symlinks = false });
    defer opened.close(io);
    const file: Io.File = .{ .handle = opened.handle, .flags = .{ .nonblocking = false } };
    try file.sync(io);
}

pub const Metadata = struct {
    original_path: []const u8,
    deleted_at: []const u8,
    deleted_by: []const u8,
    size: u64 = 0,
    is_dir: bool = false,
    sha256: [64]u8 = @splat(0),
};

pub fn validId(id: []const u8) bool {
    if (id.len < 35 or id.len > 67 or !std.mem.startsWith(u8, id, "x-") or id[id.len - 33] != '-') return false;
    for (id[2 .. id.len - 33]) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_' and ch != '.') return false;
    if (id[id.len - 34] == '.') return false;
    for (id[id.len - 32 ..]) |ch| if (!std.ascii.isDigit(ch) and !(ch >= 'a' and ch <= 'f')) return false;
    return true;
}

fn payloadName(id: []const u8) []const u8 {
    return id[0 .. id.len - 33];
}

pub const Entry = struct {
    dir: Io.Dir,
    payload: Io.File,
    metadata: Metadata,

    pub fn close(self: Entry, io: Io) void {
        self.payload.close(io);
        self.dir.close(io);
    }
};

pub fn openEntry(scope: Io.Dir, io: Io, allocator: std.mem.Allocator, id: []const u8) !Entry {
    if (!validId(id)) return error.InvalidPath;
    const dir = try checkedDir(scope, io, id, false);
    errdefer dir.close(io);
    const ready_file = dir.openFile(io, "ready", .{ .follow_symlinks = false, .allow_directory = false }) catch |err| {
        if (err == error.FileNotFound) return error.EntryNotReady;
        return err;
    };
    ready_file.close(io);
    const meta_file = try dir.openFile(io, "metadata.json", .{ .follow_symlinks = false, .allow_directory = false });
    defer meta_file.close(io);
    const size = (try meta_file.stat(io)).size;
    if (size > 32 * 1024) return error.InvalidMetadata;
    const bytes = try allocator.alloc(u8, @intCast(size));
    defer allocator.free(bytes);
    if (try meta_file.readPositionalAll(io, bytes, 0) != bytes.len) return error.InvalidMetadata;
    const metadata = try std.json.parseFromSliceLeaky(Metadata, allocator, bytes, .{ .allocate = .alloc_always });
    const payload = try dir.openFile(io, payloadName(id), .{ .follow_symlinks = false, .allow_directory = false });
    errdefer payload.close(io);
    const stat = try payload.stat(io);
    if (stat.kind != .file or stat.size != metadata.size) return error.IncompleteCopy;
    return .{ .dir = dir, .payload = payload, .metadata = metadata };
}

pub fn purgeEntry(scope: Io.Dir, io: Io, id: []const u8) !void {
    if (!validId(id)) return error.InvalidPath;
    {
        const dir = try checkedDir(scope, io, id, false);
        defer dir.close(io);
        for ([_][]const u8{ payloadName(id), "metadata.json", "ready" }) |name| {
            dir.deleteFile(io, name) catch |err| if (err != error.FileNotFound) return err;
        }
    }
    try scope.deleteDir(io, id);
    try syncDir(scope, io);
}

/// An entry is recoverable once its ready marker is durable. A later ambiguous
/// remote delete must retain it; callers must not infer deletion from ready.
pub fn verifyPayload(file: Io.File, io: Io, size: u64, digest: [32]u8, cancel: ?*const std.atomic.Value(bool)) !void {
    if ((try file.stat(io)).size != size) return error.IncompleteCopy;
    var hash = Sha256.init(.{});
    var buf: [64 * 1024]u8 = undefined;
    var offset: u64 = 0;
    while (offset < size) {
        if (cancel) |flag| if (flag.load(.acquire)) return error.Cancelled;
        const want: usize = @intCast(@min(size - offset, buf.len));
        const n = try file.readPositionalAll(io, buf[0..want], offset);
        if (n != want) return error.IncompleteCopy;
        hash.update(buf[0..n]);
        offset += n;
    }
    if (!std.mem.eql(u8, &hash.finalResult(), &digest)) return error.IncompleteCopy;
}

pub const Stage = struct {
    parent: Io.Dir,
    dir: Io.Dir,
    name: []u8,
    allocator: std.mem.Allocator,
    payload: Io.File,
    ready: bool = false,

    pub fn begin(parent: Io.Dir, io: Io, allocator: std.mem.Allocator, id: [16]u8, basename: []const u8) !Stage {
        const hex = std.fmt.bytesToHex(id, .lower);
        const name = try label(allocator, basename, &hex);
        errdefer allocator.free(name);
        try parent.createDir(io, name, dirPermissions());
        errdefer parent.deleteDir(io, name) catch {};
        const dir = try checkedDir(parent, io, name, true);
        errdefer dir.close(io);
        const payload = try dir.createFile(io, payloadName(name), .{ .read = true, .exclusive = true, .permissions = filePermissions() });
        return .{ .parent = parent, .dir = dir, .name = name, .allocator = allocator, .payload = payload };
    }

    pub fn deinit(self: *Stage, io: Io) void {
        self.payload.close(io);
        if (!self.ready) {
            self.dir.deleteFile(io, payloadName(self.name)) catch {};
            self.dir.deleteFile(io, "metadata.json") catch {};
            self.dir.deleteFile(io, "ready") catch {};
        }
        self.dir.close(io);
        if (!self.ready) self.parent.deleteDir(io, self.name) catch {};
        self.allocator.free(self.name);
    }

    pub fn commit(self: *Stage, io: Io, allocator: std.mem.Allocator, expected_size: u64, expected_digest: [32]u8, meta: Metadata) !void {
        if (self.ready) return error.AlreadyCommitted;
        try self.payload.sync(io);
        try verifyPayload(self.payload, io, expected_size, expected_digest, null);
        var metadata = meta;
        metadata.size = expected_size;
        metadata.sha256 = std.fmt.bytesToHex(expected_digest, .lower);
        const encoded = try std.json.Stringify.valueAlloc(allocator, metadata, .{});
        defer allocator.free(encoded);
        if (encoded.len > 32 * 1024) return error.InvalidMetadata;
        {
            const file = try self.dir.createFile(io, "metadata.json", .{ .exclusive = true, .permissions = filePermissions() });
            defer file.close(io);
            try file.writeStreamingAll(io, encoded);
            try file.sync(io);
        }
        const marker = try self.dir.createFile(io, "ready", .{ .exclusive = true, .permissions = filePermissions() });
        // Once the marker exists, preserve the entry even if its flush fails.
        self.ready = true;
        defer marker.close(io);
        try marker.sync(io);
        try syncDir(self.dir, io);
        try syncDir(self.parent, io);
        if (builtin.os.tag == .macos and std.c.fcntl(marker.handle, std.c.F.FULLFSYNC) < 0) return error.SyncFailed;
    }
};

test "scope keys preserve case-sensitive account identities" {
    try std.testing.expect(!std.mem.eql(u8, &scopeKey("Alice"), &scopeKey("alice")));
}

test "only a verified local capture can become ready" {
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var hash: [32]u8 = undefined;
    Sha256.hash("hello", &hash, .{});
    {
        var stage = try Stage.begin(tmp.dir, io, std.testing.allocator, @splat(1), "sample");
        defer stage.deinit(io);
        try stage.payload.writeStreamingAll(io, "wrong");
        try std.testing.expectError(error.IncompleteCopy, stage.commit(io, std.testing.allocator, 5, hash, .{ .original_path = "sample", .deleted_at = "now", .deleted_by = "alice" }));
        try std.testing.expect(!stage.ready);
    }
    const rejected = try label(std.testing.allocator, "sample", &std.fmt.bytesToHex(@as([16]u8, @splat(1)), .lower));
    defer std.testing.allocator.free(rejected);
    try std.testing.expectError(error.FileNotFound, tmp.dir.openDir(io, rejected, .{}));
    const accepted = try label(std.testing.allocator, "sample", &std.fmt.bytesToHex(@as([16]u8, @splat(2)), .lower));
    defer std.testing.allocator.free(accepted);
    {
        var stage = try Stage.begin(tmp.dir, io, std.testing.allocator, @splat(2), "sample");
        defer stage.deinit(io);
        try stage.payload.writeStreamingAll(io, "hello");
        try stage.commit(io, std.testing.allocator, 5, hash, .{ .original_path = "sample", .deleted_at = "now", .deleted_by = "alice" });
        try std.testing.expect(stage.ready);
    }
    const entry = try tmp.dir.openDir(io, accepted, .{ .follow_symlinks = false });
    defer entry.close(io);
    try std.testing.expectEqual(@as(u64, 5), (try entry.statFile(io, payloadName(accepted), .{})).size);
    _ = try entry.statFile(io, "ready", .{});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const recovered = try openEntry(tmp.dir, io, arena.allocator(), accepted);
    defer recovered.close(io);
    try std.testing.expectEqualStrings("sample", recovered.metadata.original_path);
    try std.testing.expectEqual(@as(u64, 5), recovered.metadata.size);
}

test "private directory rejects broad Unix permissions and isolates namespaces" {
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    if (builtin.os.tag != .windows) {
        try tmp.dir.createDir(io, "shared", .fromMode(0o700));
        const shared = try tmp.dir.openDir(io, "shared", .{ .iterate = true });
        defer shared.close(io);
        try shared.setPermissions(io, .fromMode(0o755));
        try std.testing.expectError(error.UnsafePermissions, checkedDir(tmp.dir, io, "shared", false));
    }
    const a = try openScope(tmp.dir, io, std.testing.allocator, "server", "share", "domain", "alice", true);
    defer a.close(io);
    const b = try openScope(tmp.dir, io, std.testing.allocator, "server", "share", "domain", "bob", true);
    defer b.close(io);
    const file = try a.createFile(io, "sentinel", .{ .exclusive = true, .permissions = filePermissions() });
    file.close(io);
    try std.testing.expectError(error.FileNotFound, b.statFile(io, "sentinel", .{}));
    const same_host = try openScope(tmp.dir, io, std.testing.allocator, "SERVER", "share", "domain", "alice", true);
    defer same_host.close(io);
    _ = try same_host.statFile(io, "sentinel", .{});
    const distinct_case = try openScope(tmp.dir, io, std.testing.allocator, "server", "share", "domain", "Alice", true);
    defer distinct_case.close(io);
    try std.testing.expectError(error.FileNotFound, distinct_case.statFile(io, "sentinel", .{}));
}

test "portable entry names preserve recognizable labels without traversal" {
    const allocator = std.testing.allocator;
    const hex = std.fmt.bytesToHex(@as([16]u8, @splat(1)), .lower);
    const name = try label(allocator, "CON.txt", &hex);
    defer allocator.free(name);
    try std.testing.expect(validId(name));
    try std.testing.expectEqualStrings("x-CON.txt", payloadName(name));
    const unsafe = try label(allocator, "../a:b?c.", &hex);
    defer allocator.free(unsafe);
    try std.testing.expect(validId(unsafe));
    try std.testing.expectEqualStrings("x-.._a_b_c_", payloadName(unsafe));
    try std.testing.expect(!validId("x-a/../test-0123456789abcdef0123456789abcdef"));
}
