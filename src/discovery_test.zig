const std = @import("std");
const discovery = @import("discovery.zig");

test "UDP scan discovers a live receiver and ignores malformed requests" {
    const io = std.testing.io;
    const local: std.Io.net.IpAddress = .{ .ip4 = .loopback(0) };
    const socket = try local.bind(io, .{ .mode = .dgram, .protocol = .udp });
    defer socket.close(io);
    var group: std.Io.Group = .init;
    defer group.cancel(io);
    const Responder = struct {
        fn run(test_io: std.Io, test_socket: std.Io.net.Socket) void {
            discovery.respond(test_io, test_socket) catch {};
        }
    };
    try group.concurrent(io, Responder.run, .{ io, socket });
    const probe = try local.bind(io, .{ .mode = .dgram, .protocol = .udp });
    defer probe.close(io);
    try probe.send(io, &socket.address, "ZCP-DISCOVER-unknown");
    var buffer: [128]u8 = undefined;
    try std.testing.expectError(error.Timeout, probe.receiveTimeout(io, &buffer, .{ .duration = .{ .raw = .fromMilliseconds(100), .clock = .awake } }));
    const found = try discovery.scan(io, socket.address.getPort());
    try std.testing.expectEqual(@as(usize, 1), found.len);
    try std.testing.expectEqualStrings(discovery.osName(), found.items[0].operatingSystem());
    var expected: [80]u8 = undefined;
    try std.testing.expectEqualStrings(try std.fmt.bufPrint(&expected, "{f}", .{socket.address}), found.items[0].slice());
}

test "closing a UI cancels a sender blocked on the remote handshake" {
    const io = std.testing.io;
    const Model = @import("ui_model.zig").Model;
    const Connection = @import("transport.zig").Connection;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const file = try tmp.dir.createFile(io, "source.bin", .{});
    try file.writeStreamingAll(io, "test file");
    file.close(io);
    var path_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const len = try tmp.dir.realPath(io, &path_buffer);
    const a = std.testing.allocator;
    const path = try std.fs.path.join(a, &.{ path_buffer[0..len], "source.bin" });
    defer a.free(path);
    const address: std.Io.net.IpAddress = .{ .ip4 = .loopback(0) };
    var server = try address.listen(io, .{});
    defer server.deinit(io);
    const Hold = struct {
        accepted: std.atomic.Value(bool) = .init(false),
        fn run(h: *@This(), test_io: std.Io, test_server: *std.Io.net.Server) void {
            const stream = test_server.accept(test_io) catch return;
            const c: Connection = .{ .io = test_io, .stream = stream };
            defer c.close();
            var byte: [1]u8 = undefined;
            c.read(&byte) catch return;
            h.accepted.store(true, .release);
            while (true) c.read(&byte) catch return;
        }
    };
    var hold: Hold = .{};
    var group: std.Io.Group = .init;
    defer group.cancel(io);
    try group.concurrent(io, Hold.run, .{ &hold, io, &server });
    var endpoint: [80]u8 = undefined;
    var model: Model = .{ .io = io, .allocator = a, .options = .{}, .output = try a.dupe(u8, path_buffer[0..len]) };
    // The deadline keeps regressions before accept from spinning indefinitely.
    var stopped = false;
    defer if (!stopped) model.deinit();
    try model.sendFile(path, try std.fmt.bufPrint(&endpoint, "{f}", .{server.socket.address}), 1);
    var attempts: usize = 0;
    while (!hold.accepted.load(.acquire) and attempts < 200) : (attempts += 1) try std.Io.sleep(io, .fromMilliseconds(10), .awake);
    try std.testing.expect(hold.accepted.load(.acquire));
    model.deinit();
    stopped = true;
    try group.await(io);
    try std.testing.expect(!model.busy.load(.acquire));
}
