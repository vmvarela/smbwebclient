const std = @import("std");

pub const Command = enum { serve_and_open, serve, help, version, discover, invalid };

pub fn parse(args: []const []const u8) Command {
    if (args.len == 0) return .serve_and_open;
    if (args.len == 1) {
        const a = args[0];
        if (std.mem.eql(u8, a, "serve")) return .serve;
        if (std.mem.eql(u8, a, "-h") or std.mem.eql(u8, a, "--help")) return .help;
        if (std.mem.eql(u8, a, "-V") or std.mem.eql(u8, a, "--version")) return .version;
        if (std.mem.eql(u8, a, "--discover")) return .discover;
    }
    return .invalid;
}

pub const help_text: []const u8 =
    \\Usage: smbwebclient [command]
    \\
    \\Commands:
    \\  (none)          Start the server and open your browser
    \\  serve           Start the server without opening a browser
    \\  --discover      Find SMB servers on the local network
    \\
    \\Options:
    \\  -h, --help      Show this help
    \\  -V, --version   Show version
    \\
    \\Environment:
    \\  SMBWEBCLIENT_PORT                HTTP port (default: 8080)
    \\  SMBWEBCLIENT_TRASH_DIR           Local trash directory
    \\  SMBWEBCLIENT_LEGACY_SAFE_SHARES  Trusted legacy server/share pairs (see README)
    \\
    \\Examples:
    \\  smbwebclient
    \\  smbwebclient --discover
    \\  smbwebclient serve
    \\
;

test "parse dispatch" {
    try std.testing.expectEqual(Command.serve_and_open, parse(&.{}));
    try std.testing.expectEqual(Command.serve, parse(&.{"serve"}));
    try std.testing.expectEqual(Command.help, parse(&.{"--help"}));
    try std.testing.expectEqual(Command.help, parse(&.{"-h"}));
    try std.testing.expectEqual(Command.version, parse(&.{"--version"}));
    try std.testing.expectEqual(Command.version, parse(&.{"-V"}));
    try std.testing.expectEqual(Command.discover, parse(&.{"--discover"}));
    try std.testing.expectEqual(Command.invalid, parse(&.{"bogus"}));
    try std.testing.expectEqual(Command.invalid, parse(&.{ "serve", "x" }));
    try std.testing.expectEqual(Command.invalid, parse(&.{ "--help", "x" }));
}
