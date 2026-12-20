const std = @import("std");
const Options = @import("cli.zig").Options;
pub const Phase = enum(u8) { idle, transferring, finalizing, complete, failed };
pub const State = struct {
    phase: std.atomic.Value(Phase) = .init(.idle),
    total: std.atomic.Value(u64) = .init(0),
    done: std.atomic.Value(u64) = .init(0),
    skipped: std.atomic.Value(u64) = .init(0),
    sequence: std.atomic.Value(u64) = .init(0),
    started: std.atomic.Value(i64) = .init(0),
    ended: std.atomic.Value(i64) = .init(0),
    error_code: std.atomic.Value(u16) = .init(0),
    pub fn begin(s: *State, io: std.Io, total: u64) void {
        s.done.store(0, .monotonic);
        s.skipped.store(0, .monotonic);
        s.total.store(total, .monotonic);
        s.started.store(@intCast(std.Io.Timestamp.now(io, .awake).nanoseconds), .monotonic);
        s.ended.store(0, .monotonic);
        s.error_code.store(0, .monotonic);
        _ = s.sequence.fetchAdd(1, .monotonic);
        s.phase.store(.transferring, .release);
    }
    pub fn add(s: *State, bytes: u64) void {
        _ = s.done.fetchAdd(bytes, .monotonic);
    }
    pub fn resumeBytes(s: *State, bytes: u64) void {
        _ = s.skipped.fetchAdd(bytes, .monotonic);
        s.add(bytes);
    }
    pub fn finish(s: *State, io: std.Io) void {
        s.ended.store(@intCast(std.Io.Timestamp.now(io, .awake).nanoseconds), .monotonic);
        s.phase.store(.complete, .release);
    }
    pub fn fail(s: *State, io: std.Io, err: anyerror) void {
        s.error_code.store(@intFromError(err), .monotonic);
        s.ended.store(@intCast(std.Io.Timestamp.now(io, .awake).nanoseconds), .monotonic);
        s.phase.store(.failed, .release);
    }
    pub fn snapshot(s: *State, io: std.Io) struct { phase: Phase, total: u64, done: u64, skipped: u64, sequence: u64, elapsed_seconds: f64, mb_per_second: f64, error_name: []const u8 } {
        const phase = s.phase.load(.acquire);
        const done = s.done.load(.monotonic);
        const skipped = s.skipped.load(.monotonic);
        const ended = s.ended.load(.monotonic);
        const now: i64 = @intCast(std.Io.Timestamp.now(io, .awake).nanoseconds);
        const seconds = @as(f64, @floatFromInt(@max(0, (if (ended == 0) now else ended) - s.started.load(.monotonic)))) / 1e9;
        const code = s.error_code.load(.monotonic);
        return .{ .phase = phase, .total = s.total.load(.monotonic), .done = done, .skipped = skipped, .sequence = s.sequence.load(.monotonic), .elapsed_seconds = if (phase == .idle) 0 else seconds, .mb_per_second = if (seconds > 0) @as(f64, @floatFromInt(done -| skipped)) / seconds / 1e6 else 0, .error_name = if (code == 0) "" else @errorName(@as(anyerror, @errorFromInt(code))) };
    }
};
pub var sending: State = .{};
pub var receiving: State = .{};
test "parallel byte totals, resume accounting and completion time" {
    const io = std.testing.io;
    var state: State = .{};
    state.begin(io, 1000);
    state.resumeBytes(200);
    state.add(300);
    state.add(500);
    const pending = state.snapshot(io);
    try std.testing.expectEqual(@as(u64, 1000), pending.done);
    try std.testing.expectEqual(@as(u64, 200), pending.skipped);
    try std.testing.expect(pending.phase == .transferring);
    state.finish(io);
    const complete = state.snapshot(io);
    try std.testing.expect(complete.phase == .complete);
    try std.testing.expectEqual(complete.elapsed_seconds, state.snapshot(io).elapsed_seconds);
    state.begin(io, 0);
    try std.testing.expectEqual(@as(u64, 0), state.snapshot(io).done);
    state.fail(io, error.DestinationExists);
    try std.testing.expectEqualStrings("DestinationExists", state.snapshot(io).error_name);
}
pub fn report(io: std.Io, start: std.Io.Timestamp, bytes: u64, skipped: u64, o: Options) void {
    const elapsed = @as(f64, @floatFromInt(start.durationTo(.now(io, .awake)).nanoseconds)) / 1e9;
    const seconds = @max(elapsed, 0.000000001);
    const amount: f64 = @floatFromInt(bytes);
    std.debug.print("Transferred: {d:.3} GiB\nElapsed:     {d:.6} s\nAverage:     {d:.2} MB/s ({d:.2} MiB/s)\nResumed:     {d} bytes\nBuffer:      {d} bytes x {d}; connections: {d}; I/O: {s}; integrity: {s}\nPayload RAM:  {d} bytes (payload pool; excludes runtime/kernel/cache)\n", .{ amount / 1073741824, elapsed, amount / seconds / 1e6, amount / seconds / 1048576, skipped, o.buffer_size, o.buffers, o.connections, @tagName(o.io_backend), if (o.integrity) "on" else "off", if (o.io_backend == .zero_copy) @as(u64, 0) else @as(u64, o.buffer_size) * o.buffers * o.connections });
}
