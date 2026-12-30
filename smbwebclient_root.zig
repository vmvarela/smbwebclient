//! Build anchor for smbwebclient. The module root must be the repo root (not
//! src/) so that @embedFile("../apps/web/*") inside src/web_assets.zig
//! resolves within the package path. The real entry lives in src/main.zig.

const std = @import("std");

pub fn main(init: std.process.Init) !void {
    try @import("src/main.zig").main(init);
}
