//! Loopback HTTP server: embedded web UI + JSON API + file download.
//! Thread-per-connection (cap 16), one request per connection
//! (Connection: close + Content-Length always).

const std = @import("std");
const builtin = @import("builtin");
const smb = @import("smb.zig");
const web = @import("web_assets.zig");

const max_connection_threads: u32 = 16;
const idle_timeout_ms: i32 = 5 * 60 * 1000;
const max_json_body_bytes: usize = 32 * 1024;
const max_upload_bytes: u64 = 536870912; // 512 MiB
const session_ttl_ms: i64 = 12 * 60 * 60 * 1000;
const max_sessions: usize = 64;
const download_chunk_bytes: usize = 1024 * 1024;

const ConnectionSlots = struct {
    active: std.atomic.Value(u32) = .init(0),
    max: u32,

    fn init(max: u32) ConnectionSlots {
        return .{ .max = max };
    }

    fn tryAcquire(self: *ConnectionSlots) bool {
        const prev = self.active.fetchAdd(1, .acq_rel);
        if (prev >= self.max) {
            _ = self.active.fetchSub(1, .acq_rel);
            return false;
        }
        return true;
    }

    fn release(self: *ConnectionSlots) void {
        const prev = self.active.fetchSub(1, .acq_rel);
        std.debug.assert(prev > 0);
    }
};

const Creds = struct {
    server: []u8,
    domain: []u8,
    user: []u8,
    password: []u8,
};

const Session = struct {
    creds: Creds,
    expires_ms: i64,
};

const SessionStore = struct {
    map: std.AutoHashMapUnmanaged([32]u8, Session) = .empty,
    mu: std.Io.Mutex = .init,

    fn freeStoredCreds(creds: *Creds) void {
        zeroize(creds.password);
        std.heap.page_allocator.free(creds.server);
        std.heap.page_allocator.free(creds.domain);
        std.heap.page_allocator.free(creds.user);
        std.heap.page_allocator.free(creds.password);
    }

    fn freeRemoved(removed: *[max_sessions]Session, rn: usize) void {
        for (removed[0..rn]) |*s| freeStoredCreds(&s.creds);
    }

    fn purgeLocked(self: *SessionStore, now_ms: i64, removed: *[max_sessions]Session, rn: *usize) void {
        var keys: [max_sessions][32]u8 = undefined;
        var kn: usize = 0;
        var it = self.map.iterator();
        while (it.next()) |e| {
            if (e.value_ptr.expires_ms <= now_ms and kn < max_sessions) {
                keys[kn] = e.key_ptr.*;
                kn += 1;
            }
        }
        for (keys[0..kn]) |k| {
            if (self.map.fetchRemove(k)) |kv| {
                if (rn.* < max_sessions) {
                    removed[rn.*] = kv.value;
                    rn.* += 1;
                } else {
                    var s = kv.value;
                    freeStoredCreds(&s.creds);
                }
            }
        }
    }

    fn copy(self: *SessionStore, io: std.Io, token: [32]u8, allocator: std.mem.Allocator, now_ms: i64) !?Creds {
        var removed: [max_sessions]Session = undefined;
        var rn: usize = 0;
        var result: ?Creds = null;
        var oom = false;
        {
            self.mu.lockUncancelable(io);
            defer self.mu.unlock(io);
            self.purgeLocked(now_ms, &removed, &rn);
            if (self.map.get(token)) |sess| {
                if (dupCreds(allocator, sess.creds)) |c| {
                    result = c;
                } else |_| {
                    oom = true;
                }
            }
        }
        freeRemoved(&removed, rn);
        if (oom) return error.OutOfMemory;
        return result;
    }

    /// Takes ownership of `creds`; frees it when not stored.
    fn insert(self: *SessionStore, io: std.Io, token: [32]u8, creds: Creds, now_ms: i64) bool {
        var removed: [max_sessions]Session = undefined;
        var rn: usize = 0;
        var stored = false;
        {
            self.mu.lockUncancelable(io);
            defer self.mu.unlock(io);
            self.purgeLocked(now_ms, &removed, &rn);
            if (self.map.count() < max_sessions) {
                if (self.map.put(std.heap.page_allocator, token, .{
                    .creds = creds,
                    .expires_ms = now_ms + session_ttl_ms,
                })) |_| {
                    stored = true;
                } else |_| {}
            }
        }
        freeRemoved(&removed, rn);
        if (!stored) {
            var c = creds;
            freeStoredCreds(&c);
        }
        return stored;
    }

    fn remove(self: *SessionStore, io: std.Io, token: [32]u8, now_ms: i64) bool {
        var removed: [max_sessions]Session = undefined;
        var rn: usize = 0;
        var found: ?Session = null;
        {
            self.mu.lockUncancelable(io);
            defer self.mu.unlock(io);
            self.purgeLocked(now_ms, &removed, &rn);
            if (self.map.fetchRemove(token)) |kv| found = kv.value;
        }
        freeRemoved(&removed, rn);
        if (found) |s| {
            var sess = s;
            freeStoredCreds(&sess.creds);
            return true;
        }
        return false;
    }
};

var sessions: SessionStore = .{};
// Single mutex serializing delete/restore/purge handlers (frozen pass 2).
var trash_mu: std.Io.Mutex = .init;

fn zeroize(s: []u8) void {
    for (s) |*b| {
        const vp: *volatile u8 = @volatileCast(b);
        vp.* = 0;
    }
}

fn dupCreds(allocator: std.mem.Allocator, src: anytype) !Creds {
    const server = try allocator.dupe(u8, src.server);
    errdefer allocator.free(server);
    const domain = try allocator.dupe(u8, src.domain);
    errdefer allocator.free(domain);
    const user = try allocator.dupe(u8, src.user);
    errdefer allocator.free(user);
    const password = try allocator.dupe(u8, src.password);
    return .{ .server = server, .domain = domain, .user = user, .password = password };
}

fn toSmb(c: *const Creds) smb.Creds {
    return .{ .server = c.server, .domain = c.domain, .user = c.user, .password = c.password };
}

fn nowMs(io: std.Io) i64 {
    return std.Io.Clock.real.now(io).toMilliseconds();
}

pub fn serve(port: u16) !void {
    const io = std.Io.Threaded.global_single_threaded.io();
    var addr = std.Io.net.IpAddress{ .ip4 = std.Io.net.Ip4Address.loopback(port) };
    var server = try addr.listen(io, .{ .kernel_backlog = 16 });
    defer server.deinit(io);
    const listen_port = server.socket.address.getPort();
    var slots = ConnectionSlots.init(max_connection_threads);
    while (true) {
        const stream = server.accept(io) catch continue;
        if (!slots.tryAcquire()) {
            stream.close(io);
            continue;
        }
        const t = std.Thread.spawn(.{}, handleConnectionThread, .{ io, stream, listen_port, &slots }) catch {
            slots.release();
            stream.close(io);
            continue;
        };
        t.detach();
    }
}

fn handleConnectionThread(
    io: std.Io,
    stream: std.Io.net.Stream,
    listen_port: u16,
    slots: *ConnectionSlots,
) void {
    defer slots.release();
    handleConnection(io, stream, listen_port) catch {};
}

fn handleConnection(io: std.Io, stream: std.Io.net.Stream, listen_port: u16) !void {
    defer stream.close(io);
    var in_buf: [65536]u8 = undefined;
    var out_buf: [65536]u8 = undefined;
    var connection_reader = stream.reader(io, &in_buf);
    var connection_writer = stream.writer(io, &out_buf);
    var srv = std.http.Server.init(&connection_reader.interface, &connection_writer.interface);

    if (!waitReadable(&connection_reader.interface, stream.socket.handle, idle_timeout_ms)) return;
    var req = try srv.receiveHead();

    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    try route(&req, io, arena.allocator(), listen_port);
}

fn route(
    req: *std.http.Server.Request,
    io: std.Io,
    alloc: std.mem.Allocator,
    listen_port: u16,
) !void {
    const method = req.head.method;
    const target = req.head.target;
    const qmark = std.mem.indexOfScalar(u8, target, '?');
    const path = if (qmark) |i| target[0..i] else target;
    const query = if (qmark) |i| target[i + 1 ..] else "";

    if (std.mem.startsWith(u8, path, "/api/") or std.mem.eql(u8, path, "/api")) {
        if (!isAllowedHost(requestHeader(req, "host"), listen_port) or
            !isAllowedOrigin(requestHeader(req, "origin"), listen_port))
        {
            return respondError(req, alloc, .forbidden, "forbidden");
        }
        if (std.mem.eql(u8, path, "/api/login")) return handleLogin(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/list")) return handleList(req, io, alloc, query);
        if (std.mem.eql(u8, path, "/api/download")) return handleDownload(req, io, alloc, query);
        if (std.mem.eql(u8, path, "/api/logout")) return handleLogout(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/upload")) return handleUpload(req, io, alloc, query);
        if (std.mem.eql(u8, path, "/api/mkdir")) return handleMkdir(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/rename")) return handleRename(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/delete")) return handleDelete(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/trash")) return handleTrashList(req, io, alloc, query);
        if (std.mem.eql(u8, path, "/api/trash/restore")) return handleTrashRestore(req, io, alloc);
        if (std.mem.eql(u8, path, "/api/trash/purge")) return handleTrashPurge(req, io, alloc);
        return respondError(req, alloc, .not_found, "not found");
    }

    if (method == .GET or method == .HEAD) {
        if (web.get(path)) |asset| {
            const headers = [_]std.http.Header{.{ .name = "content-type", .value = asset.content_type }};
            try req.respond(asset.content, .{ .status = .ok, .keep_alive = false, .extra_headers = &headers });
            return;
        }
    }
    try req.respond("not found", .{
        .status = .not_found,
        .keep_alive = false,
        .extra_headers = &.{.{ .name = "content-type", .value = "text/plain; charset=utf-8" }},
    });
}

const ErrBody = struct { @"error": []const u8 };
const json_headers = [_]std.http.Header{.{ .name = "content-type", .value = "application/json" }};

fn stringify(alloc: std.mem.Allocator, value: anytype) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(alloc);
    errdefer out.deinit();
    try out.writer.print("{f}", .{std.json.fmt(value, .{})});
    return out.toOwnedSlice();
}

fn respondJson(req: *std.http.Server.Request, alloc: std.mem.Allocator, status: std.http.Status, value: anytype) !void {
    const body = try stringify(alloc, value);
    try req.respond(body, .{ .status = status, .keep_alive = false, .extra_headers = &json_headers });
}

fn respondError(req: *std.http.Server.Request, alloc: std.mem.Allocator, status: std.http.Status, msg: []const u8) !void {
    return respondJson(req, alloc, status, ErrBody{ .@"error" = msg });
}

fn respondSmbError(req: *std.http.Server.Request, alloc: std.mem.Allocator, err: smb.Error) !void {
    switch (err) {
        error.InvalidPath => return respondError(req, alloc, .bad_request, "bad request"),
        error.LogonFailed => return respondError(req, alloc, .unauthorized, "unauthorized"),
        error.AccessDenied => return respondError(req, alloc, .forbidden, "forbidden"),
        error.NotFound => return respondError(req, alloc, .not_found, "not found"),
        error.Conflict => return respondError(req, alloc, .conflict, "conflict"),
        error.OutOfMemory, error.Unavailable => return respondError(req, alloc, .bad_gateway, "bad gateway"),
    }
}

fn requestHeader(req: *const std.http.Server.Request, name: []const u8) ?[]const u8 {
    var it = req.iterateHeaders();
    while (it.next()) |h| {
        if (std.ascii.eqlIgnoreCase(h.name, name)) return h.value;
    }
    return null;
}

fn isLocalHostName(host: []const u8) bool {
    if (std.ascii.eqlIgnoreCase(host, "localhost")) return true;
    if (std.mem.eql(u8, host, "127.0.0.1")) return true;
    if (std.mem.eql(u8, host, "[::1]")) return true;
    if (std.mem.eql(u8, host, "::1")) return true;
    return false;
}

fn defaultOriginPort(scheme: []const u8) ?u16 {
    if (std.ascii.eqlIgnoreCase(scheme, "http")) return 80;
    if (std.ascii.eqlIgnoreCase(scheme, "https")) return 443;
    return null;
}

fn isAllowedOrigin(origin_header: ?[]const u8, listen_port: u16) bool {
    const origin = origin_header orelse return true;
    if (std.mem.eql(u8, origin, "null")) return false;
    const uri = std.Uri.parse(origin) catch return false;
    if (!std.ascii.eqlIgnoreCase(uri.scheme, "http") and !std.ascii.eqlIgnoreCase(uri.scheme, "https")) return false;
    const host_component = uri.host orelse return false;
    var host_buf: [std.Io.net.HostName.max_len]u8 = undefined;
    const host = host_component.toRaw(&host_buf) catch return false;
    if (!isLocalHostName(host)) return false;
    const origin_port = uri.port orelse defaultOriginPort(uri.scheme) orelse return false;
    return origin_port == listen_port;
}

fn isAllowedHost(host_header: ?[]const u8, listen_port: u16) bool {
    const raw = host_header orelse return false;
    const h = std.mem.trim(u8, raw, " \t");
    if (h.len == 0) return false;
    var host_part: []const u8 = h;
    var port_part: ?[]const u8 = null;
    if (h[0] == '[') {
        const close = std.mem.indexOfScalar(u8, h, ']') orelse return false;
        host_part = h[0 .. close + 1];
        const rest = h[close + 1 ..];
        if (rest.len > 0) {
            if (rest[0] != ':') return false;
            port_part = rest[1..];
        }
    } else if (std.mem.lastIndexOfScalar(u8, h, ':')) |idx| {
        host_part = h[0..idx];
        port_part = h[idx + 1 ..];
    }
    if (!isLocalHostName(host_part)) return false;
    if (port_part) |p| {
        if (p.len == 0) return false;
        const port = std.fmt.parseInt(u16, p, 10) catch return false;
        return port == listen_port;
    }
    return listen_port == 80;
}

/// Idle first-byte timeout (same poll gate as damas server.zig).
fn waitReadable(reader: *const std.Io.Reader, fd: std.posix.fd_t, timeout_ms: i32) bool {
    if (reader.end > reader.seek) return true;
    if (builtin.target.os.tag == .windows) return true;
    var fds = [_]std.posix.pollfd{.{ .fd = fd, .events = std.posix.POLL.IN, .revents = 0 }};
    const n = std.posix.poll(&fds, timeout_ms) catch return true;
    return n > 0;
}

fn jsonContentType(req: *const std.http.Server.Request) bool {
    const ct = requestHeader(req, "content-type") orelse return false;
    const semi = std.mem.indexOfScalar(u8, ct, ';') orelse ct.len;
    const media = std.mem.trim(u8, ct[0..semi], " \t");
    return std.ascii.eqlIgnoreCase(media, "application/json");
}

const BodyRead = union(enum) {
    body: []u8,
    too_large: void,
    bad: void,
    oom: void,
};

fn readBodyChecked(req: *std.http.Server.Request, alloc: std.mem.Allocator) BodyRead {
    if (req.head.content_length) |len| {
        if (len > max_json_body_bytes) return .too_large;
    }
    var tmp: [4096]u8 = undefined;
    const reader = req.readerExpectContinue(&tmp) catch return .bad;
    const body = reader.allocRemaining(alloc, .limited(max_json_body_bytes)) catch |err| switch (err) {
        error.StreamTooLong => return .too_large,
        error.OutOfMemory => return .oom,
        else => return .bad,
    };
    return .{ .body = body };
}

fn bearerToken(req: *const std.http.Server.Request, out: *[32]u8) bool {
    const auth = requestHeader(req, "authorization") orelse return false;
    if (auth.len < 7) return false;
    if (!std.ascii.eqlIgnoreCase(auth[0..6], "bearer")) return false;
    if (auth[6] != ' ') return false;
    const hex = std.mem.trim(u8, auth[7..], " \t");
    if (hex.len != 64) return false;
    _ = std.fmt.hexToBytes(out, hex) catch return false;
    return true;
}

fn hasControl(s: []const u8) bool {
    for (s) |c| if (c < 0x20 or c == 0x7f) return true;
    return false;
}

fn handleLogin(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const body = switch (readBodyChecked(req, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };

    const LoginReq = struct {
        server: []const u8,
        domain: []const u8 = "",
        user: []const u8,
        password: []const u8,
    };
    var parsed = std.json.parseFromSlice(LoginReq, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();
    const body_req = parsed.value;
    defer if (body_req.password.len > 0) zeroize(@constCast(body_req.password));

    if (body_req.server.len == 0 or body_req.server.len > 1024 or hasControl(body_req.server) or
        std.mem.indexOfScalar(u8, body_req.user, 0) != null or
        std.mem.indexOfScalar(u8, body_req.domain, 0) != null or
        std.mem.indexOfScalar(u8, body_req.password, 0) != null)
        return respondError(req, alloc, .bad_request, "bad request");

    const smb_creds = smb.Creds{
        .server = body_req.server,
        .domain = body_req.domain,
        .user = body_req.user,
        .password = body_req.password,
    };
    const shares = smb.enumShares(alloc, smb_creds) catch |err| return respondSmbError(req, alloc, err);

    var token: [32]u8 = undefined;
    io.randomSecure(&token) catch return respondError(req, alloc, .bad_gateway, "request failed");
    const token_hex = std.fmt.bytesToHex(token, .lower);

    const stored_creds = dupCreds(std.heap.page_allocator, smb_creds) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    if (!sessions.insert(io, token, stored_creds, nowMs(io)))
        return respondError(req, alloc, .bad_gateway, "too many sessions");

    const LoginResp = struct { token: []const u8, shares: []const smb.Share };
    return respondJson(req, alloc, .ok, LoginResp{ .token = token_hex[0..], .shares = shares });
}

fn handleList(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator, query: []const u8) !void {
    if (req.head.method != .GET) return respondError(req, alloc, .bad_request, "bad request");
    var token: [32]u8 = undefined;
    if (!bearerToken(req, &token)) return respondError(req, alloc, .unauthorized, "unauthorized");
    const creds_opt = sessions.copy(io, token, alloc, nowMs(io)) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    const creds = creds_opt orelse return respondError(req, alloc, .unauthorized, "unauthorized");
    defer if (creds.password.len > 0) zeroize(creds.password);

    const share = (queryParam(alloc, query, "share") catch return respondError(req, alloc, .bad_request, "bad request")) orelse
        return respondError(req, alloc, .bad_request, "bad request");
    const path = (queryParam(alloc, query, "path") catch return respondError(req, alloc, .bad_request, "bad request")) orelse "";
    const entries = smb.list(alloc, toSmb(&creds), share, path) catch |err| return respondSmbError(req, alloc, err);

    const ListResp = struct { entries: []const smb.Entry };
    return respondJson(req, alloc, .ok, ListResp{ .entries = entries });
}

fn handleDownload(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator, query: []const u8) !void {
    if (req.head.method != .GET) return respondError(req, alloc, .bad_request, "bad request");
    var token: [32]u8 = undefined;
    if (!bearerToken(req, &token)) return respondError(req, alloc, .unauthorized, "unauthorized");
    const creds_opt = sessions.copy(io, token, alloc, nowMs(io)) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    const creds = creds_opt orelse return respondError(req, alloc, .unauthorized, "unauthorized");
    defer if (creds.password.len > 0) zeroize(creds.password);

    const share = (queryParam(alloc, query, "share") catch return respondError(req, alloc, .bad_request, "bad request")) orelse
        return respondError(req, alloc, .bad_request, "bad request");
    const path = (queryParam(alloc, query, "path") catch return respondError(req, alloc, .bad_request, "bad request")) orelse
        return respondError(req, alloc, .bad_request, "bad request");

    var file = smb.openDownload(alloc, toSmb(&creds), share, path) catch |err| return respondSmbError(req, alloc, err);
    defer file.close();

    const chunk = alloc.alloc(u8, download_chunk_bytes) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    const disposition = contentDisposition(alloc, path) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    const headers = [_]std.http.Header{
        .{ .name = "content-type", .value = "application/octet-stream" },
        .{ .name = "content-disposition", .value = disposition },
    };
    var wbuf: [32 * 1024]u8 = undefined;
    var bw = try req.respondStreaming(&wbuf, .{
        .content_length = file.size,
        .respond_options = .{ .status = .ok, .keep_alive = false, .extra_headers = &headers },
    });

    var offset: u64 = 0;
    while (offset < file.size) {
        const remaining = file.size - offset;
        const want: usize = if (remaining < chunk.len) @intCast(remaining) else chunk.len;
        const n = file.readAt(chunk[0..want], offset) catch return;
        if (n == 0) return;
        bw.writer.writeAll(chunk[0..n]) catch return;
        offset += @intCast(n);
    }
    bw.end() catch return;
}

fn handleLogout(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    var token: [32]u8 = undefined;
    if (!bearerToken(req, &token)) return respondError(req, alloc, .unauthorized, "unauthorized");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    switch (readBodyChecked(req, alloc)) {
        .body => {},
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    }
    if (!sessions.remove(io, token, nowMs(io))) return respondError(req, alloc, .unauthorized, "unauthorized");
    const OkResp = struct { ok: bool };
    return respondJson(req, alloc, .ok, OkResp{ .ok = true });
}

const AuthResult = union(enum) {
    ok: Creds,
    unauthorized: void,
    server_error: void,
};

fn authRequest(req: *const std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) AuthResult {
    var token: [32]u8 = undefined;
    if (!bearerToken(req, &token)) return .unauthorized;
    const creds_opt = sessions.copy(io, token, alloc, nowMs(io)) catch return .server_error;
    const creds = creds_opt orelse return .unauthorized;
    return .{ .ok = creds };
}

fn formatIsoUtc(alloc: std.mem.Allocator, epoch_secs: i64) ![]u8 {
    const secs: u64 = if (epoch_secs > 0) @intCast(epoch_secs) else 0;
    const es: std.time.epoch.EpochSeconds = .{ .secs = secs };
    const yd = es.getEpochDay().calculateYearDay();
    const md = yd.calculateMonthDay();
    const ds = es.getDaySeconds();
    return std.fmt.allocPrint(alloc, "{d:0>4}-{d:0>2}-{d:0>2}T{d:0>2}:{d:0>2}:{d:0>2}Z", .{
        yd.year,
        md.month.numeric(),
        @as(u32, md.day_index) + 1,
        ds.getHoursIntoDay(),
        ds.getMinutesIntoHour(),
        ds.getSecondsIntoMinute(),
    });
}

fn deletedByField(alloc: std.mem.Allocator, creds: *const Creds) ![]u8 {
    if (creds.domain.len == 0) return smb.sanitizeUtf8(alloc, creds.user) catch error.OutOfMemory;
    const raw = try std.fmt.allocPrint(alloc, "{s}\\{s}", .{ creds.domain, creds.user });
    return smb.sanitizeUtf8(alloc, raw) catch error.OutOfMemory;
}

fn drainBody(req: *std.http.Server.Request) void {
    var tmp: [16 * 1024]u8 = undefined;
    const reader = req.readerExpectContinue(&tmp) catch return;
    _ = reader.discardRemaining() catch {};
}

fn handleUpload(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator, query: []const u8) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    const creds = switch (authRequest(req, io, alloc)) {
        .ok => |c| c,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    defer if (creds.password.len > 0) zeroize(creds.password);

    // Content-Length required and capped before opening SMB.
    const cl = req.head.content_length orelse
        return respondError(req, alloc, .bad_request, "content-length required");
    if (req.head.transfer_encoding != .none)
        return respondError(req, alloc, .bad_request, "bad request");
    if (cl > max_upload_bytes)
        return respondError(req, alloc, .payload_too_large, "payload too large");

    const share = (queryParam(alloc, query, "share") catch return respondError(req, alloc, .bad_request, "bad request")) orelse
        return respondError(req, alloc, .bad_request, "bad request");
    const path = (queryParam(alloc, query, "path") catch return respondError(req, alloc, .bad_request, "bad request")) orelse "";
    const name = (queryParam(alloc, query, "name") catch return respondError(req, alloc, .bad_request, "bad request")) orelse
        return respondError(req, alloc, .bad_request, "bad request");

    var rand: [8]u8 = undefined;
    io.randomSecure(&rand) catch return respondError(req, alloc, .bad_gateway, "request failed");
    const suffix = std.fmt.bytesToHex(rand, .lower);
    const temp_name = std.fmt.allocPrint(alloc, ".smbwebclient-tmp-{s}", .{suffix[0..]}) catch
        return respondError(req, alloc, .bad_gateway, "request failed");

    var upload = smb.openUpload(alloc, toSmb(&creds), share, path, name, temp_name) catch |err| {
        if (err == error.Conflict) {
            drainBody(req);
            return respondError(req, alloc, .conflict, "conflict");
        }
        return respondSmbError(req, alloc, err);
    };
    defer upload.abort();

    const chunk = alloc.alloc(u8, upload.chunkSize()) catch {
        upload.abort();
        return respondError(req, alloc, .bad_gateway, "request failed");
    };
    var scratch: [16 * 1024]u8 = undefined;
    const reader = req.readerExpectContinue(&scratch) catch {
        upload.abort();
        return respondError(req, alloc, .bad_request, "bad request");
    };

    var total: u64 = 0;
    var early_eof = false;
    while (total < cl) {
        const remaining = cl - total;
        const want: usize = if (remaining < chunk.len) @intCast(remaining) else chunk.len;
        const n = reader.readSliceShort(chunk[0..want]) catch {
            early_eof = true;
            break;
        };
        if (n == 0) {
            early_eof = true;
            break;
        }
        upload.write(chunk[0..n]) catch |err| {
            upload.abort();
            return respondSmbError(req, alloc, err);
        };
        total += @intCast(n);
    }
    if (early_eof) {
        upload.abort();
        respondError(req, alloc, .bad_request, "bad request") catch {};
        return;
    }

    upload.finish(cl) catch |err| return respondSmbError(req, alloc, err);

    const Resp = struct { ok: bool, name: []const u8, size: u64 };
    return respondJson(req, alloc, .ok, Resp{ .ok = true, .name = name, .size = cl });
}

fn handleMkdir(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const creds = switch (authRequest(req, io, alloc)) {
        .ok => |c| c,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    defer if (creds.password.len > 0) zeroize(creds.password);
    const body = switch (readBodyChecked(req, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };
    const Req = struct { share: []const u8, path: []const u8 };
    var parsed = std.json.parseFromSlice(Req, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();
    smb.mkdir(alloc, toSmb(&creds), parsed.value.share, parsed.value.path) catch |err|
        return respondSmbError(req, alloc, err);
    const Ok = struct { ok: bool };
    return respondJson(req, alloc, .ok, Ok{ .ok = true });
}

fn handleRename(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const creds = switch (authRequest(req, io, alloc)) {
        .ok => |c| c,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    defer if (creds.password.len > 0) zeroize(creds.password);
    const body = switch (readBodyChecked(req, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };
    const Req = struct { share: []const u8, from: []const u8, to: []const u8 };
    var parsed = std.json.parseFromSlice(Req, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();
    smb.rename(alloc, toSmb(&creds), parsed.value.share, parsed.value.from, parsed.value.to) catch |err|
        return respondSmbError(req, alloc, err);
    const Ok = struct { ok: bool };
    return respondJson(req, alloc, .ok, Ok{ .ok = true });
}

fn handleDelete(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const creds = switch (authRequest(req, io, alloc)) {
        .ok => |c| c,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    defer if (creds.password.len > 0) zeroize(creds.password);
    const body = switch (readBodyChecked(req, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };
    const Req = struct { share: []const u8, path: []const u8 };
    var parsed = std.json.parseFromSlice(Req, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();

    var id_bytes: [16]u8 = undefined;
    io.randomSecure(&id_bytes) catch return respondError(req, alloc, .bad_gateway, "request failed");
    const id = std.fmt.bytesToHex(id_bytes, .lower);
    const deleted_at = formatIsoUtc(alloc, std.Io.Clock.real.now(io).toSeconds()) catch
        return respondError(req, alloc, .bad_gateway, "request failed");
    const deleted_by = deletedByField(alloc, &creds) catch
        return respondError(req, alloc, .bad_gateway, "request failed");

    var op_err: ?smb.Error = null;
    {
        trash_mu.lockUncancelable(io);
        defer trash_mu.unlock(io);
        smb.delete(alloc, toSmb(&creds), parsed.value.share, parsed.value.path, id[0..], deleted_at, deleted_by) catch |err| {
            op_err = err;
        };
    }
    if (op_err) |err| return respondSmbError(req, alloc, err);

    const Resp = struct { ok: bool, id: []const u8 };
    return respondJson(req, alloc, .ok, Resp{ .ok = true, .id = id[0..] });
}

fn handleTrashList(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator, query: []const u8) !void {
    if (req.head.method != .GET) return respondError(req, alloc, .bad_request, "bad request");
    const creds = switch (authRequest(req, io, alloc)) {
        .ok => |c| c,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    defer if (creds.password.len > 0) zeroize(creds.password);
    const share = (queryParam(alloc, query, "share") catch return respondError(req, alloc, .bad_request, "bad request")) orelse
        return respondError(req, alloc, .bad_request, "bad request");
    const entries = smb.trashList(alloc, toSmb(&creds), share) catch |err|
        return respondSmbError(req, alloc, err);
    const Resp = struct { entries: []const smb.TrashEntry };
    return respondJson(req, alloc, .ok, Resp{ .entries = entries });
}

fn handleTrashRestore(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const creds = switch (authRequest(req, io, alloc)) {
        .ok => |c| c,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    defer if (creds.password.len > 0) zeroize(creds.password);
    const body = switch (readBodyChecked(req, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };
    const Req = struct { share: []const u8, id: []const u8 };
    var parsed = std.json.parseFromSlice(Req, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();
    if (!smb.validTrashId(parsed.value.id)) return respondError(req, alloc, .bad_request, "bad request");

    var op_err: ?smb.Error = null;
    {
        trash_mu.lockUncancelable(io);
        defer trash_mu.unlock(io);
        smb.restore(alloc, toSmb(&creds), parsed.value.share, parsed.value.id) catch |err| {
            op_err = err;
        };
    }
    if (op_err) |err| return respondSmbError(req, alloc, err);
    const Ok = struct { ok: bool };
    return respondJson(req, alloc, .ok, Ok{ .ok = true });
}

fn handleTrashPurge(req: *std.http.Server.Request, io: std.Io, alloc: std.mem.Allocator) !void {
    if (req.head.method != .POST) return respondError(req, alloc, .bad_request, "bad request");
    if (!jsonContentType(req)) return respondError(req, alloc, .bad_request, "expected application/json");
    const creds = switch (authRequest(req, io, alloc)) {
        .ok => |c| c,
        .unauthorized => return respondError(req, alloc, .unauthorized, "unauthorized"),
        .server_error => return respondError(req, alloc, .bad_gateway, "request failed"),
    };
    defer if (creds.password.len > 0) zeroize(creds.password);
    const body = switch (readBodyChecked(req, alloc)) {
        .body => |b| b,
        .too_large => return respondError(req, alloc, .payload_too_large, "payload too large"),
        .oom, .bad => return respondError(req, alloc, .bad_request, "bad request"),
    };
    const Req = struct { share: []const u8, id: []const u8 };
    var parsed = std.json.parseFromSlice(Req, alloc, body, .{ .ignore_unknown_fields = true }) catch
        return respondError(req, alloc, .bad_request, "bad request");
    defer parsed.deinit();
    if (!smb.validTrashId(parsed.value.id)) return respondError(req, alloc, .bad_request, "bad request");

    var op_err: ?smb.Error = null;
    {
        trash_mu.lockUncancelable(io);
        defer trash_mu.unlock(io);
        smb.purge(alloc, toSmb(&creds), parsed.value.share, parsed.value.id) catch |err| {
            op_err = err;
        };
    }
    if (op_err) |err| return respondSmbError(req, alloc, err);
    const Ok = struct { ok: bool };
    return respondJson(req, alloc, .ok, Ok{ .ok = true });
}

fn percentDecode(allocator: std.mem.Allocator, s: []const u8, plus_as_space: bool) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    var i: usize = 0;
    while (i < s.len) {
        const c = s[i];
        if (c == '%') {
            if (i + 2 >= s.len) return error.InvalidEncoding;
            const hi = hexVal(s[i + 1]) orelse return error.InvalidEncoding;
            const lo = hexVal(s[i + 2]) orelse return error.InvalidEncoding;
            try out.append(allocator, (hi << 4) | lo);
            i += 3;
        } else if (c == '+' and plus_as_space) {
            try out.append(allocator, ' ');
            i += 1;
        } else {
            try out.append(allocator, c);
            i += 1;
        }
    }
    return out.toOwnedSlice(allocator);
}

fn hexVal(c: u8) ?u8 {
    return switch (c) {
        '0'...'9' => c - '0',
        'a'...'f' => c - 'a' + 10,
        'A'...'F' => c - 'A' + 10,
        else => null,
    };
}

fn queryParam(allocator: std.mem.Allocator, query: []const u8, name: []const u8) !?[]u8 {
    var it = std.mem.splitScalar(u8, query, '&');
    while (it.next()) |pair| {
        if (pair.len == 0) continue;
        const eq = std.mem.indexOfScalar(u8, pair, '=');
        const raw_k = if (eq) |idx| pair[0..idx] else pair;
        const raw_v = if (eq) |idx| pair[idx + 1 ..] else "";
        const k = try percentDecode(allocator, raw_k, false);
        defer allocator.free(k);
        if (std.mem.eql(u8, k, name)) return try percentDecode(allocator, raw_v, true);
    }
    return null;
}

fn isAttrChar(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or switch (c) {
        '!', '#', '$', '&', '+', '-', '.', '^', '_', '`', '|', '~' => true,
        else => false,
    };
}

fn contentDisposition(alloc: std.mem.Allocator, path: []const u8) ![]u8 {
    var trimmed = std.mem.trimEnd(u8, path, "/\\");
    if (trimmed.len == 0) trimmed = "file";
    var base = trimmed;
    if (std.mem.lastIndexOfAny(u8, trimmed, "/\\")) |idx| base = trimmed[idx + 1 ..];
    if (base.len == 0) base = "file";

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);
    try out.appendSlice(alloc, "attachment; filename*=UTF-8''");
    const hex = "0123456789ABCDEF";
    for (base) |c| {
        if (isAttrChar(c)) {
            try out.append(alloc, c);
        } else {
            try out.appendSlice(alloc, &.{ '%', hex[c >> 4], hex[c & 0x0f] });
        }
    }
    return out.toOwnedSlice(alloc);
}

test "percentDecode and queryParam" {
    const alloc = std.testing.allocator;
    const share = (try queryParam(alloc, "share=Mi%20Share&path=a%2Fb+c", "share")).?;
    defer alloc.free(share);
    try std.testing.expectEqualStrings("Mi Share", share);
    const path = (try queryParam(alloc, "share=Mi%20Share&path=a%2Fb+c", "path")).?;
    defer alloc.free(path);
    try std.testing.expectEqualStrings("a/b c", path);
    try std.testing.expect((try queryParam(alloc, "share=x", "path")) == null);
    try std.testing.expectError(error.InvalidEncoding, queryParam(alloc, "share=%zz", "share"));
}
