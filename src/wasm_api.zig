//! Standalone WASM ABI for the smbwebclient frontend. The JS side writes the
//! request JSON into sw_req_ptr() (<= sw_req_cap() bytes), calls
//! sw_handle(len), and reads the response from the returned ptr<<32|len.
//! Responses live in a per-message arena and stay valid until the next
//! sw_handle call. The WASM owns navigation state only (token, current
//! share/path, back history); SMB credentials and file bytes never enter it.
//! Every response is valid JSON, including {"error":"..."}.

const std = @import("std");
const builtin = @import("builtin");

const backing = if (builtin.cpu.arch.isWasm())
    std.heap.wasm_allocator
else
    std.heap.page_allocator;

const req_cap: usize = 64 * 1024;
var req_buf: [req_cap]u8 = undefined;

var arena: std.heap.ArenaAllocator = undefined;
var arena_inited: bool = false;
var last_resp: []u8 = &.{};

const max_token = 256;
const max_share = 255;
const max_path = 4096;
const max_history = 32;

const Nav = struct {
    share_buf: [max_share + 1]u8 = undefined,
    share_len: usize = 0,
    path_buf: [max_path + 1]u8 = undefined,
    path_len: usize = 0,
};

var cur_share: [max_share + 1]u8 = undefined;
var cur_share_len: usize = 0;
var cur_path: [max_path + 1]u8 = undefined;
var cur_path_len: usize = 0;
var token_buf: [max_token + 1]u8 = undefined;
var token_len: usize = 0;
var history: [max_history]Nav = undefined;
var history_len: usize = 0;

fn resetState() void {
    cur_share_len = 0;
    cur_path_len = 0;
    @memset(token_buf[0..], 0);
    token_len = 0;
    history_len = 0;
}

export fn sw_init() void {
    if (!arena_inited) {
        arena = std.heap.ArenaAllocator.init(backing);
        arena_inited = true;
    } else {
        _ = arena.reset(.retain_capacity);
    }
    resetState();
    last_resp = &.{};
}

export fn sw_req_ptr() [*]u8 {
    return &req_buf;
}

export fn sw_req_cap() usize {
    return req_buf.len;
}

export fn sw_handle(len: usize) u64 {
    if (!arena_inited) sw_init();
    _ = arena.reset(.retain_capacity);
    if (len > req_buf.len) {
        last_resp = errorJson(arena.allocator(), "request too large") catch return 0;
    } else {
        last_resp = handleRequest(arena.allocator(), req_buf[0..len]) catch return 0;
    }
    if (builtin.cpu.arch.isWasm())
        return (@as(u64, @intCast(@intFromPtr(last_resp.ptr))) << 32) | @as(u64, last_resp.len);
    return @as(u64, last_resp.len);
}

const StateResp = struct { share: []const u8, path: []const u8, has_token: bool };
const ErrResp = struct { @"error": []const u8 };

fn stringify(allocator: std.mem.Allocator, value: anytype) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    try out.writer.print("{f}", .{std.json.fmt(value, .{})});
    return out.toOwnedSlice();
}

fn stateJson(allocator: std.mem.Allocator) ![]u8 {
    return stringify(allocator, StateResp{
        .share = cur_share[0..cur_share_len],
        .path = cur_path[0..cur_path_len],
        .has_token = token_len > 0,
    });
}

fn errorJson(allocator: std.mem.Allocator, msg: []const u8) ![]u8 {
    return stringify(allocator, ErrResp{ .@"error" = msg });
}

fn pushHistory() void {
    // The initial empty state is not a valid navigation target (JS ignores
    // share == ""), so never stack it; back from the first page stays put.
    if (cur_share_len == 0) return;
    if (history_len == max_history) {
        std.mem.copyForwards(Nav, history[0 .. max_history - 1], history[1..max_history]);
        history_len = max_history - 1;
    }
    const entry = &history[history_len];
    entry.share_len = cur_share_len;
    @memcpy(entry.share_buf[0..cur_share_len], cur_share[0..cur_share_len]);
    entry.path_len = cur_path_len;
    @memcpy(entry.path_buf[0..cur_path_len], cur_path[0..cur_path_len]);
    history_len += 1;
}

fn handleRequest(allocator: std.mem.Allocator, json: []const u8) ![]u8 {
    var parsed = std.json.parseFromSlice(std.json.Value, allocator, json, .{
        .ignore_unknown_fields = true,
    }) catch return errorJson(allocator, "invalid JSON");
    defer parsed.deinit();

    if (parsed.value != .object) return errorJson(allocator, "expected JSON object");
    const root = parsed.value.object;
    const action_val = root.get("action") orelse return errorJson(allocator, "missing action");
    if (action_val != .string) return errorJson(allocator, "missing action");
    const action = action_val.string;

    if (std.mem.eql(u8, action, "set_token")) {
        const tok_val = root.get("token");
        if (tok_val == null or tok_val.? == .null) {
            token_len = 0;
        } else if (tok_val.? == .string) {
            const tok = tok_val.?.string;
            if (tok.len > max_token) return errorJson(allocator, "token too long");
            @memcpy(token_buf[0..tok.len], tok);
            token_len = tok.len;
        } else {
            return errorJson(allocator, "invalid token");
        }
        return stateJson(allocator);
    }

    if (std.mem.eql(u8, action, "navigate")) {
        const share_val = root.get("share") orelse return errorJson(allocator, "missing share");
        if (share_val != .string) return errorJson(allocator, "invalid share");
        const share = share_val.string;
        if (share.len == 0 or share.len > max_share) return errorJson(allocator, "invalid share");
        var path: []const u8 = "";
        if (root.get("path")) |path_val| {
            if (path_val != .string) return errorJson(allocator, "invalid path");
            path = path_val.string;
        }
        if (path.len > max_path) return errorJson(allocator, "invalid path");
        pushHistory();
        @memcpy(cur_share[0..share.len], share);
        cur_share_len = share.len;
        @memcpy(cur_path[0..path.len], path);
        cur_path_len = path.len;
        return stateJson(allocator);
    }

    if (std.mem.eql(u8, action, "back")) {
        if (history_len > 0) {
            history_len -= 1;
            const entry = history[history_len];
            @memcpy(cur_share[0..entry.share_len], entry.share_buf[0..entry.share_len]);
            cur_share_len = entry.share_len;
            @memcpy(cur_path[0..entry.path_len], entry.path_buf[0..entry.path_len]);
            cur_path_len = entry.path_len;
        }
        return stateJson(allocator);
    }

    if (std.mem.eql(u8, action, "current")) {
        return stateJson(allocator);
    }

    return errorJson(allocator, "unknown action");
}

const TestState = struct { share: []const u8, path: []const u8, has_token: bool };

fn testSend(alloc: std.mem.Allocator, json: []const u8) ![]const u8 {
    @memcpy(req_buf[0..json.len], json);
    const r = sw_handle(json.len);
    try std.testing.expect(r != 0);
    try std.testing.expectEqual(@as(u64, last_resp.len), r & 0xffffffff);
    return alloc.dupe(u8, last_resp);
}

test "wasm ABI: state, token, navigate and back" {
    sw_init();
    const alloc = std.testing.allocator;

    {
        const resp = try testSend(alloc, "{\"action\":\"current\"}");
        defer alloc.free(resp);
        var s = try std.json.parseFromSlice(TestState, alloc, resp, .{});
        defer s.deinit();
        try std.testing.expectEqualStrings("", s.value.share);
        try std.testing.expectEqualStrings("", s.value.path);
        try std.testing.expect(!s.value.has_token);
    }
    {
        const resp = try testSend(alloc, "{\"action\":\"set_token\",\"token\":\"abc123\"}");
        defer alloc.free(resp);
        var s = try std.json.parseFromSlice(TestState, alloc, resp, .{});
        defer s.deinit();
        try std.testing.expect(s.value.has_token);
    }
    {
        const resp = try testSend(alloc, "{\"action\":\"navigate\",\"share\":\"docs\",\"path\":\"sub\"}");
        defer alloc.free(resp);
        var s = try std.json.parseFromSlice(TestState, alloc, resp, .{});
        defer s.deinit();
        try std.testing.expectEqualStrings("docs", s.value.share);
        try std.testing.expectEqualStrings("sub", s.value.path);
        try std.testing.expect(s.value.has_token);
    }
    {
        // Back from the first page stays there: the empty root is never stacked.
        const resp = try testSend(alloc, "{\"action\":\"back\"}");
        defer alloc.free(resp);
        var s = try std.json.parseFromSlice(TestState, alloc, resp, .{});
        defer s.deinit();
        try std.testing.expectEqualStrings("docs", s.value.share);
        try std.testing.expectEqualStrings("sub", s.value.path);
        try std.testing.expect(s.value.has_token);
    }
    {
        // A real navigation pushes the previous page onto the history.
        const resp = try testSend(alloc, "{\"action\":\"navigate\",\"share\":\"docs\",\"path\":\"other\"}");
        defer alloc.free(resp);
    }
    {
        const resp = try testSend(alloc, "{\"action\":\"back\"}");
        defer alloc.free(resp);
        var s = try std.json.parseFromSlice(TestState, alloc, resp, .{});
        defer s.deinit();
        try std.testing.expectEqualStrings("docs", s.value.share);
        try std.testing.expectEqualStrings("sub", s.value.path);
    }
}

test "wasm ABI: navigate then back twice stays at first page, no empty state" {
    sw_init();
    const alloc = std.testing.allocator;

    {
        const resp = try testSend(alloc, "{\"action\":\"navigate\",\"share\":\"docs\",\"path\":\"\"}");
        defer alloc.free(resp);
        var s = try std.json.parseFromSlice(TestState, alloc, resp, .{});
        defer s.deinit();
        try std.testing.expectEqualStrings("docs", s.value.share);
        try std.testing.expectEqualStrings("", s.value.path);
    }
    for (0..2) |_| {
        const resp = try testSend(alloc, "{\"action\":\"back\"}");
        defer alloc.free(resp);
        var s = try std.json.parseFromSlice(TestState, alloc, resp, .{});
        defer s.deinit();
        try std.testing.expectEqualStrings("docs", s.value.share);
        try std.testing.expectEqualStrings("", s.value.path);
    }
}

test "wasm ABI: sw_init resets token and history" {
    sw_init();
    const alloc = std.testing.allocator;

    {
        const resp = try testSend(alloc, "{\"action\":\"set_token\",\"token\":\"abc123\"}");
        defer alloc.free(resp);
    }
    {
        const resp = try testSend(alloc, "{\"action\":\"navigate\",\"share\":\"docs\",\"path\":\"sub\"}");
        defer alloc.free(resp);
    }
    sw_init();
    {
        const resp = try testSend(alloc, "{\"action\":\"current\"}");
        defer alloc.free(resp);
        var s = try std.json.parseFromSlice(TestState, alloc, resp, .{});
        defer s.deinit();
        try std.testing.expectEqualStrings("", s.value.share);
        try std.testing.expectEqualStrings("", s.value.path);
        try std.testing.expect(!s.value.has_token);
    }
    {
        const resp = try testSend(alloc, "{\"action\":\"back\"}");
        defer alloc.free(resp);
        var s = try std.json.parseFromSlice(TestState, alloc, resp, .{});
        defer s.deinit();
        try std.testing.expectEqualStrings("", s.value.share);
        try std.testing.expectEqualStrings("", s.value.path);
        try std.testing.expect(!s.value.has_token);
    }
}

test "wasm ABI: errors are valid JSON" {
    sw_init();
    const alloc = std.testing.allocator;

    const cases = [_][]const u8{ "not json", "[]", "{\"action\":\"nope\"}", "{\"action\":\"navigate\"}" };
    for (cases) |case| {
        const resp = try testSend(alloc, case);
        defer alloc.free(resp);
        var parsed = try std.json.parseFromSlice(std.json.Value, alloc, resp, .{});
        defer parsed.deinit();
        try std.testing.expect(parsed.value == .object);
        try std.testing.expect(parsed.value.object.get("error") != null);
    }
}
