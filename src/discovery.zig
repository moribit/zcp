const std = @import("std");
const net = std.Io.net;
const query = "ZCP-DISCOVER-1";
const reply = "ZCP-HERE-1";
const query_v2 = "ZCP-DISCOVER-2";
const reply_v2 = "ZCP-HERE-2";
pub const Peer = struct {
    text: [80]u8 = undefined,
    len: usize = 0,
    hostname: [255]u8 = undefined,
    hostname_len: usize = 0,
    os: [32]u8 = undefined,
    os_len: usize = 0,
    pub fn slice(p: *const Peer) []const u8 {
        return p.text[0..p.len];
    }
    pub fn host(p: *const Peer) []const u8 {
        return p.hostname[0..p.hostname_len];
    }
    pub fn operatingSystem(p: *const Peer) []const u8 {
        return p.os[0..p.os_len];
    }
    pub fn label(p: *const Peer, buffer: []u8) ![]const u8 {
        if (p.hostname_len == 0 and p.os_len == 0) return std.fmt.bufPrint(buffer, "{s}", .{p.slice()});
        return std.fmt.bufPrint(buffer, "{s} · {s} · {s}", .{ if (p.hostname_len == 0) "ホスト名不明" else p.host(), if (p.os_len == 0) "OS不明" else p.operatingSystem(), p.slice() });
    }
};
pub const Peers = struct {
    items: [128]Peer = undefined,
    len: usize = 0,
    fn add(peers: *Peers, address: net.IpAddress, packet: []const u8) !void {
        const peer = try decode(address, packet);
        for (peers.items[0..peers.len]) |*existing| {
            if (std.mem.eql(u8, existing.slice(), peer.slice())) {
                if (peer.hostname_len != 0 or peer.os_len != 0) existing.* = peer;
                return;
            }
        }
        if (peers.len < peers.items.len) {
            peers.items[peers.len] = peer;
            peers.len += 1;
        }
    }
};
pub fn osName() []const u8 {
    return switch (@import("builtin").os.tag) {
        .macos => "macOS",
        .windows => "Windows",
        .linux => "Linux",
        else => @tagName(@import("builtin").os.tag),
    };
}
fn validText(text: []const u8) bool {
    if (!std.unicode.utf8ValidateSlice(text)) return false;
    for (text) |c| if (c < 32 or c == 127) return false;
    return true;
}
fn localHost(buffer: *[255]u8) []const u8 {
    var temporary: [768]u8 = undefined;
    const value = if (@import("builtin").os.tag == .windows) blk: {
        var wide: [256]u16 = undefined;
        var length: u32 = wide.len;
        if (GetComputerNameExW(1, &wide, &length) == 0) return "";
        const n = std.unicode.utf16LeToUtf8(&temporary, wide[0..length]) catch return "";
        break :blk temporary[0..n];
    } else blk: {
        var name: [std.posix.HOST_NAME_MAX]u8 = undefined;
        const hostname = std.posix.gethostname(&name) catch return "";
        @memcpy(temporary[0..hostname.len], hostname);
        break :blk temporary[0..hostname.len];
    };
    if (!validText(value)) return "";
    var n = @min(value.len, buffer.len);
    while (n > 0 and !std.unicode.utf8ValidateSlice(value[0..n])) n -= 1;
    @memcpy(buffer[0..n], value[0..n]);
    return buffer[0..n];
}
extern "kernel32" fn GetComputerNameExW(u32, [*]u16, *u32) callconv(.winapi) i32;
fn encode(hostname: []const u8, os: []const u8, buffer: []u8) ![]const u8 {
    if (hostname.len > 255 or os.len > 32 or !validText(hostname) or !validText(os)) return error.InvalidDiscoveryText;
    const size = reply_v2.len + 2 + hostname.len + os.len;
    if (buffer.len < size) return error.NoSpaceLeft;
    @memcpy(buffer[0..reply_v2.len], reply_v2);
    buffer[reply_v2.len] = @intCast(hostname.len);
    buffer[reply_v2.len + 1] = @intCast(os.len);
    @memcpy(buffer[reply_v2.len + 2 ..][0..hostname.len], hostname);
    @memcpy(buffer[reply_v2.len + 2 + hostname.len ..][0..os.len], os);
    return buffer[0..size];
}
fn decode(address: net.IpAddress, packet: []const u8) !Peer {
    var peer: Peer = .{};
    peer.len = (try std.fmt.bufPrint(&peer.text, "{f}", .{address})).len;
    if (std.mem.eql(u8, packet, reply)) return peer;
    if (packet.len < reply_v2.len + 2 or !std.mem.startsWith(u8, packet, reply_v2)) return error.InvalidDiscoveryPacket;
    peer.hostname_len = packet[reply_v2.len];
    peer.os_len = packet[reply_v2.len + 1];
    if (peer.os_len > peer.os.len or packet.len != reply_v2.len + 2 + peer.hostname_len + peer.os_len) return error.InvalidDiscoveryPacket;
    const hostname = packet[reply_v2.len + 2 ..][0..peer.hostname_len];
    const os = packet[reply_v2.len + 2 + peer.hostname_len ..];
    if (!validText(hostname) or !validText(os)) return error.InvalidDiscoveryText;
    @memcpy(peer.hostname[0..peer.hostname_len], hostname);
    @memcpy(peer.os[0..peer.os_len], os);
    return peer;
}

// UDP uses the same port as the TCP receiver. No probing of unrelated services.
pub fn announce(io: std.Io, bind: []const u8, port: u16) void {
    const address = net.IpAddress.parse(bind, port) catch return;
    const socket = address.bind(io, .{ .mode = .dgram, .protocol = .udp }) catch |err| {
        std.debug.print("discovery: {s}\n", .{@errorName(err)});
        return;
    };
    defer socket.close(io);
    respond(io, socket) catch {};
}

pub fn respond(io: std.Io, socket: net.Socket) !void {
    var host_buffer: [255]u8 = undefined;
    var response_buffer: [512]u8 = undefined;
    const response = try encode(localHost(&host_buffer), osName(), &response_buffer);
    var buffer: [512]u8 = undefined;
    while (true) {
        const message = try socket.receive(io, &buffer);
        const packet = buffer[0..message.data.len];
        const answer = if (std.mem.eql(u8, packet, query_v2)) response else if (std.mem.eql(u8, packet, query)) reply else continue;
        socket.send(io, &message.from, answer) catch |err| {
            if (err == error.Canceled) return err;
        };
    }
}
pub fn scan(io: std.Io, port: u16) !Peers {
    const address: net.IpAddress = .{ .ip4 = .unspecified(0) };
    const socket = try address.bind(io, .{ .mode = .dgram, .protocol = .udp, .allow_broadcast = true });
    defer socket.close(io);
    // Threaded's Batch/operateTimeout does not support Windows datagram I/O.
    // A cancellable receive task and Io.sleep provide the same bounded scan
    // using the portable concurrent API, without OS-specific socket bindings.
    const Collector = struct {
        socket: net.Socket,
        peers: Peers = .{},
        port: u16,
        err: ?anyerror = null,
        fn run(c: *@This(), task_io: std.Io) void {
            var buffer: [512]u8 = undefined;
            while (true) {
                const message = c.socket.receive(task_io, &buffer) catch |err| {
                    if (err != error.Canceled) c.err = err;
                    return;
                };
                if (message.from.getPort() != c.port or message.flags.trunc) continue;
                c.peers.add(message.from, message.data) catch continue;
            }
        }
    };
    var collector: Collector = .{ .socket = socket, .port = port };
    var task = try std.Io.concurrent(io, Collector.run, .{ &collector, io });
    defer task.cancel(io);
    for ([_][]const u8{ "255.255.255.255", "127.0.0.1" }) |target| {
        const dest = try net.IpAddress.parse(target, port);
        for ([_][]const u8{ query_v2, query }) |request| socket.send(io, &dest, request) catch |err| {
            if (err == error.Canceled) return err;
        };
    }
    try std.Io.sleep(io, .fromMilliseconds(1200), .awake);
    task.cancel(io);
    if (collector.err) |err| return err;
    return collector.peers;
}
test "discovery metadata is bounded, unicode-safe and backwards compatible" {
    const address: net.IpAddress = .{ .ip4 = .loopback(9000) };
    var buffer: [512]u8 = undefined;
    const packet = try encode("日本語-host", "macOS", &buffer);
    const peer = try decode(address, packet);
    try std.testing.expectEqualStrings("日本語-host", peer.host());
    try std.testing.expectEqualStrings("macOS", peer.operatingSystem());
    try std.testing.expectError(error.InvalidDiscoveryPacket, decode(address, packet[0 .. packet.len - 1]));
    try std.testing.expectError(error.InvalidDiscoveryText, encode("bad\nhost", "Linux", &buffer));
    var peers: Peers = .{};
    try peers.add(address, packet);
    try peers.add(address, reply);
    try std.testing.expectEqual(@as(usize, 1), peers.len);
    try std.testing.expectEqualStrings("日本語-host", peers.items[0].host());
    try std.testing.expectEqual(@as(usize, 0), (try decode(address, reply)).hostname_len);
}
