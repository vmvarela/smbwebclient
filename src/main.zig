const std = @import("std");
const server = @import("server.zig");
const build_options = @import("build_options");

const default_port: u16 = 8080;

pub fn main(init: std.process.Init) !void {
    var args = try std.process.Args.Iterator.initAllocator(init.minimal.args, std.heap.page_allocator);
    defer args.deinit();
    _ = args.next(); // program name

    const cmd = args.next() orelse usageAndExit();
    if (!std.mem.eql(u8, cmd, "serve") or args.next() != null) usageAndExit();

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

    std.debug.print("smbwebclient {s} en http://127.0.0.1:{d} — Ctrl-C para salir\n", .{ build_options.version, port });
    std.debug.print("AVISO: HTTP sin cifrar, solo loopback; no exponer a la red. Para HTTPS usa un proxy TLS delante (ver docs/https-proxy.md).\n", .{});
    try server.serve(port);
}

fn usageAndExit() noreturn {
    std.debug.print("usage: smbwebclient serve\n", .{});
    std.process.exit(2);
}
