//! Minimal mDNS/DNS-SD client for finding SMB servers on the local network.
//! Queries _smb._tcp.local SRV with the QU (unicast-response) bit so replies
//! come back to our ephemeral UDP port without joining 239.255.255.250:5353.

const std = @import("std");
const net = std.Io.net;
const Clock = std.Io.Clock;
const Duration = std.Io.Duration;

pub const Found = struct {
    name: []const u8,
    address: []const u8,
};

const max_entries = 64;

const SrvRec = struct {
    owner: []const u8,
    target: []const u8,
};

const ARec = struct {
    name: []const u8,
    bytes: [4]u8,
};

const Collector = struct {
    srvs: std.ArrayList(SrvRec) = .empty,
    as: std.ArrayList(ARec) = .empty,
    ptrs: std.ArrayList([]const u8) = .empty,
};

fn readU16(p: []const u8, off: usize) u16 {
    return (@as(u16, p[off]) << 8) | p[off + 1];
}

fn endsWithIgnoreCase(s: []const u8, suffix: []const u8) bool {
    if (s.len < suffix.len) return false;
    return std.ascii.eqlIgnoreCase(s[s.len - suffix.len ..], suffix);
}

fn isSmbName(name: []const u8) bool {
    return endsWithIgnoreCase(name, "_smb._tcp.local");
}

fn trimLocal(name: []const u8) []const u8 {
    var s = name;
    if (s.len > 0 and s[s.len - 1] == '.') s = s[0 .. s.len - 1];
    if (endsWithIgnoreCase(s, ".local")) s = s[0 .. s.len - ".local".len];
    if (s.len > 0 and s[s.len - 1] == '.') s = s[0 .. s.len - 1];
    return s;
}

fn firstLabel(name: []const u8) []const u8 {
    const dot = std.mem.findScalar(u8, name, '.') orelse return name;
    return name[0..dot];
}

const NameResult = struct { name: []const u8, next: usize };

/// Decodes a DNS name at `start`, following compression pointers, into `out`.
/// Returns null on any malformed/truncated input.
fn readName(packet: []const u8, start: usize, out: []u8) ?NameResult {
    var pos = start;
    var out_len: usize = 0;
    var next: ?usize = null;
    var jumps: usize = 0;
    while (true) {
        if (pos >= packet.len) return null;
        const len = packet[pos];
        if (len == 0) {
            if (next == null) next = pos + 1;
            break;
        }
        if (len & 0xC0 == 0xC0) {
            if (pos + 1 >= packet.len) return null;
            const ptr = (@as(usize, len & 0x3F) << 8) | packet[pos + 1];
            if (next == null) next = pos + 2;
            if (ptr >= packet.len) return null;
            jumps += 1;
            if (jumps > 16) return null;
            pos = ptr;
            continue;
        }
        if (len & 0xC0 != 0) return null;
        const label_len: usize = len;
        if (pos + 1 + label_len > packet.len) return null;
        if (out_len + label_len + 2 > out.len) return null;
        if (out_len != 0) {
            out[out_len] = '.';
            out_len += 1;
        }
        @memcpy(out[out_len .. out_len + label_len], packet[pos + 1 .. pos + 1 + label_len]);
        out_len += label_len;
        pos += 1 + label_len;
    }
    return .{ .name = out[0..out_len], .next = next.? };
}

fn parsePacket(alloc: std.mem.Allocator, packet: []const u8, c: *Collector) void {
    if (packet.len < 12) return;
    const qd = readU16(packet, 4);
    const an = readU16(packet, 6);
    const ns = readU16(packet, 8);
    const ar = readU16(packet, 10);

    var pos: usize = 12;
    var i: usize = 0;
    while (i < qd) : (i += 1) {
        var nb: [512]u8 = undefined;
        const nr = readName(packet, pos, &nb) orelse return;
        pos = nr.next;
        if (pos + 4 > packet.len) return;
        pos += 4;
    }

    const total: usize = @as(usize, an) + ns + ar;
    i = 0;
    while (i < total) : (i += 1) {
        var nb: [512]u8 = undefined;
        const nr = readName(packet, pos, &nb) orelse return;
        pos = nr.next;
        if (pos + 10 > packet.len) return;
        const rtype = readU16(packet, pos);
        const rclass = readU16(packet, pos + 2);
        const rdlen: usize = readU16(packet, pos + 8);
        pos += 10;
        if (pos + rdlen > packet.len) return;
        const rdata_off = pos;
        pos += rdlen;
        if (rclass & 0x7FFF != 1) continue;

        switch (rtype) {
            1 => {
                if (rdlen != 4 or c.as.items.len >= max_entries) continue;
                const dup = alloc.dupe(u8, nr.name) catch continue;
                c.as.append(alloc, .{
                    .name = dup,
                    .bytes = packet[rdata_off..][0..4].*,
                }) catch {};
            },
            12 => {
                if (c.ptrs.items.len >= max_entries) continue;
                if (!isSmbName(nr.name)) continue;
                var pb: [512]u8 = undefined;
                const pr = readName(packet, rdata_off, &pb) orelse continue;
                if (pr.next != pos) continue;
                if (!isSmbName(pr.name)) continue;
                const dup = alloc.dupe(u8, pr.name) catch continue;
                c.ptrs.append(alloc, dup) catch {};
            },
            33 => {
                if (rdlen < 7 or c.srvs.items.len >= max_entries) continue;
                if (!isSmbName(nr.name)) continue;
                var tb: [512]u8 = undefined;
                const tr = readName(packet, rdata_off + 6, &tb) orelse continue;
                if (tr.next != pos) continue;
                const owner_dup = alloc.dupe(u8, nr.name) catch continue;
                const target_dup = alloc.dupe(u8, tr.name) catch continue;
                c.srvs.append(alloc, .{ .owner = owner_dup, .target = target_dup }) catch {};
            },
            else => {},
        }
    }
}

fn findA(c: *const Collector, target: []const u8) ?[4]u8 {
    for (c.as.items) |a| {
        if (std.ascii.eqlIgnoreCase(a.name, target)) return a.bytes;
    }
    return null;
}

fn finish(alloc: std.mem.Allocator, c: *const Collector) ![]Found {
    var out: std.ArrayList(Found) = .empty;
    errdefer {
        for (out.items) |f| {
            alloc.free(f.name);
            alloc.free(f.address);
        }
        out.deinit(alloc);
    }

    for (c.srvs.items) |srv| {
        var address: []const u8 = undefined;
        if (findA(c, srv.target)) |b| {
            address = try std.fmt.allocPrint(alloc, "{d}.{d}.{d}.{d}", .{ b[0], b[1], b[2], b[3] });
        } else {
            address = try alloc.dupe(u8, srv.target);
        }
        var duplicate = false;
        for (out.items) |f| {
            if (std.mem.eql(u8, f.address, address)) {
                duplicate = true;
                break;
            }
        }
        if (duplicate) {
            alloc.free(address);
            continue;
        }
        const trimmed = trimLocal(srv.target);
        const name = try alloc.dupe(u8, if (trimmed.len != 0) trimmed else firstLabel(srv.owner));
        try out.append(alloc, .{ .name = name, .address = address });
    }
    return out.toOwnedSlice(alloc);
}

fn buildQuery() [34]u8 {
    // Header: id 0, flags 0, qd 1, an/ns/ar 0.
    var q: [34]u8 = @splat(0);
    q[5] = 1;
    var pos: usize = 12;
    const labels = [_][]const u8{ "_smb", "_tcp", "local" };
    for (labels) |l| {
        q[pos] = @intCast(l.len);
        pos += 1;
        @memcpy(q[pos .. pos + l.len], l);
        pos += l.len;
    }
    q[pos] = 0;
    pos += 1;
    // QTYPE 33 (SRV), QCLASS IN with QU bit (0x8001).
    q[pos] = 0;
    q[pos + 1] = 33;
    q[pos + 2] = 0x80;
    q[pos + 3] = 0x01;
    return q;
}

// shortcut: IPv4 mDNS only; add ff02::fb IPv6 when a target needs it
pub fn discover(alloc: std.mem.Allocator, io: std.Io, timeout_ms: u64) ![]Found {
    const bind_addr = net.IpAddress{ .ip4 = .{ .bytes = .{ 0, 0, 0, 0 }, .port = 0 } };
    const sock = try bind_addr.bind(io, .{ .mode = .dgram });
    defer sock.close(io);

    const dest = net.IpAddress{ .ip4 = .{ .bytes = .{ 224, 0, 0, 251 }, .port = 5353 } };
    const query = buildQuery();
    try sock.send(io, &dest, &query);

    var arena = std.heap.ArenaAllocator.init(alloc);
    defer arena.deinit();
    const aa = arena.allocator();
    var c: Collector = .{};

    const timeout_ns: i96 = @as(i96, @intCast(timeout_ms)) * std.time.ns_per_ms;
    const half_ns = @divTrunc(timeout_ns, 2);
    const start = Clock.Timestamp.now(io, .awake);
    const deadline = start.addDuration(.{ .raw = Duration.fromNanoseconds(timeout_ns), .clock = .awake });
    const resend_at = start.addDuration(.{ .raw = Duration.fromNanoseconds(half_ns), .clock = .awake });
    var resent = false;

    var buf: [2048]u8 = undefined;
    while (true) {
        var wait = deadline.durationFromNow(io);
        if (wait.raw.nanoseconds <= 0) break;
        if (!resent) {
            const until_resend = resend_at.durationFromNow(io);
            if (until_resend.raw.nanoseconds <= 0) {
                resent = true;
                sock.send(io, &dest, &query) catch {};
                continue;
            }
            if (until_resend.raw.nanoseconds < wait.raw.nanoseconds) wait = until_resend;
        }
        const msg = sock.receiveTimeout(io, &buf, .{ .duration = wait }) catch |err| switch (err) {
            error.Timeout => continue,
            else => return err,
        };
        parsePacket(aa, msg.data, &c);
    }

    return finish(alloc, &c);
}

// ---- tests ----

const testing = std.testing;

fn appendU16(list: *std.ArrayList(u8), alloc: std.mem.Allocator, v: u16) !void {
    try list.append(alloc, @intCast(v >> 8));
    try list.append(alloc, @intCast(v & 0xFF));
}

fn appendName(list: *std.ArrayList(u8), alloc: std.mem.Allocator, name: []const u8) !void {
    var it = std.mem.splitScalar(u8, name, '.');
    while (it.next()) |label| {
        try list.append(alloc, @intCast(label.len));
        try list.appendSlice(alloc, label);
    }
    try list.append(alloc, 0);
}

fn appendRecord(
    list: *std.ArrayList(u8),
    alloc: std.mem.Allocator,
    owner: []const u8,
    rtype: u16,
    rdata: []const u8,
) !void {
    try appendName(list, alloc, owner);
    try appendU16(list, alloc, rtype);
    try appendU16(list, alloc, 1);
    try list.appendNTimes(alloc, 0, 4); // ttl
    try appendU16(list, alloc, @intCast(rdata.len));
    try list.appendSlice(alloc, rdata);
}

test "parse PTR/SRV/A into one Found" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const aa = arena.allocator();

    var pkt: std.ArrayList(u8) = .empty;
    // Header: id 0x1234, flags response, qd 0, an 3, ns 0, ar 0.
    try pkt.appendSlice(aa, &.{ 0x12, 0x34, 0x84, 0x00, 0, 0, 0, 3, 0, 0, 0, 0 });

    // PTR: _smb._tcp.local -> NAS._smb._tcp.local
    var ptr_rdata: std.ArrayList(u8) = .empty;
    try appendName(&ptr_rdata, aa, "NAS._smb._tcp.local");
    try appendRecord(&pkt, aa, "_smb._tcp.local", 12, ptr_rdata.items);

    // SRV: NAS._smb._tcp.local -> nas.local, port 445
    var srv_rdata: std.ArrayList(u8) = .empty;
    try appendU16(&srv_rdata, aa, 0);
    try appendU16(&srv_rdata, aa, 0);
    try appendU16(&srv_rdata, aa, 445);
    const target_off_in_rdata = srv_rdata.items.len;
    try appendName(&srv_rdata, aa, "nas.local");
    try appendRecord(&pkt, aa, "NAS._smb._tcp.local", 33, srv_rdata.items);

    // A: owner uses a compression pointer to the SRV target name.
    const srv_rr_start = pkt.items.len - (srv_rdata.items.len + 10);
    const target_abs = srv_rr_start + 10 + target_off_in_rdata;
    try pkt.append(aa, 0xC0);
    try pkt.append(aa, @intCast(target_abs));
    try appendU16(&pkt, aa, 1);
    try appendU16(&pkt, aa, 1);
    try pkt.appendNTimes(aa, 0, 4);
    try appendU16(&pkt, aa, 4);
    try pkt.appendSlice(aa, &.{ 192, 168, 1, 10 });

    var c: Collector = .{};
    parsePacket(aa, pkt.items, &c);
    const found = try finish(testing.allocator, &c);
    defer {
        for (found) |f| {
            testing.allocator.free(f.name);
            testing.allocator.free(f.address);
        }
        testing.allocator.free(found);
    }

    try testing.expectEqual(@as(usize, 1), found.len);
    try testing.expectEqualStrings("nas", found[0].name);
    try testing.expectEqualStrings("192.168.1.10", found[0].address);
}

test "malformed or truncated packet yields nothing" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const aa = arena.allocator();

    // Header claims 3 answers, body truncated.
    const truncated = [_]u8{ 0x12, 0x34, 0x84, 0x00, 0, 0, 0, 3, 0, 0, 0, 0, 0x04, 'n', 'a' };
    var c: Collector = .{};
    parsePacket(aa, &truncated, &c);
    // Compression pointer loop / out-of-range target.
    const bad_ptr = [_]u8{ 0x12, 0x34, 0x84, 0x00, 0, 0, 0, 1, 0, 0, 0, 0, 0xC0, 0xFF, 0, 1, 0, 1, 0, 0, 0, 0, 0, 4, 1, 2, 3, 4 };
    parsePacket(aa, &bad_ptr, &c);
    const found = try finish(testing.allocator, &c);
    defer testing.allocator.free(found);
    try testing.expectEqual(@as(usize, 0), found.len);
}
