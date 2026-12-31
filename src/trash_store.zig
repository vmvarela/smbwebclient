//! Local trash storage primitives. Callers must supply a verified private
//! directory and authenticated identity; this module does not authorize SMB
//! users or remove remote data.
const std = @import("std");
const builtin = @import("builtin");
const Io = std.Io;
const Sha256 = std.crypto.hash.sha2.Sha256;

// Length framing prevents collisions between different server/principal/share
// tuples. Use an authenticated principal identifier, never a display name.
pub fn scopeKey(server: []const u8, principal: []const u8, share: []const u8) [64]u8 {
    var hash = Sha256.init(.{});
    for ([_][]const u8{ server, principal, share }) |part| {
        var length: [8]u8 = undefined;
        std.mem.writeInt(u64, &length, part.len, .little);
        hash.update(&length);
        hash.update(part);
    }
    return std.fmt.bytesToHex(hash.finalResult(), .lower);
}

fn dirPermissions() Io.Dir.Permissions {
    return if (builtin.os.tag == .windows) .default_dir else .fromMode(0o700);
}

fn filePermissions() Io.File.Permissions {
    return if (builtin.os.tag == .windows) .default_file else .fromMode(0o600);
}

fn syncDir(dir: Io.Dir, io: Io) !void {
    // A file sync by itself does not make its directory entries durable.
    // Any unsupported flush is an error, not permission to delete the source.
    const opened = try dir.openDir(io, ".", .{ .iterate = true, .follow_symlinks = false });
    defer opened.close(io);
    const file: Io.File = .{ .handle = opened.handle, .flags = .{ .nonblocking = false } };
    try file.sync(io);
}

/// An entry is recoverable once its ready marker is durable. A later ambiguous
/// remote delete must retain it; callers must not infer deletion from ready.
pub const Stage = struct {
    parent: Io.Dir,
    dir: Io.Dir,
    name: [32]u8,
    payload: Io.File,
    ready: bool = false,

    pub fn begin(parent: Io.Dir, io: Io, id: [16]u8) !Stage {
        const name = std.fmt.bytesToHex(id, .lower);
        try parent.createDir(io, &name, dirPermissions());
        errdefer parent.deleteDir(io, &name) catch {};
        const dir = try parent.openDir(io, &name, .{ .follow_symlinks = false });
        errdefer dir.close(io);
        const payload = try dir.createFile(io, "payload", .{ .read = true, .exclusive = true, .permissions = filePermissions() });
        return .{ .parent = parent, .dir = dir, .name = name, .payload = payload };
    }

    pub fn deinit(self: *Stage, io: Io) void {
        self.payload.close(io);
        if (!self.ready) {
            self.dir.deleteFile(io, "payload") catch {};
            self.dir.deleteFile(io, "metadata") catch {};
        }
        self.dir.close(io);
        if (!self.ready) self.parent.deleteDir(io, &self.name) catch {};
    }

    pub fn commit(self: *Stage, io: Io, expected_size: u64, expected_digest: [32]u8, metadata: []const u8) !void {
        if (self.ready) return error.AlreadyCommitted;
        try self.payload.sync(io);
        if ((try self.payload.stat(io)).size != expected_size) return error.IncompleteCopy;
        var hash = Sha256.init(.{});
        var buf: [64 * 1024]u8 = undefined;
        var offset: u64 = 0;
        while (offset < expected_size) {
            const want: usize = @intCast(@min(expected_size - offset, buf.len));
            const n = try self.payload.readPositionalAll(io, buf[0..want], offset);
            if (n != want) return error.IncompleteCopy;
            hash.update(buf[0..n]);
            offset += n;
        }
        if (!std.mem.eql(u8, &hash.finalResult(), &expected_digest)) return error.IncompleteCopy;
        {
            const file = try self.dir.createFile(io, "metadata", .{ .exclusive = true, .permissions = filePermissions() });
            defer file.close(io);
            try file.writeStreamingAll(io, metadata);
            try file.sync(io);
        }
        const marker = try self.dir.createFile(io, "ready", .{ .exclusive = true, .permissions = filePermissions() });
        // Once the marker exists, preserve the entry even if its flush fails.
        self.ready = true;
        defer marker.close(io);
        try marker.sync(io);
        try syncDir(self.dir, io);
        try syncDir(self.parent, io);
    }
};

test "scope keys distinguish principal, server and share without ambiguous framing" {
    const a = scopeKey("ab", "c", "d");
    try std.testing.expect(!std.mem.eql(u8, &a, &scopeKey("a", "bc", "d")));
    try std.testing.expect(!std.mem.eql(u8, &a, &scopeKey("ab", "other", "d")));
    try std.testing.expect(!std.mem.eql(u8, &a, &scopeKey("ab", "c", "other")));
}

test "only a verified local capture can become ready" {
    if (builtin.os.tag == .windows) return error.SkipZigTest; // Requires native directory flush validation.
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var hash: [32]u8 = undefined;
    Sha256.hash("hello", &hash, .{});
    {
        var stage = try Stage.begin(tmp.dir, io, @splat(1));
        defer stage.deinit(io);
        try stage.payload.writeStreamingAll(io, "wrong");
        try std.testing.expectError(error.IncompleteCopy, stage.commit(io, 5, hash, "{}"));
        try std.testing.expect(!stage.ready);
    }
    const rejected = std.fmt.bytesToHex(@as([16]u8, @splat(1)), .lower);
    try std.testing.expectError(error.FileNotFound, tmp.dir.openDir(io, &rejected, .{}));
    const accepted = std.fmt.bytesToHex(@as([16]u8, @splat(2)), .lower);
    {
        var stage = try Stage.begin(tmp.dir, io, @splat(2));
        defer stage.deinit(io);
        try stage.payload.writeStreamingAll(io, "hello");
        try stage.commit(io, 5, hash, "{}");
        try std.testing.expect(stage.ready);
    }
    const entry = try tmp.dir.openDir(io, &accepted, .{ .follow_symlinks = false });
    defer entry.close(io);
    try std.testing.expectEqual(@as(u64, 5), (try entry.statFile(io, "payload", .{})).size);
    _ = try entry.statFile(io, "ready", .{});
}
