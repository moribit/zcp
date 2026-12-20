const std = @import("std");
const cli = @import("cli.zig");
const native = @import("native.zig");
pub fn main(init: std.process.Init) void {
    run(init) catch |err| {
        native.fatal(@errorName(err));
        std.process.exit(1);
    };
}
fn run(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    var desktop_args: std.ArrayList([]const u8) = .empty;
    try desktop_args.appendSlice(a, &.{ args[0], "desktop" });
    for (args[1..]) |arg| {
        // Finder passes this process serial number to older app launch paths.
        if (!std.mem.startsWith(u8, arg, "-psn_")) try desktop_args.append(a, arg);
    }
    const options = try cli.parse(desktop_args.items);
    if (options.version) {
        native.fatal("zcp " ++ @import("version.zig").value);
        return;
    }
    if (options.help) {
        native.fatal("zcp-desktop [--port 9000] [--output ABSOLUTE_DIR]");
        return;
    }
    try native.run(init, options);
}
