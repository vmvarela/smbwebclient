//! Embedded web frontend. apps/web/* are the designer's source files; the
//! WASM bytes come from the generated wasm module attached in build.zig as
//! the anonymous import "app_wasm" (single-binary build, no file on disk).

const std = @import("std");

pub const Asset = struct {
    content: []const u8,
    content_type: []const u8,
};

/// Embedded asset for `path` (request target), or null for 404.
pub fn get(path: []const u8) ?Asset {
    if (std.mem.eql(u8, path, "/") or std.mem.eql(u8, path, "/index.html"))
        return .{
            .content = @embedFile("../apps/web/index.html"),
            .content_type = "text/html; charset=utf-8",
        };
    if (std.mem.eql(u8, path, "/style.css"))
        return .{
            .content = @embedFile("../apps/web/style.css"),
            .content_type = "text/css; charset=utf-8",
        };
    if (std.mem.eql(u8, path, "/app.js"))
        return .{
            .content = @embedFile("../apps/web/app.js"),
            .content_type = "application/javascript",
        };
    if (std.mem.eql(u8, path, "/locales.js"))
        return .{
            .content = @embedFile("../apps/web/locales.js"),
            .content_type = "application/javascript",
        };
    if (std.mem.eql(u8, path, "/app.wasm"))
        return .{
            .content = @embedFile("app_wasm"),
            .content_type = "application/wasm",
        };
    return null;
}
