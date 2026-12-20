const std = @import("std");

// Parse xdg-user-dirs without invoking a shell or expanding arbitrary variables.
pub fn parseXdg(allocator: std.mem.Allocator, text: []const u8, home: []const u8) !?[]const u8 {
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t\r");
        const prefix = "XDG_DOWNLOAD_DIR=";
        if (!std.mem.startsWith(u8, trimmed, prefix)) continue;
        const value = std.mem.trim(u8, trimmed[prefix.len..], " \t");
        if (value.len < 2 or value[0] != '"' or value[value.len - 1] != '"') continue;
        const inner = value[1 .. value.len - 1];
        if (std.mem.indexOfScalar(u8, inner, '\\') != null or std.mem.indexOfScalar(u8, inner, '`') != null) continue;
        for ([_][]const u8{ "$HOME", "${HOME}" }) |variable| {
            if (std.mem.eql(u8, inner, variable)) return try allocator.dupe(u8, home);
            if (std.mem.startsWith(u8, inner, variable) and inner.len > variable.len and inner[variable.len] == '/') {
                const suffix = inner[variable.len..];
                if (std.mem.indexOfScalar(u8, suffix, '$') != null) continue;
                return try std.fmt.allocPrint(allocator, "{s}{s}", .{ home, suffix });
            }
        }
        if (std.fs.path.isAbsolute(inner) and std.mem.indexOfScalar(u8, inner, '$') == null) return try allocator.dupe(u8, inner);
    }
    return null;
}
pub fn default(init: std.process.Init) ![]const u8 {
    const a = init.gpa;
    const env = init.environ_map;
    if (@import("builtin").os.tag == .windows) {
        if (try windowsDownloads(a, env)) |path| return path;
    }
    const home = env.get(if (@import("builtin").os.tag == .windows) "USERPROFILE" else "HOME") orelse return error.HomeDirectoryUnavailable;
    if (@import("builtin").os.tag == .linux) {
        const config = if (env.get("XDG_CONFIG_HOME")) |dir| try std.fs.path.join(a, &.{ dir, "user-dirs.dirs" }) else try std.fs.path.join(a, &.{ home, ".config", "user-dirs.dirs" });
        defer a.free(config);
        var buffer: [16384]u8 = undefined;
        if (std.Io.Dir.cwd().readFile(init.io, config, &buffer)) |text| {
            if (try parseXdg(a, text, home)) |path| return path;
        } else |_| {}
    }
    return std.fs.path.join(a, &.{ home, "Downloads" });
}

// Read the user's redirected Downloads known-folder path using std's Windows
// bindings. This also handles Downloads moved onto another drive or OneDrive.
fn windowsDownloads(a: std.mem.Allocator, env: *std.process.Environ.Map) !?[]const u8 {
    const w = std.os.windows;
    const L = std.unicode.utf8ToUtf16LeStringLiteral;
    const access: w.ACCESS_MASK = .{ .SPECIFIC = .{ .KEY = .{ .QUERY_VALUE = true, .ENUMERATE_SUB_KEYS = true } } };
    var current: w.HANDLE = undefined;
    if (w.ntdll.RtlOpenCurrentUser(access, &current) != .SUCCESS) return null;
    defer w.CloseHandle(current);
    const attr: w.OBJECT.ATTRIBUTES = .{
        .RootDirectory = current,
        .Attributes = .{},
        .ObjectName = @constCast(&w.UNICODE_STRING.init(L("Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\User Shell Folders"))),
        .SecurityDescriptor = null,
        .SecurityQualityOfService = null,
    };
    var key: w.HANDLE = undefined;
    if (w.ntdll.NtOpenKeyEx(&key, access, &attr, .{}) != .SUCCESS) return null;
    defer w.CloseHandle(key);
    var buffer: [65536 + 32]u8 align(@alignOf(w.KEY.VALUE.PARTIAL_INFORMATION)) = undefined;
    var len: w.ULONG = undefined;
    const name = w.UNICODE_STRING.init(L("{374DE290-123F-4565-9164-39C4925E467B}"));
    if (w.ntdll.NtQueryValueKey(key, &name, .Partial, &buffer, buffer.len, &len) != .SUCCESS) return null;
    const info: *const w.KEY.VALUE.PARTIAL_INFORMATION = @ptrCast(&buffer);
    if ((info.Type != .SZ and info.Type != .EXPAND_SZ) or info.DataLength % 2 != 0 or info.DataLength > buffer.len - @offsetOf(w.KEY.VALUE.PARTIAL_INFORMATION, "Data")) return null;
    const wide = @as([*]const u16, @ptrCast(@alignCast(info.data())))[0 .. info.DataLength / 2];
    const text = try std.unicode.wtf16LeToWtf8Alloc(a, std.mem.trimEnd(u16, wide, &.{0}));
    defer a.free(text);
    const expanded = (try expandWindows(a, text, env)) orelse return null;
    if (!std.fs.path.isAbsolute(expanded)) {
        a.free(expanded);
        return null;
    }
    return expanded;
}

fn expandWindows(a: std.mem.Allocator, text: []const u8, env: *std.process.Environ.Map) !?[]const u8 {
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(a);
    var i: usize = 0;
    while (i < text.len) {
        if (text[i] != '%') {
            try out.append(a, text[i]);
            i += 1;
            continue;
        }
        const end = std.mem.indexOfScalarPos(u8, text, i + 1, '%') orelse return null;
        const value = env.get(text[i + 1 .. end]) orelse return null;
        try out.appendSlice(a, value);
        i = end + 1;
    }
    return try out.toOwnedSlice(a);
}

test "Windows redirected download path expands environment without a shell" {
    const a = std.testing.allocator;
    var env: std.process.Environ.Map = .init(a);
    defer env.deinit();
    try env.put("USERPROFILE", "C:\\Users\\test");
    const path = (try expandWindows(a, "%USERPROFILE%\\OneDrive\\Downloads", &env)).?;
    defer a.free(path);
    try std.testing.expectEqualStrings("C:\\Users\\test\\OneDrive\\Downloads", path);
    try std.testing.expectEqual(@as(?[]const u8, null), try expandWindows(a, "%UNKNOWN%\\Downloads", &env));
}
test "XDG download folder including localized paths" {
    const a = std.testing.allocator;
    const value = (try parseXdg(a, "# comment\nXDG_DOWNLOAD_DIR=\"$HOME/ダウンロード\"\n", "/home/test")).?;
    defer a.free(value);
    try std.testing.expectEqualStrings("/home/test/ダウンロード", value);
    try std.testing.expectEqual(@as(?[]const u8, null), try parseXdg(a, "XDG_DOWNLOAD_DIR=\"$(evil)\"", "/home/test"));
}
