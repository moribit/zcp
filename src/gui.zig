const std = @import("std");
const Options = @import("cli.zig").Options;
const progress = @import("progress.zig");
const discovery = @import("discovery.zig");
const Receiver = @import("receiver.zig");

const App = @import("ui_model.zig").Model;

pub fn run(init: std.process.Init, options: Options) !void {
    const address = try std.Io.net.IpAddress.parse("127.0.0.1", options.gui_port);
    var server = try address.listen(init.io, .{ .reuse_address = @import("builtin").os.tag != .windows });
    defer server.deinit(init.io);
    var app = try App.init(init, options);
    defer app.deinit();
    try app.startReceiver();
    std.debug.print("GUI: http://127.0.0.1:{d}\nDownloads: {s}\nOpen this URL in your browser. Ctrl+C to stop.\n", .{ options.gui_port, app.output });
    while (true) {
        const stream = try server.accept(init.io);
        defer stream.close(init.io);
        handle(&app, stream) catch |err| {
            if (err == error.Canceled) return err;
            std.debug.print("GUI HTTP: {s}\n", .{@errorName(err)});
        };
    }
}

fn json(a: std.mem.Allocator, value: anytype) ![]const u8 {
    return std.json.Stringify.valueAlloc(a, value, .{ .emit_null_optional_fields = false });
}
fn handle(app: *App, stream: std.Io.net.Stream) !void {
    var arena: std.heap.ArenaAllocator = .init(app.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var read_buffer: [16384]u8 = undefined;
    var write_buffer: [4096]u8 = undefined;
    var reader = stream.reader(app.io, &read_buffer);
    var writer = stream.writer(app.io, &write_buffer);
    var server = std.http.Server.init(&reader.interface, &writer.interface);
    var request = try server.receiveHead();
    const host = try std.fmt.allocPrint(a, "127.0.0.1:{d}", .{app.options.gui_port});
    const origin = try std.fmt.allocPrint(a, "http://{s}", .{host});
    var host_ok = false;
    var origin_ok = false;
    var api_header = false;
    var headers = request.iterateHeaders();
    while (headers.next()) |header| {
        if (std.ascii.eqlIgnoreCase(header.name, "host")) host_ok = std.mem.eql(u8, header.value, host);
        if (std.ascii.eqlIgnoreCase(header.name, "origin")) origin_ok = std.mem.eql(u8, header.value, origin);
        if (std.ascii.eqlIgnoreCase(header.name, "x-zcp")) api_header = std.mem.eql(u8, header.value, "1");
    }
    if (!host_ok) return request.respond("Forbidden", .{ .status = .forbidden, .keep_alive = false });
    const target = request.head.target;
    if (std.mem.eql(u8, target, "/logo.png") and request.head.method == .GET) return request.respond(@import("brand").png, .{ .keep_alive = false, .extra_headers = &.{.{ .name = "Content-Type", .value = "image/png" }} });
    if (std.mem.eql(u8, target, "/") and request.head.method == .GET) {
        return request.respond(@embedFile("gui.html"), .{ .keep_alive = false, .extra_headers = &.{
            .{ .name = "Content-Type", .value = "text/html; charset=utf-8" },
            .{ .name = "Content-Security-Policy", .value = "default-src 'self'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'" },
        } });
    }
    if (!api_header or (request.head.method == .POST and !origin_ok)) return request.respond("Forbidden", .{ .status = .forbidden, .keep_alive = false });
    const body = route(app, a, request.head.method, target) catch |err| {
        const body = try json(a, .{ .@"error" = @errorName(err) });
        return request.respond(body, .{ .status = .bad_request, .keep_alive = false, .extra_headers = &.{ .{ .name = "Content-Type", .value = "application/json" }, .{ .name = "Cache-Control", .value = "no-store" } } });
    };
    try request.respond(body, .{ .keep_alive = false, .extra_headers = &.{ .{ .name = "Content-Type", .value = "application/json" }, .{ .name = "Cache-Control", .value = "no-store" } } });
}

fn parameter(a: std.mem.Allocator, target: []const u8, key: []const u8) ![]const u8 {
    const start = std.mem.indexOfScalar(u8, target, '?') orelse return error.MissingParameter;
    var parts = std.mem.splitScalar(u8, target[start + 1 ..], '&');
    while (parts.next()) |part| {
        const eq = std.mem.indexOfScalar(u8, part, '=') orelse continue;
        if (!std.mem.eql(u8, part[0..eq], key)) continue;
        const encoded = part[eq + 1 ..];
        var decoded = try a.alloc(u8, encoded.len);
        var i: usize = 0;
        var n: usize = 0;
        while (i < encoded.len) : (i += 1) {
            decoded[n] = if (encoded[i] == '%') blk: {
                if (i + 2 >= encoded.len) return error.InvalidEncoding;
                const byte = try std.fmt.parseInt(u8, encoded[i + 1 ..][0..2], 16);
                i += 2;
                break :blk byte;
            } else if (encoded[i] == '+') ' ' else encoded[i];
            if (decoded[n] == 0) return error.InvalidEncoding;
            n += 1;
        }
        return decoded[0..n];
    }
    return error.MissingParameter;
}

fn route(app: *App, a: std.mem.Allocator, method: std.http.Method, target: []const u8) ![]const u8 {
    const path = target[0 .. std.mem.indexOfScalar(u8, target, '?') orelse target.len];
    if (method == .GET and std.mem.eql(u8, path, "/api/status")) {
        return json(a, .{ .output = app.output, .send = progress.sending.snapshot(app.io), .receive = progress.receiving.snapshot(app.io), .sending = app.busy.load(.acquire), .listening = Receiver.listening.load(.acquire), .receive_error = app.receive_error.load(.acquire), .receive_error_message = app.receiveErrorText() });
    }
    if (method == .GET and std.mem.eql(u8, path, "/api/peers")) {
        var peers = try discovery.scan(app.io, app.options.port);
        const Entry = struct { endpoint: []const u8, hostname: []const u8, os: []const u8, label: []const u8 };
        var list: std.ArrayList(Entry) = .empty;
        var buffer: [512]u8 = undefined;
        for (peers.items[0..peers.len]) |*peer| try list.append(a, .{ .endpoint = try a.dupe(u8, peer.slice()), .hostname = try a.dupe(u8, peer.host()), .os = try a.dupe(u8, peer.operatingSystem()), .label = try a.dupe(u8, try peer.label(&buffer)) });
        return json(a, list.items);
    }
    if (method == .GET and std.mem.eql(u8, path, "/api/browse")) {
        const directory = try parameter(a, target, "path");
        var dir = try std.Io.Dir.cwd().openDir(app.io, directory, .{ .iterate = true });
        defer dir.close(app.io);
        const Entry = struct { name: []const u8, path: []const u8, directory: bool };
        var list: std.ArrayList(Entry) = .empty;
        var it = dir.iterate();
        while (try it.next(app.io)) |entry| {
            if (list.items.len >= 10000) return error.TooManyEntries;
            if (entry.kind != .directory and entry.kind != .file) continue;
            try list.append(a, .{ .name = try a.dupe(u8, entry.name), .path = try std.fs.path.join(a, &.{ directory, entry.name }), .directory = entry.kind == .directory });
        }
        return json(a, .{ .path = directory, .parent = std.fs.path.dirname(directory) orelse directory, .entries = list.items });
    }
    if (method == .POST and std.mem.eql(u8, path, "/api/receive")) {
        const directory = try parameter(a, target, "path");
        try app.setOutput(directory);
        return json(a, .{ .ok = true });
    }
    if (method == .POST and std.mem.eql(u8, path, "/api/send")) {
        const file = try parameter(a, target, "path");
        const endpoint = try parameter(a, target, "peer");
        const connections = try std.fmt.parseInt(u16, try parameter(a, target, "connections"), 10);
        try app.sendFile(file, endpoint, connections);
        return json(a, .{ .ok = true });
    }
    return error.UnknownRoute;
}
test "URL parameters decode unicode and reject NUL" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectEqualStrings("/tmp/日本 語", try parameter(arena.allocator(), "/?path=%2Ftmp%2F日本+語", "path"));
    try std.testing.expectError(error.InvalidEncoding, parameter(arena.allocator(), "/?path=%00", "path"));
    try std.testing.expectError(error.InvalidEncoding, parameter(arena.allocator(), "/?path=%", "path"));
    _ = @import("downloads.zig");
}
test "GUI filesystem picker lists directories and unicode files" {
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    try tmp.dir.createDir(io, "folder", .default_dir);
    const file = try tmp.dir.createFile(io, "日本 語.txt", .{});
    file.close(io);
    var buffer: [std.fs.max_path_bytes]u8 = undefined;
    const len = try tmp.dir.realPath(io, &buffer);
    var app: App = .{ .io = io, .allocator = std.testing.allocator, .options = .{}, .output = buffer[0..len] };
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const target = try std.fmt.allocPrint(a, "/api/browse?path={s}", .{app.output});
    const result = try route(&app, a, .GET, target);
    const parsed = try std.json.parseFromSlice(std.json.Value, a, result, .{});
    const entries = parsed.value.object.get("entries").?.array.items;
    try std.testing.expectEqual(@as(usize, 2), entries.len);
    var saw_file = false;
    var saw_directory = false;
    for (entries) |entry| {
        const name = entry.object.get("name").?.string;
        if (std.mem.eql(u8, name, "日本 語.txt")) saw_file = !entry.object.get("directory").?.bool;
        if (std.mem.eql(u8, name, "folder")) saw_directory = entry.object.get("directory").?.bool;
    }
    try std.testing.expect(saw_file and saw_directory);
    try std.testing.expectError(error.UnknownRoute, route(&app, a, .GET, "/api/send?path=test"));
    try std.testing.expectError(error.InvalidConnections, route(&app, a, .POST, "/api/send?path=test&peer=127.0.0.1%3A9000&connections=9"));
}
