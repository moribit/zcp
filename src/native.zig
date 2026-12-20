const std = @import("std");
const platform = switch (@import("builtin").os.tag) {
    .macos => @import("native/macos.zig"),
    .windows => @import("native/windows.zig"),
    else => struct {
        pub fn run(_: std.process.Init, _: @import("cli.zig").Options) !void {
            return error.NativeGuiUnsupported;
        }
        pub fn fatal(text: []const u8) void {
            std.debug.print("zcp-desktop: {s}\n", .{text});
        }
    },
};
pub const run = platform.run;
pub const fatal = platform.fatal;
