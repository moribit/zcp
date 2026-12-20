const std = @import("std");
const Options = @import("cli.zig").Options;
const progress = @import("progress.zig");
const discovery = @import("discovery.zig");

// Owned by the UI thread. Workers only touch atomic fields and the peer mutex.
// Start tasks only after this value has reached its final address.
pub const Model = struct {
    io: std.Io,
    allocator: std.mem.Allocator,
    options: Options,
    output: []const u8,
    receiver: ?std.Io.Future(void) = null,
    sender: ?std.Io.Future(void) = null,
    scanner: ?std.Io.Future(void) = null,
    busy: std.atomic.Value(bool) = .init(false),
    receive_error: std.atomic.Value(bool) = .init(false),
    receive_error_code: std.atomic.Value(u16) = .init(0),
    scanning: std.atomic.Value(bool) = .init(false),
    scan_error: std.atomic.Value(u16) = .init(0),
    revision: std.atomic.Value(u64) = .init(0),
    peer_mutex: std.Io.Mutex = .init,
    peers: discovery.Peers = .{},

    pub fn init(process: std.process.Init, options: Options) !Model {
        const output = if (std.mem.eql(u8, options.output, ".")) try @import("downloads.zig").default(process) else try process.gpa.dupe(u8, options.output);
        errdefer process.gpa.free(output);
        if (!std.fs.path.isAbsolute(output)) return error.AbsolutePathRequired;
        try std.Io.Dir.cwd().createDirPath(process.io, output);
        return .{ .io = process.io, .allocator = process.gpa, .options = options, .output = output };
    }
    pub fn deinit(m: *Model) void {
        if (m.scanner) |*f| f.cancel(m.io);
        if (m.sender) |*f| f.cancel(m.io);
        if (m.receiver) |*f| f.cancel(m.io);
        m.allocator.free(m.output);
    }
    fn receive(m: *Model, options: Options) void {
        @import("receiver.zig").run(m.io, m.allocator, options) catch |err| {
            if (err != error.Canceled) {
                m.receive_error_code.store(@intFromError(err), .monotonic);
                m.receive_error.store(true, .release);
                std.debug.print("GUI receiver: {s}\n", .{@errorName(err)});
            }
        };
    }
    pub fn startReceiver(m: *Model) !void {
        var options = m.options;
        options.command = .receive;
        options.output = m.output;
        options.once = false;
        m.receive_error.store(false, .release);
        m.receive_error_code.store(0, .monotonic);
        m.receiver = try std.Io.concurrent(m.io, receive, .{ m, options });
    }
    pub fn setOutput(m: *Model, path: []const u8) !void {
        const phase = progress.receiving.phase.load(.acquire);
        if (phase == .transferring or phase == .finalizing) return error.ReceiverBusy;
        if (!std.fs.path.isAbsolute(path)) return error.AbsolutePathRequired;
        var dir = try std.Io.Dir.cwd().openDir(m.io, path, .{});
        dir.close(m.io);
        const owned = try m.allocator.dupe(u8, path);
        if (m.receiver) |*f| f.cancel(m.io);
        m.receiver = null;
        m.allocator.free(m.output);
        m.output = owned;
        try m.startReceiver();
    }
    fn send(m: *Model, options: Options) void {
        defer m.allocator.free(options.path);
        defer m.allocator.free(options.endpoint);
        defer m.busy.store(false, .release);
        @import("sender.zig").run(m.io, m.allocator, options) catch |err| {
            if (err != error.Canceled) std.debug.print("GUI sender: {s}\n", .{@errorName(err)});
        };
    }
    pub fn sendFile(m: *Model, path: []const u8, endpoint: []const u8, connections: u16) !void {
        if (m.busy.load(.acquire)) return error.SenderBusy;
        _ = try std.Io.net.IpAddress.parseLiteral(endpoint);
        if (connections < 1 or connections > 8) return error.InvalidConnections;
        if (path.len == 0) return error.MissingFile;
        if (m.sender) |*f| f.await(m.io);
        m.sender = null;
        var options: Options = .{};
        options.path = try m.allocator.dupe(u8, path);
        errdefer m.allocator.free(options.path);
        options.endpoint = try m.allocator.dupe(u8, endpoint);
        errdefer m.allocator.free(options.endpoint);
        options.connections = connections;
        options.resume_enabled = true;
        progress.sending.begin(m.io, 0);
        m.busy.store(true, .release);
        errdefer m.busy.store(false, .release);
        m.sender = try std.Io.concurrent(m.io, send, .{ m, options });
    }
    fn scan(m: *Model) void {
        defer m.scanning.store(false, .release);
        const found = discovery.scan(m.io, m.options.port) catch |err| {
            m.scan_error.store(@intFromError(err), .release);
            return;
        };
        m.peer_mutex.lockUncancelable(m.io);
        m.peers = found;
        m.peer_mutex.unlock(m.io);
        _ = m.revision.fetchAdd(1, .release);
    }
    pub fn startScan(m: *Model) !void {
        if (m.scanning.load(.acquire)) return;
        if (m.scanner) |*f| f.await(m.io);
        m.scanner = null;
        m.scan_error.store(0, .monotonic);
        m.scanning.store(true, .release);
        errdefer m.scanning.store(false, .release);
        m.scanner = try std.Io.concurrent(m.io, scan, .{m});
    }
    pub fn getPeers(m: *Model) discovery.Peers {
        m.peer_mutex.lockUncancelable(m.io);
        defer m.peer_mutex.unlock(m.io);
        return m.peers;
    }
    pub fn receiveErrorText(m: *Model) []const u8 {
        const code = m.receive_error_code.load(.acquire);
        return if (code == 0) "" else errorText(@as(anyerror, @errorFromInt(code)));
    }
};

pub fn progressText(buffer: []u8, state: *progress.State, io: std.Io) ![]const u8 {
    const s = state.snapshot(io);
    const phase: []const u8 = switch (s.phase) {
        .idle => return std.fmt.bufPrint(buffer, "待機中", .{}),
        .transferring => "転送中",
        .finalizing => "保存を確定中",
        .complete => "完了",
        .failed => "転送失敗",
    };
    const percent = percentage(state);
    return std.fmt.bufPrint(buffer, "{s}  {d:.1}%  {d:.2} / {d:.2} MiB  平均 {d:.1} MB/s  {d:.1}秒  再開 {d:.2} MiB  {s}", .{
        phase,           percent,           @as(f64, @floatFromInt(s.done)) / 1048576,    @as(f64, @floatFromInt(s.total)) / 1048576,
        s.mb_per_second, s.elapsed_seconds, @as(f64, @floatFromInt(s.skipped)) / 1048576, s.error_name,
    });
}
pub fn percentage(state: *progress.State) f64 {
    if (state.phase.load(.acquire) == .complete) return 100;
    const total = state.total.load(.monotonic);
    if (total == 0) return 0;
    return @min(99.9, @as(f64, @floatFromInt(state.done.load(.monotonic))) / @as(f64, @floatFromInt(total)) * 100);
}
pub fn errorText(err: anyerror) []const u8 {
    return switch (err) {
        error.ReceiverBusy => "受信中は保存先を変更できません。",
        error.SenderBusy => "送信が完了するまでお待ちください。",
        error.InvalidAddress, error.InvalidPort => "転送先を IP:PORT の形式で入力してください。",
        error.MissingFile => "送信するファイルを選択してください。",
        error.AddressInUse => "受信ポートは他のZCPなどで使用中です。他の受信処理を終了してください。",
        else => @errorName(err),
    };
}
test "native progress only reaches 100 after commit" {
    var state: progress.State = .{};
    state.begin(std.testing.io, 10);
    state.add(10);
    try std.testing.expect(percentage(&state) < 100);
    state.finish(std.testing.io);
    try std.testing.expectEqual(@as(f64, 100), percentage(&state));
    var buffer: [1024]u8 = undefined;
    const text = try progressText(&buffer, &state, std.testing.io);
    try std.testing.expect(std.mem.indexOf(u8, text, "完了") != null);
}
