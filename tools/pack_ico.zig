const std = @import("std");
// Package pre-rendered PNGs as a standard multi-resolution Windows icon.
// This is an asset-generation tool, not a runtime dependency of zcp.
pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    if (args.len != 6) return error.ExpectedFourPngFilesAndOutput;
    var images: [4][]u8 = undefined;
    for (&images, args[1..5]) |*bytes, path| bytes.* = try std.Io.Dir.cwd().readFileAlloc(init.io, path, a, .limited(8 * 1024 * 1024));
    const file = try std.Io.Dir.cwd().createFile(init.io, args[5], .{});
    defer file.close(init.io);
    var header: [70]u8 = @splat(0);
    std.mem.writeInt(u16, header[2..4], 1, .little);
    std.mem.writeInt(u16, header[4..6], images.len, .little);
    var offset: u32 = header.len;
    for (images, [_]u8{ 16, 32, 48, 0 }, 0..) |bytes, size, i| {
        const entry = header[6 + i * 16 ..][0..16];
        entry[0] = size;
        entry[1] = size;
        std.mem.writeInt(u16, entry[4..6], 1, .little);
        std.mem.writeInt(u16, entry[6..8], 32, .little);
        std.mem.writeInt(u32, entry[8..12], @intCast(bytes.len), .little);
        std.mem.writeInt(u32, entry[12..16], offset, .little);
        offset += @intCast(bytes.len);
    }
    try file.writeStreamingAll(init.io, &header);
    for (images) |bytes| try file.writeStreamingAll(init.io, bytes);
}
