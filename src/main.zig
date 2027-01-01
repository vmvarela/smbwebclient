const std = @import("std");
const builtin = @import("builtin");
const server = @import("server.zig");
const smb_client = @import("libsmb2/client.zig");
const cli = @import("cli.zig");
const discover = @import("discover.zig");
const build_options = @import("build_options");

const default_port: u16 = 8080;

fn printStdout(io: std.Io, bytes: []const u8) void {
    std.Io.File.stdout().writeStreamingAll(io, bytes) catch {};
}

pub fn main(init: std.process.Init) !void {
    var args = try std.process.Args.Iterator.initAllocator(init.minimal.args, std.heap.page_allocator);
    defer args.deinit();
    _ = args.next(); // program name

    var arg_list: std.ArrayList([]const u8) = .empty;
    defer arg_list.deinit(std.heap.page_allocator);
    while (args.next()) |a| try arg_list.append(std.heap.page_allocator, a);

    const cmd = cli.parse(arg_list.items);
    switch (cmd) {
        .help => {
            printStdout(init.io, cli.help_text);
            return;
        },
        .version => {
            var buf: [128]u8 = undefined;
            const line = std.fmt.bufPrint(&buf, "smbwebclient {s}\n", .{build_options.version}) catch return;
            printStdout(init.io, line);
            return;
        },
        .invalid => {
            std.debug.print("{s}", .{cli.help_text});
            std.process.exit(2);
        },
        .discover => {
            try runDiscover(init);
            return;
        },
        .serve, .serve_and_open => try runServe(init, cmd == .serve_and_open),
    }
}

fn runDiscover(init: std.process.Init) !void {
    const alloc = std.heap.page_allocator;
    printStdout(init.io, "Searching for SMB servers on the local network...\n\n");

    const found = discover.discover(alloc, init.io, 4000) catch |err| {
        std.debug.print("error: discovery failed: {s}\n", .{@errorName(err)});
        std.process.exit(1);
    };
    defer {
        for (found) |f| {
            alloc.free(f.name);
            alloc.free(f.address);
        }
        alloc.free(found);
    }

    if (found.len == 0) {
        printStdout(init.io, "No SMB servers found. You can still connect manually in the browser: http://127.0.0.1:8080\n");
        return;
    }

    var width: usize = 4;
    for (found) |f| width = @max(width, f.name.len);
    var buf: [1024]u8 = undefined;
    {
        var w: std.Io.Writer = .fixed(&buf);
        w.print("NAME", .{}) catch {};
        var pad = width - 4 + 2;
        while (pad > 0) : (pad -= 1) w.writeByte(' ') catch {};
        w.print("ADDRESS\n", .{}) catch {};
        printStdout(init.io, w.buffered());
    }
    for (found) |f| {
        var w: std.Io.Writer = .fixed(&buf);
        w.print("{s}", .{f.name}) catch continue;
        var pad = width - f.name.len + 2;
        while (pad > 0) : (pad -= 1) w.writeByte(' ') catch {};
        w.print("{s}\n", .{f.address}) catch continue;
        printStdout(init.io, w.buffered());
    }
}

fn runServe(init: std.process.Init, open_browser: bool) !void {
    var port: u16 = default_port;
    // Test/dev override only; bind stays fixed to loopback.
    if (init.environ_map.get("SMBWEBCLIENT_PORT")) |raw| {
        port = std.fmt.parseInt(u16, std.mem.trim(u8, raw, " \t"), 10) catch {
            std.debug.print("error: invalid SMBWEBCLIENT_PORT: {s}\n", .{raw});
            std.process.exit(2);
        };
        if (port == 0) {
            std.debug.print("error: invalid SMBWEBCLIENT_PORT: {s}\n", .{raw});
            std.process.exit(2);
        }
    }

    std.debug.print("smbwebclient {s}\n  http://127.0.0.1:{d}\n  Press Ctrl+C to stop.\n", .{ build_options.version, port });
    std.debug.print("warning: unencrypted HTTP on loopback only; do not expose to the network (see docs/https-proxy.md).\n", .{});

    if (open_browser) {
        if (std.Thread.spawn(.{}, openBrowserThread, .{ init.io, port })) |t| {
            t.detach();
        } else |_| {}
    }

    const env = init.environ_map;
    const root = env.get("SMBWEBCLIENT_TRASH_DIR") orelse blk: {
        const home = env.get(if (builtin.os.tag == .windows) "LOCALAPPDATA" else "HOME") orelse break :blk "";
        const base = if (builtin.os.tag == .windows) "smbwebclient" else if (builtin.os.tag == .macos) "Library/Application Support/smbwebclient" else ".local/state/smbwebclient";
        break :blk try std.Io.Dir.path.join(std.heap.page_allocator, &.{ home, base, "trash" });
    };
    try smb_client.initNetwork();
    defer smb_client.deinitNetwork();
    try server.serve(init.io, port, root, env.get("SMBWEBCLIENT_LEGACY_SAFE_SHARES") orelse "");
}

fn openBrowserThread(io: std.Io, port: u16) void {
    std.Io.sleep(io, std.Io.Duration.fromMilliseconds(400), .awake) catch {};
    var url_buf: [64]u8 = undefined;
    const url = std.fmt.bufPrint(&url_buf, "http://127.0.0.1:{d}", .{port}) catch return;
    const argv: []const []const u8 = switch (builtin.os.tag) {
        .macos => &.{ "open", url },
        .linux, .freebsd => &.{ "xdg-open", url },
        .windows => &.{ "cmd.exe", "/c", "start", "", url },
        else => return,
    };
    var child = std.process.spawn(io, .{
        .argv = argv,
        .stdin = .ignore,
        .stdout = .ignore,
        .stderr = .ignore,
    }) catch return;
    _ = child.wait(io) catch {};
}
