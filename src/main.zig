const std = @import("std");
const cli = @import("cli.zig");
pub fn main(init: std.process.Init) void {
    run(init) catch |err| {
        std.debug.print("zcp: {s}\n", .{@errorName(err)});
        std.process.exit(1);
    };
}
fn run(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const options = try cli.parse(args);
    if (options.version) {
        var buffer: [128]u8 = undefined;
        var writer = std.Io.File.stdout().writer(init.io, &buffer);
        try writer.interface.print("zcp {s}\n", .{@import("version.zig").value});
        try writer.interface.flush();
        return;
    }
    if (options.help) {
        std.debug.print("{s}", .{cli.usage});
        return;
    }
    switch (options.command) {
        .send => try @import("sender.zig").run(init.io, init.gpa, options),
        .receive => try @import("receiver.zig").run(init.io, init.gpa, options),
        .gui => try @import("gui.zig").run(init, options),
        .desktop => try @import("native.zig").run(init, options),
        .scan => {
            const peers = try @import("discovery.zig").scan(init.io, options.port);
            var buffer: [4096]u8 = undefined;
            var writer = std.Io.File.stdout().writer(init.io, &buffer);
            if (options.scan_json) {
                const Entry = struct { endpoint: []const u8, hostname: []const u8, os: []const u8 };
                var entries: std.ArrayList(Entry) = .empty;
                for (peers.items[0..peers.len]) |*peer| try entries.append(init.arena.allocator(), .{ .endpoint = peer.slice(), .hostname = peer.host(), .os = peer.operatingSystem() });
                try writer.interface.writeAll(try std.json.Stringify.valueAlloc(init.arena.allocator(), entries.items, .{}));
                try writer.interface.writeByte('\n');
            } else {
                for (peers.items[0..peers.len]) |*peer| try writer.interface.print("{s}\t{s}\t{s}\n", .{ peer.slice(), peer.host(), peer.operatingSystem() });
                if (peers.len == 0) try writer.interface.writeAll("No zcp receivers found.\n");
            }
            try writer.interface.flush();
        },
    }
}
test {
    _ = @import("protocol.zig");
    _ = @import("integrity.zig");
    _ = @import("cli.zig");
    _ = @import("transfer.zig");
    _ = @import("discovery.zig");
    _ = @import("gui.zig");
}
