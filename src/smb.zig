//! SMB Web Client share operations. One context per operation (never shared
//! across threads); credentials are passed per call; every context is
//! disconnected and destroyed. No process exit for worker errors.

const std = @import("std");
const builtin = @import("builtin");
const trash_store = @import("trash_store.zig");
const lib = @import("libsmb2/client.zig");

pub const Error = lib.Error || error{ Cancelled, UnsafeDirectoryServer, DirectoryDeleteIncomplete, DirectoryRestoreIncomplete, CopyPublicationIncomplete, CopyIdentityUnavailable, DirectoryStagingPresent, DirectoryTooLarge, DirectoryListingTooLarge, InvalidRemoteName, TrashFileTooLarge };
pub const Creds = lib.Creds;
pub const validShareName = lib.validShareName;

const MAX_PATH_LEN: usize = 4096;
const PURGE_MAX_DEPTH: u32 = 64;

const trash_dir = ".smbwebclient-trash";
const temp_prefix = ".smbwebclient-tmp-";
const copy_temp_prefix = ".smbwebclient-copy-";
const rename_collision = -17; // libsmb2 EEXIST; ambiguous exchanges return EIO.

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
    /// Last-write time as unix seconds (libsmb2 smb2_mtime is tv_sec);
    /// 0 when the server reports no usable timestamp.
    mtime: i64,
};

pub const TrashEntry = struct {
    id: []const u8,
    original_path: []const u8,
    is_dir: bool,
    size: ?u64,
    deleted_at: []const u8,
    deleted_by: []const u8,
    incomplete: bool,
};

/// Canonicalize a share-relative path: reject NUL/control, >4096 bytes, and
/// "."/".." segments. Root is "". Segments are joined with a backslash.
pub fn canonicalizePath(allocator: std.mem.Allocator, raw: []const u8) Error![]u8 {
    if (raw.len > MAX_PATH_LEN or !std.unicode.utf8ValidateSlice(raw) or lib.hasControl(raw)) return error.InvalidPath;
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    var it = std.mem.tokenizeAny(u8, raw, "/\\");
    while (it.next()) |seg| {
        if (std.mem.eql(u8, seg, ".") or std.mem.eql(u8, seg, "..")) return error.InvalidPath;
        if (out.items.len > 0) try out.append(allocator, '\\');
        try out.appendSlice(allocator, seg);
    }
    return out.toOwnedSlice(allocator);
}

fn firstSegment(cp: []const u8) []const u8 {
    const idx = std.mem.indexOfScalar(u8, cp, '\\') orelse cp.len;
    return cp[0..idx];
}

pub fn lastSegment(cp: []const u8) []const u8 {
    if (std.mem.lastIndexOfScalar(u8, cp, '\\')) |idx| return cp[idx + 1 ..];
    return cp;
}

fn isTrashRoot(cp: []const u8) bool {
    if (cp.len == 0) return false;
    return std.ascii.eqlIgnoreCase(firstSegment(cp), trash_dir);
}

/// Public path canonicalization: same as canonicalizePath plus the reserved
/// root segment (.smbwebclient-trash, ASCII case-insensitive) is rejected.
pub fn validatePublicPath(allocator: std.mem.Allocator, raw: []const u8) Error![]u8 {
    const cp = try canonicalizePath(allocator, raw);
    if (isTrashRoot(cp)) {
        allocator.free(cp);
        return error.InvalidPath;
    }
    return cp;
}

pub fn toSlashPath(allocator: std.mem.Allocator, cp: []const u8) Error![]u8 {
    const out = try allocator.dupe(u8, cp);
    for (out) |*c| {
        if (c.* == '\\') c.* = '/';
    }
    return out;
}

fn joinRel(allocator: std.mem.Allocator, dir_cp: []const u8, name: []const u8) Error![]u8 {
    if (dir_cp.len == 0) return allocator.dupe(u8, name);
    return std.fmt.allocPrint(allocator, "{s}\\{s}", .{ dir_cp, name });
}

fn isHexLower(c: u8) bool {
    return (c >= '0' and c <= '9') or (c >= 'a' and c <= 'f');
}

fn isTempName(name: []const u8) bool {
    if (name.len != temp_prefix.len + 16) return false;
    if (!std.ascii.eqlIgnoreCase(name[0..temp_prefix.len], temp_prefix)) return false;
    for (name[temp_prefix.len..]) |c| {
        const ok = (c >= '0' and c <= '9') or (c >= 'a' and c <= 'f') or (c >= 'A' and c <= 'F');
        if (!ok) return false;
    }
    return true;
}

fn isCopyTempName(name: []const u8) bool {
    if (name.len != copy_temp_prefix.len + 32) return false;
    if (!std.ascii.eqlIgnoreCase(name[0..copy_temp_prefix.len], copy_temp_prefix)) return false;
    for (name[copy_temp_prefix.len..]) |c| if (!isHexLower(c)) return false;
    return true;
}

pub const validTrashId = trash_store.validId;

/// Validation for NEW names only (upload name, last segment of mkdir/rename
/// to). Never applied to read paths.
pub fn validNewName(name: []const u8) bool {
    if (name.len == 0 or name.len > 255) return false;
    if (!std.unicode.utf8ValidateSlice(name)) return false;
    if (lib.hasControl(name)) return false;
    if (std.mem.indexOfAny(u8, name, "/\\") != null) return false;
    if (std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) return false;
    if (name[name.len - 1] == '.' or name[name.len - 1] == ' ') return false;
    for (name) |c| {
        if (std.mem.indexOfScalar(u8, "<>:\"|?*", c) != null) return false;
    }
    if (std.ascii.eqlIgnoreCase(name, trash_dir)) return false;
    if (name.len >= temp_prefix.len and std.ascii.eqlIgnoreCase(name[0..temp_prefix.len], temp_prefix))
        return false;
    if (name.len >= copy_temp_prefix.len and std.ascii.eqlIgnoreCase(name[0..copy_temp_prefix.len], copy_temp_prefix))
        return false;
    return true;
}

pub const PathInfo = struct {
    is_dir: bool,
    size: u64,
    reparse: bool,
    inode: u64,
    birth: [2]u64,
};

fn infoFromStat(st: lib.Stat64) PathInfo {
    return .{
        .is_dir = st.smb2_type == lib.SMB2_TYPE_DIRECTORY,
        .size = st.smb2_size,
        .reparse = st.smb2_reparse_tag != 0,
        .inode = st.smb2_ino,
        .birth = .{ st.smb2_btime, st.smb2_btime_nsec },
    };
}

fn statOnCtx(ctx: *lib.Context, allocator: std.mem.Allocator, cp: []const u8) Error!PathInfo {
    const z = try lib.dupZ(allocator, cp);
    var st: lib.Stat64 = undefined;
    const rc = lib.smb2_stat(ctx, z.ptr, &st);
    if (rc < 0) return lib.mapStatus(rc, ctx);
    return infoFromStat(st);
}

/// Stat snapshot used by copy prechecks (own context, one operation).
pub fn statPath(allocator: std.mem.Allocator, creds: Creds, share: []const u8, path_raw: []const u8) Error!PathInfo {
    if (!validShareName(share)) return error.InvalidPath;
    const cp = try validatePublicPath(allocator, path_raw);
    var conn = try lib.openShare(allocator, creds, share);
    defer conn.deinit();
    return statOnCtx(conn.ctx, allocator, cp);
}

fn localTrashScope(io: std.Io, allocator: std.mem.Allocator, root_path: []const u8, creds: Creds, share: []const u8, create: bool) Error!std.Io.Dir {
    const root = trash_store.openPrivateRoot(io, root_path, create) catch |err| return if (err == error.FileNotFound) error.NotFound else error.Unavailable;
    defer root.close(io);
    return trash_store.openScope(root, io, allocator, creds.server, share, creds.domain, creds.user, create) catch |err| return if (err == error.FileNotFound) error.NotFound else error.Unavailable;
}

pub fn enumShares(allocator: std.mem.Allocator, creds: Creds) Error![]Share {
    const ctx = try lib.newContext(allocator, creds);
    defer lib.smb2_destroy_context(ctx);
    try lib.connectShare(ctx, allocator, creds, "IPC$");
    defer _ = lib.smb2_disconnect_share(ctx);

    const rep = lib.smb2_share_enum_sync(ctx, lib.SMB2_SHARE_INFO_1) orelse return lib.mapStatus(0, ctx);
    defer lib.smb2_free_data(ctx, rep);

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
        const name = std.mem.span(info.netname);
        if (!validShareName(name) or std.mem.indexOf(u8, name, "\u{FFFD}") != null) return error.InvalidRemoteName;
        try shares.append(allocator, .{
            .name = try allocator.dupe(u8, name),
            .type = stype,
            .hidden = (raw_type & lib.SMB2_SHARE_TYPE_HIDDEN) != 0,
        });
    }
    return shares.toOwnedSlice(allocator);
}

const MAX_LIST_ENTRIES = 20000;
const DirectoryBudget = struct {
    entries: usize,
    names: usize = 4 * 1024 * 1024,
};
const DirectoryReader = struct {
    allocator: std.mem.Allocator,
    budget: *DirectoryBudget,
    entries: std.ArrayList(Entry) = .empty,
    progress: ?*Progress = null,
    root: bool = false,
    err: ?Error = null,
    dot: bool = false,
    dotdot: bool = false,

    fn visit(opaque_data: *anyopaque, name: [*:0]const u8, size: u64, mtime: u64, attributes: u32, tag: u32) callconv(.c) c_int {
        const self: *DirectoryReader = @ptrCast(@alignCast(opaque_data));
        self.append(std.mem.span(name), size, mtime, attributes, tag) catch |err| {
            self.err = err;
            return 1;
        };
        return 0;
    }

    fn append(self: *DirectoryReader, name: []const u8, size: u64, mtime: u64, attributes: u32, tag: u32) Error!void {
        if (std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) {
            const seen = if (name.len == 1) &self.dot else &self.dotdot;
            if (seen.*) return error.Unavailable;
            seen.* = true;
            return;
        }
        if (name.len == 0 or name.len > MAX_PATH_LEN or !std.unicode.utf8ValidateSlice(name) or lib.hasControl(name) or std.mem.indexOfAny(u8, name, "/\\") != null) return error.InvalidRemoteName;
        if (self.budget.entries == 0 or name.len > self.budget.names) return error.DirectoryListingTooLarge;
        self.budget.entries -= 1;
        self.budget.names -= name.len;
        const reparse = (attributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0;
        if (self.root and std.ascii.eqlIgnoreCase(name, trash_dir)) return;
        if (isTempName(name) or isCopyTempName(name) or (self.progress != null and reparse)) {
            if (self.progress) |p| _ = p.files_skipped.fetchAdd(1, .monotonic);
            return;
        }
        const directory = (attributes & FILE_ATTRIBUTE_DIRECTORY) != 0 and !(reparse and (tag == 0 or (tag & 0x20000000) != 0));
        try self.entries.append(self.allocator, .{ .name = try self.allocator.dupe(u8, name), .is_dir = directory, .size = size, .mtime = saturateMtime(mtime) });
    }
};

fn readDirectory(ctx: *?*lib.Context, allocator: std.mem.Allocator, path: []const u8, budget: *DirectoryBudget, cancel: ?*const std.atomic.Value(bool), progress: ?*Progress) Error![]Entry {
    const z = try lib.dupZ(allocator, path);
    var fh: ?*lib.Fh = null;
    const opened = lib.smbwebclient_list_open(ctx, z.ptr, &fh);
    if (opened < 0 or fh == null) return if (ctx.*) |c| lib.mapStatus(opened, c) else error.Unavailable;
    defer if (ctx.*) |c| {
        _ = lib.smb2_close(c, fh.?);
    };
    var reader: DirectoryReader = .{ .allocator = allocator, .budget = budget, .progress = progress, .root = path.len == 0 };
    errdefer reader.entries.deinit(allocator);
    var first = true;
    while (true) {
        if (cancel) |flag| try checkCancel(flag);
        const rc = lib.smbwebclient_list_batch(ctx, fh.?, DirectoryReader.visit, &reader, @intFromBool(first));
        first = false;
        if (reader.err) |err| return err;
        if (rc == 1) break;
        if (rc == 2) return error.InvalidRemoteName;
        if (rc != 0) return if (ctx.*) |c| lib.mapStatus(rc, c) else error.Unavailable;
    }
    return reader.entries.toOwnedSlice(allocator);
}

pub fn list(allocator: std.mem.Allocator, creds: Creds, share: []const u8, path: []const u8) Error![]Entry {
    if (!validShareName(share)) return error.InvalidPath;
    const cpath = try validatePublicPath(allocator, path);
    const conn = try lib.openShare(allocator, creds, share);
    var ctx: ?*lib.Context = conn.ctx;
    defer closeContext(ctx);
    var budget: DirectoryBudget = .{ .entries = MAX_LIST_ENTRIES };
    return readDirectory(&ctx, allocator, cpath, &budget, null, null);
}

pub const DownloadFile = struct {
    ctx: *lib.Context,
    fh: *lib.Fh,
    size: u64,

    pub fn close(self: *DownloadFile) void {
        _ = lib.smb2_close(self.ctx, self.fh);
        _ = lib.smb2_disconnect_share(self.ctx);
        lib.smb2_destroy_context(self.ctx);
    }

    pub fn readAt(self: *DownloadFile, buf: []u8, offset: u64) Error!usize {
        return lib.preadBounded(self.ctx, self.fh, buf, offset);
    }
};

/// Open a file for download and stat it before any HTTP headers are sent.
pub fn openDownload(allocator: std.mem.Allocator, creds: Creds, share: []const u8, path: []const u8) Error!DownloadFile {
    if (!validShareName(share)) return error.InvalidPath;
    const cpath = try validatePublicPath(allocator, path);
    if (cpath.len == 0) return error.InvalidPath;
    const cpath_z = try lib.dupZ(allocator, cpath);

    const ctx = try lib.newContext(allocator, creds);
    var connected = false;
    errdefer {
        if (connected) _ = lib.smb2_disconnect_share(ctx);
        lib.smb2_destroy_context(ctx);
    }

    try lib.connectShare(ctx, allocator, creds, share);
    connected = true;

    const fh = lib.smb2_open(ctx, cpath_z.ptr, lib.O_RDONLY) orelse return lib.mapStatus(0, ctx);
    errdefer _ = lib.smb2_close(ctx, fh);

    var st: lib.Stat64 = undefined;
    const frc = lib.smb2_fstat(ctx, fh, &st);
    if (frc < 0) return lib.mapStatus(frc, ctx);
    if (st.smb2_type == lib.SMB2_TYPE_DIRECTORY) return error.NotFound;

    return .{ .ctx = ctx, .fh = fh, .size = st.smb2_size };
}

pub fn mkdir(allocator: std.mem.Allocator, creds: Creds, share: []const u8, path: []const u8) Error!void {
    if (!validShareName(share)) return error.InvalidPath;
    const cp = try validatePublicPath(allocator, path);
    if (cp.len == 0) return error.InvalidPath;
    if (!validNewName(lastSegment(cp))) return error.InvalidPath;
    const cp_z = try lib.dupZ(allocator, cp);

    var conn = try lib.openShare(allocator, creds, share);
    defer conn.deinit();
    const rc = lib.smb2_mkdir(conn.ctx, cp_z.ptr);
    if (rc < 0) return lib.mapStatus(rc, conn.ctx);
}

pub fn rename(allocator: std.mem.Allocator, creds: Creds, share: []const u8, from_raw: []const u8, to_raw: []const u8) Error!void {
    if (!validShareName(share)) return error.InvalidPath;
    const from_cp = try validatePublicPath(allocator, from_raw);
    const to_cp = try validatePublicPath(allocator, to_raw);
    if (from_cp.len == 0 or to_cp.len == 0) return error.InvalidPath;
    if (!validNewName(lastSegment(to_cp))) return error.InvalidPath;
    // Client guard before SMB: same path or target inside the source subtree.
    if (from_cp.len == to_cp.len and std.ascii.eqlIgnoreCase(from_cp, to_cp)) return error.InvalidPath;
    if (to_cp.len > from_cp.len and to_cp[from_cp.len] == '\\' and
        std.ascii.eqlIgnoreCase(to_cp[0..from_cp.len], from_cp))
        return error.InvalidPath;

    const from_z = try lib.dupZ(allocator, from_cp);
    const to_z = try lib.dupZ(allocator, to_cp);
    var conn = try lib.openShare(allocator, creds, share);
    defer conn.deinit();
    // libsmb2's lib.smb2_rename sets replace_if_exist = 0.
    const rc = lib.smb2_rename(conn.ctx, from_z.ptr, to_z.ptr);
    if (rc < 0) return lib.mapStatus(rc, conn.ctx);
}

fn requireAbsent(ctx: *lib.Context, path: [:0]const u8) Error!void {
    var st: lib.Stat64 = undefined;
    const rc = lib.smb2_stat(ctx, path.ptr, &st);
    if (rc == 0) return error.Conflict;
    const err = lib.mapStatus(rc, ctx);
    if (err != error.NotFound) return err;
}

fn closeStaged(ctx: *?*lib.Context, fh: *lib.Fh, discard: bool) void {
    if (discard and ctx.* != null) {
        var rejected: c_int = 0;
        _ = lib.smbwebclient_capture_delete(ctx, fh, &rejected);
    }
    if (ctx.*) |c| _ = lib.smb2_close(c, fh);
}

fn closeContext(ctx: ?*lib.Context) void {
    if (ctx) |c| {
        _ = lib.smb2_disconnect_share(c);
        lib.smb2_destroy_context(c);
    }
}

pub const UploadFile = struct {
    ctx: ?*lib.Context,
    fh: ?*lib.Fh,
    dest_z: [:0]const u8,
    chunk: u32,
    offset: u64 = 0,
    done: bool = false,

    pub fn chunkSize(self: *const UploadFile) usize {
        return self.chunk;
    }

    pub fn write(self: *UploadFile, data: []const u8) Error!void {
        const ctx = self.ctx orelse return error.Unavailable;
        self.offset = try lib.pwriteAll(ctx, self.fh orelse return error.Unavailable, data, self.offset, self.chunk);
    }

    fn cleanup(self: *UploadFile, discard: bool) void {
        if (self.done) return;
        if (self.fh) |fh| closeStaged(&self.ctx, fh, discard);
        self.fh = null;
        closeContext(self.ctx);
        self.ctx = null;
        self.done = true;
    }

    pub fn abort(self: *UploadFile) void {
        self.cleanup(true);
    }

    pub fn finish(self: *UploadFile, expected_size: u64) Error!void {
        return self.finishVerified(expected_size, null);
    }

    fn finishVerified(self: *UploadFile, expected_size: u64, expected_digest: ?[]const u8) Error!void {
        if (self.done) return error.Unavailable;
        var publication_attempted = false;
        defer self.cleanup(!publication_attempted);
        const ctx = self.ctx orelse return error.Unavailable;
        const fh = self.fh orelse return error.Unavailable;
        var st: lib.Stat64 = undefined;
        if (self.offset != expected_size or lib.smb2_fsync(ctx, fh) < 0 or
            lib.smb2_fstat(ctx, fh, &st) < 0 or st.smb2_type == lib.SMB2_TYPE_DIRECTORY or
            st.smb2_size != expected_size) return error.Unavailable;
        publication_attempted = true;
        const rc = lib.smbwebclient_restore_rename(&self.ctx, fh, self.dest_z.ptr, null);
        if (rc == rename_collision) {
            publication_attempted = false;
            return error.Conflict;
        }
        if (rc < 0) return if (self.ctx) |c| lib.mapStatus(rc, c) else error.Unavailable;
        if (expected_digest) |digest| {
            var expected: [32]u8 = undefined;
            _ = std.fmt.hexToBytes(&expected, digest) catch return error.Unavailable;
            var buf: [64 * 1024]u8 = undefined;
            try verifyRemote(self.ctx.?, fh, expected_size, st.smb2_ino, false, expected, &buf);
        }
        const crc = lib.smb2_close(self.ctx.?, fh);
        self.fh = null;
        if (crc < 0) return lib.mapStatus(crc, self.ctx.?);
    }
};

pub fn openUpload(
    allocator: std.mem.Allocator,
    creds: Creds,
    share: []const u8,
    dir_path_raw: []const u8,
    dest_name: []const u8,
    temp_name: []const u8,
) Error!UploadFile {
    if (!validShareName(share)) return error.InvalidPath;
    if (!validNewName(dest_name)) return error.InvalidPath;
    if (!isTempName(temp_name)) return error.InvalidPath;

    const dir_cp = try validatePublicPath(allocator, dir_path_raw);
    const conn = try lib.openShare(allocator, creds, share);
    return openUploadOnConnection(allocator, conn, dir_cp, dest_name, temp_name);
}

fn openUploadOnConnection(allocator: std.mem.Allocator, conn: lib.Conn, dir_cp: []const u8, dest_name: []const u8, temp_name: []const u8) Error!UploadFile {
    var ctx: ?*lib.Context = conn.ctx;
    errdefer closeContext(ctx);
    const dest_rel = try joinRel(allocator, dir_cp, dest_name);
    const temp_rel = try joinRel(allocator, dir_cp, temp_name);
    const dest_z = try lib.dupZ(allocator, dest_rel);
    const temp_z = try lib.dupZ(allocator, temp_rel);

    try requireAbsent(ctx.?, dest_z);

    var fh: ?*lib.Fh = null;
    const rc = lib.smbwebclient_restore_create(&ctx, temp_z.ptr, &fh, 0);
    if (rc < 0 or fh == null) return if (ctx) |c| lib.mapStatus(rc, c) else error.Unavailable;
    return .{ .ctx = ctx, .fh = fh.?, .dest_z = dest_z, .chunk = lib.writeChunkSize(ctx.?) };
}

pub const Progress = struct {
    bytes_done: std.atomic.Value(u64) = .init(0),
    bytes_total: std.atomic.Value(i64) = .init(-1),
    files_done: std.atomic.Value(u64) = .init(0),
    files_total: std.atomic.Value(i64) = .init(-1),
    files_skipped: std.atomic.Value(u64) = .init(0),
};

fn checkCancel(cancel: *const std.atomic.Value(bool)) Error!void {
    if (cancel.load(.acquire)) return error.Cancelled;
}

fn sameSnapshot(before: lib.Stat64, after: lib.Stat64) bool {
    return after.smb2_type == before.smb2_type and after.smb2_reparse_tag == 0 and
        after.smb2_ino == before.smb2_ino and after.smb2_size == before.smb2_size and
        after.smb2_mtime == before.smb2_mtime and after.smb2_mtime_nsec == before.smb2_mtime_nsec and
        after.smb2_ctime == before.smb2_ctime and after.smb2_ctime_nsec == before.smb2_ctime_nsec;
}

fn checkCaptureStreams(ctx: *?*lib.Context, fh: *lib.Fh, directory: bool) Error!void {
    const rc = lib.smbwebclient_capture_check_streams(ctx, fh, @intFromBool(directory));
    if (rc < 0) return error.StreamCheckFailed;
    if (rc > 0) return error.UnsupportedStreams;
}

pub fn captureFile(allocator: std.mem.Allocator, io: std.Io, creds: Creds, share: []const u8, path: []const u8, root_path: []const u8, id: [16]u8, metadata: trash_store.Metadata, max_bytes: u64, progress: *Progress, cancel: *const std.atomic.Value(bool)) Error![]u8 {
    return capture(allocator, io, creds, share, path, root_path, id, metadata, max_bytes, progress, cancel, .file, false);
}

test "capture refuses the share root before contacting SMB" {
    var progress: Progress = .{};
    const cancel: std.atomic.Value(bool) = .init(false);
    try std.testing.expectError(error.InvalidPath, captureFile(std.testing.allocator, std.testing.io, .{ .server = "", .domain = "", .user = "", .password = "" }, "test", "", "", @splat(1), .{ .original_path = "", .deleted_at = "", .deleted_by = "" }, 10, &progress, &cancel));
}

pub fn trashList(allocator: std.mem.Allocator, io: std.Io, creds: Creds, share: []const u8, root_path: []const u8) Error![]TrashEntry {
    var conn = try lib.openShare(allocator, creds, share);
    defer conn.deinit();
    const scope = localTrashScope(io, allocator, root_path, creds, share, false) catch |err| {
        if (err == error.NotFound) return allocator.alloc(TrashEntry, 0);
        return err;
    };
    defer scope.close(io);
    var entries: std.ArrayList(TrashEntry) = .empty;
    var it = scope.iterate();
    while (it.next(io) catch return error.Unavailable) |dir_entry| {
        if (dir_entry.kind != .directory or !trash_store.validId(dir_entry.name)) continue;
        const entry = trash_store.openEntry(scope, io, allocator, dir_entry.name) catch |err| {
            if (err == error.EntryNotReady or err == error.UnsafePermissions) continue;
            try entries.append(allocator, .{
                .id = try allocator.dupe(u8, dir_entry.name),
                .original_path = try allocator.dupe(u8, dir_entry.name),
                .is_dir = false,
                .size = null,
                .deleted_at = "",
                .deleted_by = "",
                .incomplete = true,
            });
            continue;
        };
        defer entry.close(io);
        try entries.append(allocator, .{
            .id = try allocator.dupe(u8, dir_entry.name),
            .original_path = entry.metadata.original_path,
            .is_dir = entry.metadata.is_dir,
            .size = entry.metadata.size,
            .deleted_at = entry.metadata.deleted_at,
            .deleted_by = entry.metadata.deleted_by,
            .incomplete = false,
        });
    }
    return entries.toOwnedSlice(allocator);
}

pub fn purge(allocator: std.mem.Allocator, io: std.Io, creds: Creds, share: []const u8, root_path: []const u8, id: []const u8) Error!void {
    if (!trash_store.validId(id)) return error.InvalidPath;
    var conn = try lib.openShare(allocator, creds, share);
    defer conn.deinit();
    const scope = try localTrashScope(io, allocator, root_path, creds, share, false);
    defer scope.close(io);
    trash_store.purgeEntry(scope, io, id) catch |err| return if (err == error.FileNotFound) error.NotFound else error.Unavailable;
}

pub fn restore(allocator: std.mem.Allocator, io: std.Io, creds: Creds, share: []const u8, root_path: []const u8, id: []const u8) Error!void {
    if (!trash_store.validId(id)) return error.InvalidPath;
    var conn = try lib.openShare(allocator, creds, share);
    var conn_owned = true;
    defer if (conn_owned) conn.deinit();
    const scope = try localTrashScope(io, allocator, root_path, creds, share, false);
    defer scope.close(io);
    {
        const entry = trash_store.openEntry(scope, io, allocator, id) catch return error.NotFound;
        defer entry.close(io);
        if (entry.metadata.is_dir) return error.Unavailable;
        const cp = try validatePublicPath(allocator, entry.metadata.original_path);
        if (cp.len == 0 or std.mem.indexOfScalar(u8, cp, ':') != null) return error.InvalidPath;
        var nonce: [8]u8 = undefined;
        io.randomSecure(&nonce) catch return error.Unavailable;
        const temp_name = try std.fmt.allocPrint(allocator, "{s}{s}", .{ temp_prefix, &std.fmt.bytesToHex(nonce, .lower) });
        conn_owned = false;
        var upload = try openUploadOnConnection(allocator, conn, parentDir(cp), lastSegment(cp), temp_name);
        defer upload.abort();
        var buf: [64 * 1024]u8 = undefined;
        var read_buf: [64 * 1024]u8 = undefined;
        var reader = entry.payload.reader(io, &read_buf);
        if ((entry.payload.stat(io) catch return error.Unavailable).size != entry.metadata.size) return error.Unavailable;
        const digest = try uploadContents(upload.ctx.?, upload.fh.?, &reader.interface, entry.metadata.size, &buf, null, null);
        if (!std.mem.eql(u8, &std.fmt.bytesToHex(digest, .lower), &entry.metadata.sha256)) return error.Unavailable;
        upload.offset = entry.metadata.size;
        try upload.finishVerified(upload.offset, &entry.metadata.sha256);
    }
    trash_store.purgeEntry(scope, io, id) catch return error.Unavailable;
}

const LockedNode = struct {
    relative: []const u8,
    fh: ?*lib.Fh,
    stat: lib.Stat64,
    is_dir: bool,
};

const MAX_DIRECTORY_NODES = 10000;
const FILE_ATTRIBUTE_DIRECTORY = 0x10;
const FILE_ATTRIBUTE_REPARSE_POINT = 0x400;

fn verifyLocked(ctx: *?*lib.Context, node: LockedNode) Error!void {
    const fh = node.fh orelse return error.Unavailable;
    try checkCaptureStreams(ctx, fh, node.is_dir);
    var now: lib.Stat64 = undefined;
    if (lib.smb2_fstat(ctx.*.?, fh, &now) < 0) return error.Unavailable;
    if (!sameSnapshot(node.stat, now)) return error.Unavailable;
}

const LockedTree = struct {
    arena: std.mem.Allocator,
    ctx: *?*lib.Context,
    nodes: std.ArrayList(LockedNode) = .empty,
    total_bytes: i64 = 0,
    total_files: i64 = 0,
    max_file_bytes: u64,
    ancestors: std.ArrayList(*lib.Fh) = .empty,
    cancel: *const std.atomic.Value(bool),

    fn deinit(tree: *LockedTree) void {
        if (tree.ctx.*) |ctx| {
            for (tree.nodes.items) |node| if (node.fh) |fh| {
                _ = lib.smb2_close(ctx, fh);
            };
            for (tree.ancestors.items) |fh| _ = lib.smb2_close(ctx, fh);
        }
    }

    fn lockAncestors(tree: *LockedTree, cp: []const u8, legacy_trusted: bool) Error!void {
        // Query the share root and keep each ancestor open without share-delete.
        var end: usize = 0;
        while (end < cp.len) {
            try checkCancel(tree.cancel);
            const path = try lib.dupZ(tree.arena, cp[0..end]);
            var fh: ?*lib.Fh = null;
            if (lib.smbwebclient_capture_open(tree.ctx, path.ptr, &fh, 1, 0) < 0 or fh == null) return error.InvalidPath;
            tree.ancestors.append(tree.arena, fh.?) catch {
                _ = lib.smb2_close(tree.ctx.*.?, fh.?);
                return error.OutOfMemory;
            };
            if (end == 0 and !legacy_trusted and lib.smbwebclient_supports_reparse(tree.ctx, fh.?) != 1) return error.UnsafeDirectoryServer;
            end = std.mem.indexOfScalarPos(u8, cp, end + @as(usize, @intFromBool(end != 0)), '\\') orelse break;
        }
    }

    fn allowParentWrite(tree: *LockedTree, cp: []const u8) Error!void {
        const last = &tree.ancestors.items[tree.ancestors.items.len - 1];
        const old = last.*;
        // MS-FSA FileRenameInformation opens the destination parent for
        // FILE_ADD_SUBDIRECTORY. Keep a no-share-delete handle throughout the
        // handoff. The already-held staging root keeps the parent nonempty, so
        // a conforming reparse-capable server cannot turn it into a reparse point.
        if (lib.smbwebclient_supports_reparse(tree.ctx, old) != 1) return error.UnsafeDirectoryServer;
        var before: lib.Stat64 = undefined;
        if (lib.smb2_fstat(tree.ctx.*.?, old, &before) < 0 or before.smb2_reparse_tag != 0 or before.smb2_ino == 0) return error.Unavailable;
        const path = try lib.dupZ(tree.arena, parentDir(cp));
        var replacement: ?*lib.Fh = null;
        if (lib.smbwebclient_publish_parent(tree.ctx, path.ptr, &replacement) < 0 or replacement == null) return error.Unavailable;
        const fh = replacement.?;
        var retained = false;
        defer if (!retained) {
            if (tree.ctx.*) |ctx| _ = lib.smb2_close(ctx, fh);
        };
        var after: lib.Stat64 = undefined;
        if (lib.smb2_fstat(tree.ctx.*.?, fh, &after) < 0 or after.smb2_reparse_tag != 0 or after.smb2_ino != before.smb2_ino) return error.Unavailable;
        last.* = fh;
        retained = true;
        if (lib.smb2_close(tree.ctx.*.?, old) < 0) return error.Unavailable;
    }

    fn lock(tree: *LockedTree, cp: []const u8, relative: []const u8, is_dir: bool, expected_inode: ?u64, depth: u32) Error!void {
        try checkCancel(tree.cancel);
        if (tree.nodes.items.len >= MAX_DIRECTORY_NODES or depth > PURGE_MAX_DEPTH or cp.len > MAX_PATH_LEN) return error.Unavailable;
        const path = try lib.dupZ(tree.arena, cp);
        var fh: ?*lib.Fh = null;
        if (lib.smbwebclient_capture_open(tree.ctx, path.ptr, &fh, @intFromBool(is_dir), 1) < 0 or fh == null) return error.Unavailable;
        var retained = false;
        defer if (!retained) {
            if (tree.ctx.*) |ctx| _ = lib.smb2_close(ctx, fh.?);
        };
        try checkCaptureStreams(tree.ctx, fh.?, is_dir);
        var st: lib.Stat64 = undefined;
        const stat_rc = lib.smb2_fstat(tree.ctx.*.?, fh.?, &st);
        if (stat_rc < 0) return lib.mapStatus(stat_rc, tree.ctx.*.?);
        if (st.smb2_type != @as(u32, @intFromBool(is_dir)) or st.smb2_reparse_tag != 0) return error.InvalidPath;
        if (expected_inode) |inode| if (inode == 0 or inode != st.smb2_ino) return error.Unavailable;
        const node: LockedNode = .{ .relative = relative, .fh = fh, .stat = st, .is_dir = is_dir };
        try tree.nodes.append(tree.arena, node);
        retained = true;
        if (!is_dir) {
            if (st.smb2_size > tree.max_file_bytes or st.smb2_size > std.math.maxInt(i64)) return error.TrashFileTooLarge;
            tree.total_bytes = std.math.add(i64, tree.total_bytes, @intCast(st.smb2_size)) catch return error.Unavailable;
            tree.total_files += 1;
            return;
        }
        var first = true;
        while (true) {
            try checkCancel(tree.cancel);
            var child: lib.CaptureDirent = undefined;
            const rc = lib.smbwebclient_capture_next(tree.ctx, fh.?, &child, @intFromBool(first));
            first = false;
            if (rc == 1) break;
            if (rc == 2) return error.InvalidRemoteName;
            if (rc != 0) return error.Unavailable;
            const name = std.mem.sliceTo(&child.name, 0);
            if (std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) continue;
            if (isTempName(name) or isCopyTempName(name)) return error.DirectoryStagingPresent;
            if (!validNewName(name) or (child.attributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0) return error.InvalidPath;
            const child_cp = try joinRel(tree.arena, cp, name);
            const child_rel = try joinRel(tree.arena, relative, name);
            try tree.lock(child_cp, child_rel, (child.attributes & FILE_ATTRIBUTE_DIRECTORY) != 0, child.inode, depth + 1);
        }
    }
};

const RemoteReader = struct {
    ctx: *lib.Context,
    fh: *lib.Fh,
    size: u64,
    offset: u64 = 0,
    buf: []u8,
    progress: ?*Progress = null,
    cancel: ?*const std.atomic.Value(bool) = null,
    reader: std.Io.Reader = .{ .vtable = &.{ .stream = stream }, .buffer = &.{}, .seek = 0, .end = 0 },

    fn stream(r: *std.Io.Reader, writer: *std.Io.Writer, limit: std.Io.Limit) std.Io.Reader.StreamError!usize {
        const self: *RemoteReader = @alignCast(@fieldParentPtr("reader", r));
        if (self.cancel) |cancel| if (cancel.load(.acquire)) return error.ReadFailed;
        if (self.offset >= self.size) return error.EndOfStream;
        const want = limit.minInt(@intCast(@min(self.size - self.offset, self.buf.len)));
        const n = lib.preadBounded(self.ctx, self.fh, self.buf[0..want], self.offset) catch return error.ReadFailed;
        if (n == 0) return error.EndOfStream;
        try writer.writeAll(self.buf[0..n]);
        self.offset += n;
        if (self.progress) |progress| _ = progress.bytes_done.fetchAdd(n, .monotonic);
        return n;
    }
};

pub fn captureDirectory(allocator: std.mem.Allocator, io: std.Io, creds: Creds, share: []const u8, path: []const u8, root_path: []const u8, id: [16]u8, metadata: trash_store.Metadata, max_bytes: u64, progress: *Progress, cancel: *const std.atomic.Value(bool), legacy_trusted: bool) Error![]u8 {
    return capture(allocator, io, creds, share, path, root_path, id, metadata, max_bytes, progress, cancel, .directory, legacy_trusted);
}

const CaptureKind = enum { file, directory };

fn capture(allocator: std.mem.Allocator, io: std.Io, creds: Creds, share: []const u8, path: []const u8, root_path: []const u8, id: [16]u8, metadata: trash_store.Metadata, max_bytes: u64, progress: *Progress, cancel: *const std.atomic.Value(bool), kind: CaptureKind, legacy_trusted: bool) Error![]u8 {
    const directory = kind == .directory;
    if (!validShareName(share)) return error.InvalidPath;
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const cp = try validatePublicPath(arena, path);
    if (cp.len == 0 or std.mem.indexOfScalar(u8, cp, ':') != null) return error.InvalidPath;
    try checkCancel(cancel);
    const conn = try lib.openShare(arena, creds, share);
    var ctx: ?*lib.Context = conn.ctx;
    defer if (ctx) |c| {
        _ = lib.smb2_disconnect_share(c);
        lib.smb2_destroy_context(c);
    };
    var tree: LockedTree = .{ .arena = arena, .ctx = &ctx, .max_file_bytes = max_bytes, .cancel = cancel };
    defer tree.deinit();
    if (directory) try tree.lockAncestors(cp, legacy_trusted);
    try tree.lock(cp, "", directory, null, 0);
    progress.files_total.store(tree.total_files, .monotonic);
    progress.bytes_total.store(tree.total_bytes, .monotonic);
    const scope = try localTrashScope(io, arena, root_path, creds, share, true);
    defer scope.close(io);
    const archive_name = if (directory) try std.fmt.allocPrint(arena, "{s}.tar", .{lastSegment(cp)[0..@min(lastSegment(cp).len, 28)]}) else lastSegment(cp);
    var stage = trash_store.Stage.begin(scope, io, arena, id, archive_name) catch return error.Unavailable;
    defer stage.deinit(io);
    var attempted = false;
    defer if (!attempted) {
        stage.ready = false;
    };
    var file_writer = stage.payload.writerStreaming(io, &.{});
    var sink = file_writer.interface.hashed(std.crypto.hash.sha2.Sha256.init(.{}), &.{});
    const buf = try arena.alloc(u8, lib.MAX_WRITE_CHUNK);
    if (directory) {
        var tar: std.tar.Writer = .{ .underlying_writer = &sink.writer };
        for (tree.nodes.items[1..]) |node| {
            try checkCancel(cancel);
            const relative = try toSlashPath(arena, node.relative);
            if (node.is_dir) {
                tar.writeDir(relative, .{ .mode = 0o700, .mtime = node.stat.smb2_mtime }) catch return error.Unavailable;
            } else {
                var reader: RemoteReader = .{ .ctx = ctx.?, .fh = node.fh.?, .size = node.stat.smb2_size, .buf = buf, .progress = progress, .cancel = cancel };
                tar.writeFileStream(relative, node.stat.smb2_size, &reader.reader, .{ .mode = 0o600, .mtime = node.stat.smb2_mtime }) catch return error.Unavailable;
                _ = progress.files_done.fetchAdd(1, .monotonic);
            }
        }
        tar.finishPedantically() catch return error.Unavailable;
    } else {
        const node = tree.nodes.items[0];
        var reader: RemoteReader = .{ .ctx = ctx.?, .fh = node.fh.?, .size = node.stat.smb2_size, .buf = buf, .progress = progress, .cancel = cancel };
        reader.reader.streamExact64(&sink.writer, node.stat.smb2_size) catch {
            try checkCancel(cancel);
            return error.Unavailable;
        };
    }
    var meta = metadata;
    meta.original_path = try toSlashPath(arena, cp);
    meta.is_dir = directory;
    stage.commit(io, arena, if (directory) file_writer.logicalPos() else @intCast(tree.total_bytes), sink.hasher.finalResult(), meta) catch return error.Unavailable;
    for (tree.nodes.items) |node| {
        try checkCancel(cancel);
        try verifyLocked(&ctx, node);
    }
    var remaining = tree.nodes.items.len;
    while (remaining > 0) {
        if (cancel.load(.acquire)) return if (directory and attempted) error.DirectoryDeleteIncomplete else error.Cancelled;
        remaining -= 1;
        const node = &tree.nodes.items[remaining];
        attempted = true;
        var rejected: c_int = 0;
        if (lib.smbwebclient_capture_delete(&ctx, node.fh.?, &rejected) < 0) {
            if (rejected != 0 and remaining + 1 == tree.nodes.items.len) {
                attempted = false;
                return error.Unavailable;
            }
            return if (directory) error.DirectoryDeleteIncomplete else error.Unavailable;
        }
        const rc = lib.smb2_close(ctx.?, node.fh.?);
        node.fh = null;
        if (rc < 0) return if (directory) error.DirectoryDeleteIncomplete else error.Unavailable;
    }
    if (!directory) progress.files_done.store(1, .monotonic);
    return allocator.dupe(u8, stage.name);
}

const StagedNode = struct {
    relative: []const u8,
    fh: ?*lib.Fh,
    is_dir: bool,
    size: u64 = 0,
    inode: u64 = 0,
    digest: [32]u8 = @splat(0),
};

fn archivePath(allocator: std.mem.Allocator, name: []const u8, is_dir: bool) Error![]u8 {
    const raw = if (is_dir and std.mem.endsWith(u8, name, "/")) name[0 .. name.len - 1] else name;
    if (raw.len == 0 or raw[0] == '/' or std.mem.indexOfScalar(u8, raw, '\\') != null) return error.InvalidPath;
    var segments = std.mem.splitScalar(u8, raw, '/');
    while (segments.next()) |segment| if (!validNewName(segment)) return error.InvalidPath;
    return canonicalizePath(allocator, raw);
}

test "archive paths never escape the restored tree" {
    const alloc = std.testing.allocator;
    for ([_][]const u8{ "../other", "/absolute", "a//b", "a\\b", "a/../b", "a:stream" }) |path| {
        try std.testing.expectError(error.InvalidPath, archivePath(alloc, path, false));
    }
    const path = try archivePath(alloc, "a/b/", true);
    defer alloc.free(path);
    try std.testing.expectEqualStrings("a\\b", path);
}

fn createStagedNode(ctx: *?*lib.Context, arena: std.mem.Allocator, nodes: *std.ArrayList(StagedNode), path: []const u8, relative: []const u8, is_dir: bool) Error!*StagedNode {
    const z = try lib.dupZ(arena, path);
    var fh: ?*lib.Fh = null;
    const rc = lib.smbwebclient_restore_create(ctx, z.ptr, &fh, @intFromBool(is_dir));
    if (rc < 0 or fh == null) return if (ctx.*) |c| lib.mapStatus(rc, c) else error.Unavailable;
    nodes.append(arena, .{ .relative = relative, .fh = fh, .is_dir = is_dir }) catch {
        var rejected: c_int = 0;
        _ = lib.smbwebclient_capture_delete(ctx, fh.?, &rejected);
        if (ctx.*) |c| _ = lib.smb2_close(c, fh.?);
        return error.OutOfMemory;
    };
    var st: lib.Stat64 = undefined;
    if (lib.smb2_fstat(ctx.*.?, fh.?, &st) < 0 or st.smb2_reparse_tag != 0 or st.smb2_type != @as(u32, @intFromBool(is_dir))) return error.Unavailable;
    const node = &nodes.items[nodes.items.len - 1];
    node.inode = st.smb2_ino;
    return node;
}

fn closeStagedNodes(ctx: *?*lib.Context, nodes: []const StagedNode, discard: bool) void {
    var i = nodes.len;
    while (i > 0) {
        i -= 1;
        if (ctx.* == null) break;
        if (nodes[i].fh) |fh| closeStaged(ctx, fh, discard);
    }
}

fn closeStagedChildren(ctx: *lib.Context, nodes: []StagedNode) Error!void {
    var i = nodes.len;
    while (i > 1) {
        i -= 1;
        const node = &nodes[i];
        const rc = lib.smb2_close(ctx, node.fh.?);
        node.fh = null;
        if (rc < 0) return error.Unavailable;
    }
}

fn verifyRemote(ctx: *lib.Context, fh: *lib.Fh, size: u64, inode: u64, is_dir: bool, digest: ?[32]u8, buf: []u8) Error!void {
    var st: lib.Stat64 = undefined;
    if (lib.smb2_fstat(ctx, fh, &st) < 0 or st.smb2_reparse_tag != 0 or st.smb2_ino != inode or st.smb2_type != @as(u32, @intFromBool(is_dir))) return error.Unavailable;
    if (is_dir) return;
    if (st.smb2_size != size) return error.Unavailable;
    const expected = digest orelse return;
    var reader: RemoteReader = .{ .ctx = ctx, .fh = fh, .size = size, .buf = buf };
    var sink = std.Io.Writer.Hashing(std.crypto.hash.sha2.Sha256).init(&.{});
    reader.reader.streamExact64(&sink.writer, size) catch return error.Unavailable;
    if (!std.mem.eql(u8, &sink.hasher.finalResult(), &expected)) return error.Unavailable;
}

fn verifyStagedNode(ctx: *lib.Context, fh: *lib.Fh, node: StagedNode, buf: []u8) Error!void {
    return verifyRemote(ctx, fh, node.size, node.inode, node.is_dir, node.digest, buf);
}

fn uploadContents(ctx: *lib.Context, fh: *lib.Fh, reader: *std.Io.Reader, size: u64, buf: []u8, progress: ?*Progress, cancel: ?*const std.atomic.Value(bool)) Error![32]u8 {
    var hash = std.crypto.hash.sha2.Sha256.init(.{});
    var written: u64 = 0;
    const chunk = lib.writeChunkSize(ctx);
    while (written < size) {
        if (cancel) |flag| try checkCancel(flag);
        const want: usize = @intCast(@min(size - written, buf.len));
        reader.readSliceAll(buf[0..want]) catch return error.Unavailable;
        hash.update(buf[0..want]);
        written = try lib.pwriteAll(ctx, fh, buf[0..want], written, chunk);
        if (progress) |p| _ = p.bytes_done.fetchAdd(want, .monotonic);
    }
    if (lib.smb2_fsync(ctx, fh) < 0) return error.Unavailable;
    return hash.finalResult();
}

pub fn restoreDirectory(allocator: std.mem.Allocator, io: std.Io, creds: Creds, share: []const u8, root_path: []const u8, id: []const u8, progress: *Progress, cancel: *const std.atomic.Value(bool), legacy_trusted: bool) Error!void {
    if (!trash_store.validId(id)) return error.InvalidPath;
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    try checkCancel(cancel);
    const conn = try lib.openShare(arena, creds, share);
    var ctx: ?*lib.Context = conn.ctx;
    defer if (ctx) |c| {
        _ = lib.smb2_disconnect_share(c);
        lib.smb2_destroy_context(c);
    };
    const scope = try localTrashScope(io, arena, root_path, creds, share, false);
    defer scope.close(io);
    const entry = trash_store.openEntry(scope, io, arena, id) catch return error.NotFound;
    var entry_open = true;
    defer if (entry_open) entry.close(io);
    if (!entry.metadata.is_dir) return error.InvalidPath;
    const cp = try validatePublicPath(arena, entry.metadata.original_path);
    if (cp.len == 0 or std.mem.indexOfScalar(u8, cp, ':') != null) return error.InvalidPath;
    const buf = try arena.alloc(u8, lib.MAX_WRITE_CHUNK);
    // Validate the entire local archive before creating anything remotely.
    if (entry.metadata.size > std.math.maxInt(i64)) return error.Unavailable;
    var expected: [32]u8 = undefined;
    _ = std.fmt.hexToBytes(&expected, &entry.metadata.sha256) catch return error.Unavailable;
    trash_store.verifyPayload(entry.payload, io, entry.metadata.size, expected, cancel) catch |err| return if (err == error.Cancelled) error.Cancelled else error.Unavailable;
    var ancestors: LockedTree = .{ .arena = arena, .ctx = &ctx, .max_file_bytes = 0, .cancel = cancel };
    defer ancestors.deinit();
    try ancestors.lockAncestors(cp, legacy_trusted);
    const dest_z = try lib.dupZ(arena, cp);
    try requireAbsent(ctx.?, dest_z);
    var nonce: [16]u8 = undefined;
    io.randomSecure(&nonce) catch return error.Unavailable;
    const stage = try copyStagingPath(arena, cp, nonce);
    var nodes: std.ArrayList(StagedNode) = .empty;
    var publication_attempted = false;
    defer closeStagedNodes(&ctx, nodes.items, !publication_attempted);
    _ = try createStagedNode(&ctx, arena, &nodes, stage, "", true);
    var read_buffer: [64 * 1024]u8 = undefined;
    var reader = entry.payload.reader(io, &read_buffer);
    var file_names: [MAX_PATH_LEN + 1]u8 = undefined;
    var link_names: [MAX_PATH_LEN + 1]u8 = undefined;
    var iterator = std.tar.Iterator.init(&reader.interface, .{ .file_name_buffer = &file_names, .link_name_buffer = &link_names });
    progress.bytes_total.store(@intCast(entry.metadata.size), .monotonic);
    while (iterator.next() catch return error.Unavailable) |file| {
        try checkCancel(cancel);
        if (nodes.items.len >= MAX_DIRECTORY_NODES or file.kind == .sym_link or file.link_name.len != 0) return error.InvalidPath;
        const directory = file.kind == .directory;
        if (directory and file.size != 0) return error.InvalidPath;
        const relative = try archivePath(arena, file.name, directory);
        const path = try joinRel(arena, stage, relative);
        if (path.len > MAX_PATH_LEN) return error.InvalidPath;
        const node = try createStagedNode(&ctx, arena, &nodes, path, relative, directory);
        if (directory) continue;
        node.size = file.size;
        node.digest = try uploadContents(ctx.?, node.fh.?, iterator.reader, file.size, buf, progress, cancel);
        iterator.unread_file_bytes = 0;
        try verifyStagedNode(ctx.?, node.fh.?, node.*, buf);
        _ = progress.files_done.fetchAdd(1, .monotonic);
    }
    try checkCancel(cancel);
    try verifyTreeEntries(&ctx, nodes.items);
    try requireAbsent(ctx.?, dest_z);
    // Some servers refuse directory rename with open descendants. Retain the
    // root handle, close verified children and never recursively delete by path.
    try closeStagedChildren(ctx.?, nodes.items);
    publication_attempted = true;
    var sharing_violation: c_int = 0;
    var rename_rc = lib.smbwebclient_restore_rename(&ctx, nodes.items[0].fh.?, dest_z.ptr, &sharing_violation);
    if (rename_rc < 0 and sharing_violation != 0 and ctx != null) {
        ancestors.allowParentWrite(cp) catch return error.DirectoryRestoreIncomplete;
        rename_rc = lib.smbwebclient_restore_rename(&ctx, nodes.items[0].fh.?, dest_z.ptr, null);
    }
    if (rename_rc == rename_collision) {
        publication_attempted = false;
        return error.Conflict;
    }
    if (rename_rc < 0) {
        if (ctx) |c| if (lib.mapStatus(rename_rc, c) == error.Conflict) return error.Conflict;
        return error.DirectoryRestoreIncomplete;
    }
    verifyPublishedTree(arena, &ctx, cp, nodes.items, buf) catch return error.DirectoryRestoreIncomplete;
    progress.bytes_done.store(entry.metadata.size, .monotonic);
    progress.files_total.store(@intCast(progress.files_done.load(.monotonic)), .monotonic);
    entry.close(io);
    entry_open = false;
    trash_store.purgeEntry(scope, io, id) catch return error.DirectoryRestoreIncomplete;
}

fn verifyPublishedTree(arena: std.mem.Allocator, ctx: *?*lib.Context, cp: []const u8, nodes: []StagedNode, buf: []u8) Error!void {
    try verifyStagedNode(ctx.*.?, nodes[0].fh.?, nodes[0], buf);
    for (nodes[1..]) |*node| {
        const path = try joinRel(arena, cp, node.relative);
        const z = try lib.dupZ(arena, path);
        var fh: ?*lib.Fh = null;
        if (lib.smbwebclient_capture_open(ctx, z.ptr, &fh, @intFromBool(node.is_dir), 0) < 0 or fh == null) return error.Unavailable;
        node.fh = fh;
        try verifyStagedNode(ctx.*.?, fh.?, node.*, buf);
    }
    try verifyTreeEntries(ctx, nodes);
}

fn verifyTreeEntries(ctx: *?*lib.Context, nodes: []const StagedNode) Error!void {
    var count: usize = 0;
    for (nodes) |node| {
        if (!node.is_dir) continue;
        var restart = true;
        while (true) {
            var entry: lib.CaptureDirent = undefined;
            const rc = lib.smbwebclient_capture_next(ctx, node.fh.?, &entry, @intFromBool(restart));
            restart = false;
            if (rc == 1) break;
            if (rc == 2) return error.InvalidRemoteName;
            if (rc != 0) return error.Unavailable;
            const name = std.mem.sliceTo(&entry.name, 0);
            if (std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) continue;
            if ((entry.attributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0) return error.Conflict;
            count += 1;
            if (count >= nodes.len) return error.Conflict;
        }
    }
    if (count + 1 != nodes.len) return error.Conflict;
}

fn parentDir(cp: []const u8) []const u8 {
    if (std.mem.lastIndexOfScalar(u8, cp, '\\')) |idx| return cp[0..idx];
    return "";
}

fn copyStagingPath(allocator: std.mem.Allocator, final_cp: []const u8, nonce: [16]u8) Error![]u8 {
    const hex = std.fmt.bytesToHex(nonce, .lower);
    const name = try std.fmt.allocPrint(allocator, "{s}{s}", .{ copy_temp_prefix, hex[0..] });
    defer allocator.free(name);
    return joinRel(allocator, parentDir(final_cp), name);
}

fn copyFileContent(
    arena: std.mem.Allocator,
    src: *lib.Context,
    dst: *lib.Context,
    node: *StagedNode,
    src_cp: []const u8,
    buf: []u8,
    progress: *Progress,
    cancel: *const std.atomic.Value(bool),
) Error!void {
    try checkCancel(cancel);
    const src_z = try lib.dupZ(arena, src_cp);
    var sst: lib.Stat64 = undefined;
    const src_stat_rc = lib.smb2_stat(src, src_z.ptr, &sst);
    if (src_stat_rc < 0) return lib.mapStatus(src_stat_rc, src);
    const sst_info = infoFromStat(sst);
    if (sst_info.reparse or sst_info.is_dir) return error.InvalidPath;
    // Snapshot size+mtime+ctime at start: any change (growth, shrink or
    // touch) is detected by re-fstat after the loop and fails before publish.
    const size = sst_info.size;
    if (size > std.math.maxInt(i64)) return error.Unavailable;

    const src_fh = lib.smb2_open(src, src_z.ptr, lib.O_RDONLY) orelse return lib.mapStatus(0, src);
    defer _ = lib.smb2_close(src, src_fh);

    var offset: u64 = 0;
    var hash = std.crypto.hash.sha2.Sha256.init(.{});
    const hash_contents = node.relative.len != 0; // Directory children are reopened after publication.
    const wchunk = lib.writeChunkSize(dst);
    while (offset < size) {
        try checkCancel(cancel);
        const remaining = size - offset;
        const want: usize = if (remaining < buf.len) @intCast(remaining) else buf.len;
        const n = try lib.preadBounded(src, src_fh, buf[0..want], offset);
        if (n == 0) return error.Unavailable; // source shrank below snapshot
        if (hash_contents) hash.update(buf[0..n]);
        const end_off = try lib.pwriteAll(dst, node.fh.?, buf[0..n], offset, wchunk);
        if (end_off != offset + n) return error.Unavailable;
        offset += @intCast(n);
        _ = progress.bytes_done.fetchAdd(@intCast(n), .monotonic);
    }

    var cur: lib.Stat64 = undefined;
    const cur_rc = lib.smb2_fstat(src, src_fh, &cur);
    if (cur_rc < 0) return lib.mapStatus(cur_rc, src);
    if (!sameSnapshot(sst, cur)) return error.Unavailable;

    var tst: lib.Stat64 = undefined;
    if (lib.smb2_fsync(dst, node.fh.?) < 0 or lib.smb2_fstat(dst, node.fh.?, &tst) < 0 or
        tst.smb2_type == lib.SMB2_TYPE_DIRECTORY or tst.smb2_size != size) return error.Unavailable;
    node.size = size;
    if (hash_contents) node.digest = hash.finalResult();
    try checkCancel(cancel);
    _ = progress.files_done.fetchAdd(1, .monotonic);
}

const PlanKind = enum { dir, file };
const PlanNode = struct {
    kind: PlanKind,
    src: []const u8,
    dst: []const u8,
};

const TreeWalk = struct {
    arena: std.mem.Allocator,
    src: *?*lib.Context,
    dst: *lib.Conn,
    plan: *std.ArrayList(PlanNode),
    progress: *Progress,
    cancel: *const std.atomic.Value(bool),
    total_files: i64 = 0,
    total_bytes: i64 = 0,
    budget: DirectoryBudget = .{ .entries = MAX_DIRECTORY_NODES - 1 },

    fn walk(self: *TreeWalk, src_cp: []const u8, dst_cp: []const u8, depth: u32) Error!void {
        if (depth > PURGE_MAX_DEPTH) return error.Unavailable;
        try checkCancel(self.cancel);
        const info = try statOnCtx(self.src.*.?, self.arena, src_cp);
        if (info.reparse) {
            _ = self.progress.files_skipped.fetchAdd(1, .monotonic);
            return;
        }

        // Destination mirror must not exist; checked in walk before any write.
        if (statOnCtx(self.dst.ctx, self.arena, dst_cp)) |_| {
            return error.Conflict;
        } else |err| {
            if (err != error.NotFound) return err;
        }
        if (self.plan.items.len >= MAX_DIRECTORY_NODES) return error.DirectoryTooLarge;

        if (info.is_dir) {
            try self.plan.append(self.arena, .{ .kind = .dir, .src = src_cp, .dst = dst_cp });
            const children = readDirectory(self.src, self.arena, src_cp, &self.budget, self.cancel, self.progress) catch |err|
                return if (err == error.DirectoryListingTooLarge) error.DirectoryTooLarge else err;
            for (children) |child| {
                try checkCancel(self.cancel);
                const name = child.name;
                if (!validNewName(name)) return error.InvalidPath;
                const child_src = try joinRel(self.arena, src_cp, name);
                const child_dst = try joinRel(self.arena, dst_cp, name);
                try self.walk(child_src, child_dst, depth + 1);
            }
        } else {
            if (info.size > std.math.maxInt(i64)) return error.Unavailable;
            const fsz: i64 = @intCast(info.size);
            self.total_bytes = std.math.add(i64, self.total_bytes, fsz) catch return error.Unavailable;
            self.total_files = std.math.add(i64, self.total_files, 1) catch return error.Unavailable;
            try self.plan.append(self.arena, .{ .kind = .file, .src = src_cp, .dst = dst_cp });
        }
    }
};

/// Canonical paths within the same share. The worker also compares identities
/// to reject aliases that do not have the same spelling.
pub fn copyIntoSelf(from_cp: []const u8, to_cp: []const u8) bool {
    return from_cp.len == 0 or std.ascii.eqlIgnoreCase(from_cp, to_cp) or
        (to_cp.len > from_cp.len and to_cp[from_cp.len] == '\\' and
            std.ascii.eqlIgnoreCase(from_cp, to_cp[0..from_cp.len]));
}

fn checkCopyAncestors(ctx: *lib.Context, arena: std.mem.Allocator, source: PathInfo, same_share: bool, to_cp: []const u8) Error!void {
    if (source.inode == 0) return error.CopyIdentityUnavailable;
    var parent = parentDir(to_cp);
    while (true) {
        const info = try statOnCtx(ctx, arena, parent);
        if (!info.is_dir or info.reparse) return error.InvalidPath;
        if (info.inode == 0) return error.CopyIdentityUnavailable;
        // File indices are volume-scoped. Birth time distinguishes most
        // cross-volume collisions; ambiguous matches are rejected safely.
        if (info.inode == source.inode and (same_share or source.birth[0] == 0 or info.birth[0] == 0 or
            std.mem.eql(u64, &source.birth, &info.birth))) return error.InvalidPath;
        if (parent.len == 0) return;
        parent = parentDir(parent);
    }
}

/// Verified copy engine used by server jobs. Exactly two contexts for the
/// whole job; plan arena lives until this returns (before terminal transition).
pub fn copyJob(
    backing: std.mem.Allocator,
    creds: Creds,
    from_share: []const u8,
    from_path_cp: []const u8,
    to_share: []const u8,
    to_path_cp: []const u8,
    nonce: [16]u8,
    progress: *Progress,
    cancel: *const std.atomic.Value(bool),
) Error!void {
    if (!validShareName(from_share) or !validShareName(to_share)) return error.InvalidPath;
    if (to_path_cp.len == 0) return error.InvalidPath;
    if (!validNewName(lastSegment(to_path_cp))) return error.InvalidPath;
    if (isTrashRoot(from_path_cp) or isTrashRoot(to_path_cp)) return error.InvalidPath;

    var arena_state = std.heap.ArenaAllocator.init(backing);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    try checkCancel(cancel);
    const src_conn = try lib.openShare(arena, creds, from_share);
    var src_ctx: ?*lib.Context = src_conn.ctx;
    defer closeContext(src_ctx);
    var dst_conn = try lib.openShare(arena, creds, to_share);
    var dst_ctx: ?*lib.Context = dst_conn.ctx;
    defer closeContext(dst_ctx);

    const buf = try arena.alloc(u8, lib.MAX_WRITE_CHUNK);
    const top = try statOnCtx(src_ctx.?, arena, from_path_cp);
    if (top.reparse) return error.InvalidPath;
    const same_share = std.ascii.eqlIgnoreCase(from_share, to_share);
    if (top.is_dir) {
        if (same_share and copyIntoSelf(from_path_cp, to_path_cp)) return error.InvalidPath;
        try checkCopyAncestors(dst_ctx.?, arena, top, same_share, to_path_cp);
    }
    var nodes: std.ArrayList(StagedNode) = .empty;
    var publication_attempted = false;
    defer closeStagedNodes(&dst_ctx, nodes.items, !publication_attempted);

    const stage = try copyStagingPath(arena, to_path_cp, nonce);
    const final_z = try lib.dupZ(arena, to_path_cp);
    if (top.is_dir) {
        var plan: std.ArrayList(PlanNode) = .empty;
        var walker = TreeWalk{
            .arena = arena,
            .src = &src_ctx,
            .dst = &dst_conn,
            .plan = &plan,
            .progress = progress,
            .cancel = cancel,
        };
        try walker.walk(from_path_cp, stage, 0);
        if (plan.items.len == 0 or plan.items[0].kind != .dir) return error.InvalidPath;
        progress.bytes_total.store(walker.total_bytes, .monotonic);
        progress.files_total.store(walker.total_files, .monotonic);
        for (plan.items) |node| {
            try checkCancel(cancel);
            const relative = if (node.dst.len == stage.len) "" else node.dst[stage.len + 1 ..];
            const staged = try createStagedNode(&dst_ctx, arena, &nodes, node.dst, relative, node.kind == .dir);
            if (node.kind == .file)
                try copyFileContent(arena, src_ctx.?, dst_ctx.?, staged, node.src, buf, progress, cancel);
        }
        try checkCancel(cancel);
        try verifyTreeEntries(&dst_ctx, nodes.items);
        try requireAbsent(dst_ctx.?, final_z);
        // Recheck before closing children, while owned staging can be removed.
        try checkCopyAncestors(dst_ctx.?, arena, top, same_share, to_path_cp);
        try closeStagedChildren(dst_ctx.?, nodes.items);
    } else {
        if (top.size > std.math.maxInt(i64)) return error.Unavailable;
        progress.bytes_total.store(@intCast(top.size), .monotonic);
        progress.files_total.store(1, .monotonic);
        const node = try createStagedNode(&dst_ctx, arena, &nodes, stage, "", false);
        try copyFileContent(arena, src_ctx.?, dst_ctx.?, node, from_path_cp, buf, progress, cancel);
    }
    try checkCancel(cancel);
    publication_attempted = true;
    const rc = lib.smbwebclient_restore_rename(&dst_ctx, nodes.items[0].fh.?, final_z.ptr, null);
    if (rc == rename_collision) {
        publication_attempted = false;
        return error.Conflict;
    }
    if (rc < 0) {
        if (dst_ctx) |c| if (lib.mapStatus(rc, c) == error.Conflict) return error.Conflict;
        return error.CopyPublicationIncomplete;
    }
    if (top.is_dir) {
        verifyPublishedTree(arena, &dst_ctx, to_path_cp, nodes.items, buf) catch return error.CopyPublicationIncomplete;
    } else {
        // The single file retains its write/delete-excluding handle through rename.
        const node = nodes.items[0];
        verifyRemote(dst_ctx.?, node.fh.?, node.size, node.inode, false, null, buf) catch return error.CopyPublicationIncomplete;
    }
    const crc = lib.smb2_close(dst_ctx.?, nodes.items[0].fh.?);
    nodes.items[0].fh = null;
    if (crc < 0) return error.CopyPublicationIncomplete;
}

test "copy destination rejects same directory and descendants, not siblings" {
    try std.testing.expect(copyIntoSelf("", "new"));
    try std.testing.expect(copyIntoSelf("Docs", "DOCS"));
    try std.testing.expect(copyIntoSelf("Docs", "docs\\nested\\copy"));
    try std.testing.expect(!copyIntoSelf("Docs", "Docs-old\\copy"));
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

test "paths reject invalid UTF-8 without changing valid replacement characters" {
    const alloc = std.testing.allocator;
    try std.testing.expectError(error.InvalidPath, canonicalizePath(alloc, "ok\xff"));
    const path = try canonicalizePath(alloc, "ok\u{FFFD}");
    defer alloc.free(path);
    try std.testing.expectEqualStrings("ok\u{FFFD}", path);
}

test "directory budget rejects before accumulating more names" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var budget: DirectoryBudget = .{ .entries = 2, .names = 3 };
    var reader: DirectoryReader = .{ .allocator = arena.allocator(), .budget = &budget };
    try reader.append("ab", 0, 0, 0, 0);
    try std.testing.expectError(error.DirectoryListingTooLarge, reader.append("cd", 0, 0, 0, 0));
    try reader.append("c", 0, 0, 0, 0);
    try std.testing.expectError(error.DirectoryListingTooLarge, reader.append("d", 0, 0, 0, 0));
    try std.testing.expectEqual(@as(usize, 2), reader.entries.items.len);
}

test "wire names reject malformed UTF-16 and preserve legitimate Unicode" {
    try std.testing.expect(lib.smbwebclient_valid_utf16_name(&.{ 0x3d, 0xd8, 0x00, 0xde, 0xfd, 0xff }, 6) != 0);
    for ([_][]const u8{ &.{0x61}, &.{ 0x00, 0x00 }, &.{ 0x00, 0xd8 }, &.{ 0x00, 0xdc }, &.{ 0x00, 0xd8, 0x61, 0x00 } }) |name| {
        try std.testing.expect(lib.smbwebclient_valid_utf16_name(name.ptr, name.len) == 0);
    }
}

test "validatePublicPath: rejects reserved root segment case-insensitively" {
    const alloc = std.testing.allocator;
    try std.testing.expectError(error.InvalidPath, validatePublicPath(alloc, ".smbwebclient-trash"));
    try std.testing.expectError(error.InvalidPath, validatePublicPath(alloc, ".SMBWEBCLIENT-TRASH/x.json"));
    try std.testing.expectError(error.InvalidPath, validatePublicPath(alloc, "/.SmbWebClient-Trash\\x"));
    // Nested segment is not the reserved ROOT segment.
    const nested = try validatePublicPath(alloc, "dir/.smbwebclient-trash");
    defer alloc.free(nested);
    try std.testing.expectEqualStrings("dir\\.smbwebclient-trash", nested);
}

test "validNewName and temp pattern" {
    try std.testing.expect(validNewName("hola.txt"));
    try std.testing.expect(validNewName("caf\xc3\xa9"));
    try std.testing.expect(!validNewName(""));
    try std.testing.expect(!validNewName("."));
    try std.testing.expect(!validNewName(".."));
    try std.testing.expect(!validNewName("a/b"));
    try std.testing.expect(!validNewName("a\\b"));
    try std.testing.expect(!validNewName("trail."));
    try std.testing.expect(!validNewName("trail "));
    try std.testing.expect(!validNewName("bad|name"));
    try std.testing.expect(!validNewName(".smbwebclient-trash"));
    try std.testing.expect(!validNewName(".smbwebclient-trash"));
    try std.testing.expect(!validNewName(".smbwebclient-tmp-0123456789abcdef"));
    try std.testing.expect(!validNewName(".smbwebclient-tmp-short"));
}

test "validTrashId" {
    try std.testing.expect(validTrashId("x-file.txt-0123456789abcdef0123456789abcdef"));
    try std.testing.expect(!validTrashId("../x-file.txt-0123456789abcdef0123456789abcdef"));
    try std.testing.expect(!validTrashId("x-file.txt-0123456789ABCDEF0123456789abcdef"));
}

test "isCopyTempName: prefix case-insensitive, 32 lowercase hex" {
    try std.testing.expect(isCopyTempName(".smbwebclient-copy-0123456789abcdef0123456789abcdef"));
    try std.testing.expect(isCopyTempName(".SMBWEBCLIENT-COPY-0123456789abcdef0123456789abcdef"));
    try std.testing.expect(!isCopyTempName(".smbwebclient-copy-0123456789ABCDEF0123456789abcdef"));
    try std.testing.expect(!isCopyTempName(".smbwebclient-copy-short"));
    try std.testing.expect(!isCopyTempName(".smbwebclient-copy-0123456789abcdef0123456789abcdef0"));
    try std.testing.expect(!isCopyTempName(".smbwebclient-tmp-0123456789abcdef"));
    try std.testing.expect(!isCopyTempName("copy-0123456789abcdef0123456789abcdef"));
}

/// A broken/hostile server can report mtime with the high bit set; casting
/// that to i64 would panic and abort the whole process. Clamp to 0 instead.
fn saturateMtime(v: u64) i64 {
    return if (v > std.math.maxInt(i64)) 0 else @intCast(v);
}

test "saturateMtime clamps hostile values instead of panicking" {
    try std.testing.expectEqual(@as(i64, 0), saturateMtime(0));
    try std.testing.expectEqual(@as(i64, 1_700_000_000), saturateMtime(1_700_000_000));
    try std.testing.expectEqual(std.math.maxInt(i64), saturateMtime(std.math.maxInt(i64)));
    try std.testing.expectEqual(@as(i64, 0), saturateMtime(@as(u64, std.math.maxInt(i64)) + 1));
    try std.testing.expectEqual(@as(i64, 0), saturateMtime(std.math.maxInt(u64)));
}

test "validNewName rejects copy staging prefix and accepts legitimate names" {
    try std.testing.expect(!validNewName(".smbwebclient-copy-0123456789abcdef0123456789abcdef"));
    try std.testing.expect(!validNewName(".SMBWEBCLIENT-COPY-0123456789abcdef0123456789abcdef"));
    try std.testing.expect(!validNewName(".smbwebclient-copy-anything"));
    try std.testing.expect(validNewName(".smbwebclient-copy"));
    try std.testing.expect(validNewName(".smbwebclient-copyx"));
    try std.testing.expect(validNewName("copy-file.txt"));
    try std.testing.expect(!validNewName(".smbwebclient-copy-0123456789abcdef0123456789abcdef.txt"));
    try std.testing.expect(validNewName("my.smbwebclient-copy-x"));
}

test "copyStagingPath: sibling name derived from nonce" {
    const alloc = std.testing.allocator;
    const nonce: [16]u8 = .{ 0x01, 0x23, 0x45, 0x67, 0x89, 0xab, 0xcd, 0xef, 0x01, 0x23, 0x45, 0x67, 0x89, 0xab, 0xcd, 0xef };
    const staging = try copyStagingPath(alloc, "dir\\sub\\final", nonce);
    defer alloc.free(staging);
    try std.testing.expectEqualStrings("dir\\sub\\.smbwebclient-copy-0123456789abcdef0123456789abcdef", staging);
    try std.testing.expect(isCopyTempName(lastSegment(staging)));
}

test "Windows libsmb2 uses the system RNG" {
    if (builtin.os.tag != .windows) return error.SkipZigTest;
    var bytes: [32]u8 = undefined;
    // libsmb2 returns -1 when it takes the weak fallback path.
    try std.testing.expectEqual(@as(c_int, 0), lib.smb2_random_bytes(&bytes, bytes.len));
}
