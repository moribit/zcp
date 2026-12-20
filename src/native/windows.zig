const std = @import("std");
const ui = @import("../ui_model.zig");
const progress = @import("../progress.zig");
const Options = @import("../cli.zig").Options;
const L = std.unicode.utf8ToUtf16LeStringLiteral;
const H = ?*anyopaque;
const Point = extern struct { x: i32, y: i32 };
const Rect = extern struct { left: i32, top: i32, right: i32, bottom: i32 };
const Proc = *const fn (H, u32, usize, isize) callconv(.winapi) isize;
const WindowClass = extern struct {
    size: u32 = @sizeOf(WindowClass),
    style: u32 = 0,
    proc: Proc,
    class_extra: i32 = 0,
    window_extra: i32 = 0,
    instance: H,
    icon: H = null,
    cursor: H = null,
    background: H = @ptrFromInt(6),
    menu_name: ?[*:0]const u16 = null,
    class_name: [*:0]const u16,
    small_icon: H = null,
};
const Message = extern struct { window: H, message: u32, wparam: usize, lparam: isize, time: u32, point: Point, private: u32 };
const CommonControls = extern struct { size: u32 = @sizeOf(CommonControls), classes: u32 = 0x20 };
const OpenFile = extern struct {
    size: u32 = @sizeOf(OpenFile),
    owner: H,
    instance: H = null,
    filter: ?[*:0]const u16 = null,
    custom_filter: ?[*]u16 = null,
    max_custom_filter: u32 = 0,
    filter_index: u32 = 0,
    file: [*]u16,
    max_file: u32,
    file_title: ?[*]u16 = null,
    max_file_title: u32 = 0,
    initial_dir: ?[*:0]const u16 = null,
    title: ?[*:0]const u16 = null,
    flags: u32,
    file_offset: u16 = 0,
    file_extension: u16 = 0,
    default_extension: ?[*:0]const u16 = null,
    custom_data: isize = 0,
    hook: ?*const anyopaque = null,
    template_name: ?[*:0]const u16 = null,
    reserved: H = null,
    reserved_word: u32 = 0,
    flags_ex: u32 = 0,
};
const BrowseInfo = extern struct {
    owner: H,
    root: ?*const anyopaque = null,
    display_name: [*]u16,
    title: [*:0]const u16,
    flags: u32 = 0x51,
    callback: ?*const fn (H, u32, isize, isize) callconv(.winapi) i32,
    param: isize,
    image: i32 = 0,
};
comptime {
    if (@sizeOf(usize) == 8) {
        std.debug.assert(@sizeOf(WindowClass) == 80);
        std.debug.assert(@sizeOf(Message) == 48);
        std.debug.assert(@sizeOf(OpenFile) == 152);
        std.debug.assert(@sizeOf(BrowseInfo) == 64);
    }
}
extern "user32" fn RegisterClassExW(*const WindowClass) callconv(.winapi) u16;
extern "user32" fn UnregisterClassW([*:0]const u16, H) callconv(.winapi) i32;
extern "user32" fn CreateWindowExW(u32, [*:0]const u16, [*:0]const u16, u32, i32, i32, i32, i32, H, H, H, H) callconv(.winapi) H;
extern "user32" fn DefWindowProcW(H, u32, usize, isize) callconv(.winapi) isize;
extern "user32" fn DestroyWindow(H) callconv(.winapi) i32;
extern "user32" fn ShowWindow(H, i32) callconv(.winapi) i32;
extern "user32" fn UpdateWindow(H) callconv(.winapi) i32;
extern "user32" fn GetMessageW(*Message, H, u32, u32) callconv(.winapi) i32;
extern "user32" fn TranslateMessage(*const Message) callconv(.winapi) i32;
extern "user32" fn DispatchMessageW(*const Message) callconv(.winapi) isize;
extern "user32" fn IsDialogMessageW(H, *Message) callconv(.winapi) i32;
extern "user32" fn PostQuitMessage(i32) callconv(.winapi) void;
extern "user32" fn SetTimer(H, usize, u32, H) callconv(.winapi) usize;
extern "user32" fn KillTimer(H, usize) callconv(.winapi) i32;
extern "user32" fn SendMessageW(H, u32, usize, isize) callconv(.winapi) isize;
extern "user32" fn SetWindowTextW(H, [*:0]const u16) callconv(.winapi) i32;
extern "user32" fn GetWindowTextLengthW(H) callconv(.winapi) i32;
extern "user32" fn GetWindowTextW(H, [*]u16, i32) callconv(.winapi) i32;
extern "user32" fn EnableWindow(H, i32) callconv(.winapi) i32;
extern "user32" fn LoadCursorW(H, [*:0]const u16) callconv(.winapi) H;
// MAKEINTRESOURCE values are tagged integers, not aligned string pointers.
extern "user32" fn LoadIconW(H, [*:0]align(1) const u16) callconv(.winapi) H;
extern "user32" fn LoadImageW(H, [*:0]align(1) const u16, u32, i32, i32, u32) callconv(.winapi) H;
extern "user32" fn DestroyIcon(H) callconv(.winapi) i32;
extern "user32" fn AdjustWindowRectEx(*Rect, u32, i32, u32) callconv(.winapi) i32;
extern "user32" fn MessageBoxW(H, [*:0]const u16, [*:0]const u16, u32) callconv(.winapi) i32;
extern "user32" fn SetProcessDPIAware() callconv(.winapi) i32;
extern "user32" fn GetDpiForSystem() callconv(.winapi) u32;
extern "gdi32" fn CreateFontW(i32, i32, i32, i32, i32, u32, u32, u32, u32, u32, u32, u32, u32, [*:0]const u16) callconv(.winapi) H;
extern "gdi32" fn DeleteObject(H) callconv(.winapi) i32;
extern "kernel32" fn GetModuleHandleW(?[*:0]const u16) callconv(.winapi) H;
extern "comctl32" fn InitCommonControlsEx(*const CommonControls) callconv(.winapi) i32;
extern "comdlg32" fn GetOpenFileNameW(*OpenFile) callconv(.winapi) i32;
extern "comdlg32" fn CommDlgExtendedError() callconv(.winapi) u32;
extern "shell32" fn SHBrowseForFolderW(*const BrowseInfo) callconv(.winapi) H;
extern "shell32" fn SHGetPathFromIDListEx(H, [*]u16, u32, u32) callconv(.winapi) i32;
extern "ole32" fn CoInitializeEx(H, u32) callconv(.winapi) i32;
extern "ole32" fn CoUninitialize() callconv(.winapi) void;
extern "ole32" fn CoTaskMemFree(H) callconv(.winapi) void;

const Window = struct {
    model: *ui.Model,
    window: H = null,
    instance: H,
    font: H,
    logo: H,
    dpi: i32,
    output: H = null,
    file: H = null,
    peer: H = null,
    peers: H = null,
    connections: H = null,
    send_button: H = null,
    output_button: H = null,
    scan_button: H = null,
    send_bar: H = null,
    receive_bar: H = null,
    send_text: H = null,
    receive_text: H = null,
    listener: H = null,
    notice: H = null,
    revision: u64 = std.math.maxInt(u64),
    ticks: usize = 0,
    peer_cache: @import("../discovery.zig").Peers = .{},

    fn scale(w: *Window, n: i32) i32 {
        return @divTrunc(n * w.dpi, 96);
    }
    fn control(w: *Window, class: [*:0]const u16, text: []const u8, flags: u32, id: usize, x: i32, y: i32, width: i32, height: i32) !H {
        const wide = try std.unicode.wtf8ToWtf16LeAllocZ(w.model.allocator, text);
        defer w.model.allocator.free(wide);
        const handle = CreateWindowExW(0, class, wide, 0x50000000 | flags, w.scale(x), w.scale(y), w.scale(width), w.scale(height), w.window, if (id == 0) null else @ptrFromInt(id), w.instance, null) orelse return error.NativeControlCreationFailed;
        _ = SendMessageW(handle, 0x30, @intFromPtr(w.font), 1);
        return handle;
    }
    fn setText(w: *Window, handle: H, text: []const u8) void {
        const wide = std.unicode.wtf8ToWtf16LeAllocZ(w.model.allocator, text) catch return;
        defer w.model.allocator.free(wide);
        _ = SetWindowTextW(handle, wide);
    }
    fn getText(w: *Window, handle: H) ![]u8 {
        const len = GetWindowTextLengthW(handle);
        if (len < 0 or len > 32767) return error.TextTooLong;
        const wide = try w.model.allocator.alloc(u16, @as(usize, @intCast(len)) + 1);
        defer w.model.allocator.free(wide);
        const n = GetWindowTextW(handle, wide.ptr, @intCast(wide.len));
        if (n < 0) return error.NativeReadFailed;
        return std.unicode.wtf16LeToWtf8Alloc(w.model.allocator, wide[0..@intCast(n)]);
    }
    fn comboAdd(w: *Window, handle: H, text: []const u8) void {
        const wide = std.unicode.wtf8ToWtf16LeAllocZ(w.model.allocator, text) catch return;
        defer w.model.allocator.free(wide);
        _ = SendMessageW(handle, 0x143, 0, @intCast(@intFromPtr(wide.ptr)));
    }
    fn layout(w: *Window) !void {
        const logo = try w.control(L("STATIC"), "", 0x203, 0, 24, 14, 40, 40);
        _ = SendMessageW(logo, 0x170, @intFromPtr(w.logo), 0);
        _ = try w.control(L("STATIC"), "zcp  ·  LANファイル転送", 0, 0, 78, 20, 736, 28);
        _ = try w.control(L("STATIC"), "受信先フォルダ", 0, 0, 24, 62, 790, 22);
        w.output = try w.control(L("EDIT"), w.model.output, 0x00810880, 10, 24, 90, 678, 28);
        w.output_button = try w.control(L("BUTTON"), "選択…", 0x10000, 1001, 716, 88, 110, 32);
        w.listener = try w.control(L("STATIC"), "受信を開始しています…", 0, 0, 24, 128, 790, 24);
        _ = try w.control(L("STATIC"), "LAN内の受信端末", 0, 0, 24, 165, 790, 22);
        w.peers = try w.control(L("COMBOBOX"), "", 0x00210203, 1005, 24, 194, 678, 240);
        w.comboAdd(w.peers, "受信端末を検索しています…");
        _ = SendMessageW(w.peers, 0x14e, 0, 0);
        w.scan_button = try w.control(L("BUTTON"), "再スキャン", 0x10000, 1004, 716, 192, 110, 32);
        _ = try w.control(L("STATIC"), "転送先アドレス（IP:PORT・直接入力可能）", 0, 0, 24, 236, 790, 22);
        w.peer = try w.control(L("EDIT"), "", 0x00810080, 11, 24, 264, 790, 28);
        _ = try w.control(L("STATIC"), "送信ファイル", 0, 0, 24, 306, 790, 22);
        w.file = try w.control(L("EDIT"), "", 0x00810080, 12, 24, 334, 678, 28);
        _ = try w.control(L("BUTTON"), "選択…", 0x10000, 1002, 716, 332, 110, 32);
        _ = try w.control(L("STATIC"), "並列接続数", 0, 0, 24, 385, 130, 22);
        w.connections = try w.control(L("COMBOBOX"), "", 0x10003, 13, 158, 380, 110, 150);
        for ([_][]const u8{ "1", "2", "4", "8" }) |n| w.comboAdd(w.connections, n);
        _ = SendMessageW(w.connections, 0x14e, 0, 0);
        w.send_button = try w.control(L("BUTTON"), "ファイルを送信", 0x10001, 1003, 626, 376, 200, 34);
        _ = try w.control(L("STATIC"), "並列化の効果は回線・ディスクに依存します。再開時は前回と同じ接続数を選択してください。", 0, 0, 24, 423, 790, 34);
        _ = try w.control(L("STATIC"), "送信", 0, 0, 24, 466, 100, 22);
        w.send_bar = try w.control(L("msctls_progress32"), "", 1, 0, 24, 492, 790, 16);
        _ = SendMessageW(w.send_bar, 0x406, 0, 1000);
        w.send_text = try w.control(L("STATIC"), "待機中", 0, 0, 24, 514, 790, 42);
        _ = try w.control(L("STATIC"), "受信", 0, 0, 24, 562, 100, 22);
        w.receive_bar = try w.control(L("msctls_progress32"), "", 1, 0, 24, 588, 790, 16);
        _ = SendMessageW(w.receive_bar, 0x406, 0, 1000);
        w.receive_text = try w.control(L("STATIC"), "待機中", 0, 0, 24, 610, 790, 42);
        w.notice = try w.control(L("STATIC"), "", 0, 0, 24, 660, 790, 40);
        _ = try w.control(L("STATIC"), "信頼できるLANで使用してください。暗号化・認証はありません。画面を閉じると転送を中断して終了します。", 0, 0, 24, 710, 790, 40);
    }
    fn choose(w: *Window, directory: bool) !void {
        var path: [32768]u16 = @splat(0);
        const initial = try std.unicode.wtf8ToWtf16LeAllocZ(w.model.allocator, w.model.output);
        defer w.model.allocator.free(initial);
        if (directory) {
            var display: [260]u16 = @splat(0);
            const browse: BrowseInfo = .{ .owner = w.window, .display_name = &display, .title = L("受信先フォルダを選択"), .callback = &browseCallback, .param = @intCast(@intFromPtr(initial.ptr)) };
            const pidl = SHBrowseForFolderW(&browse) orelse return;
            defer CoTaskMemFree(pidl);
            if (SHGetPathFromIDListEx(pidl, &path, path.len, 0) == 0) return error.FolderSelectionFailed;
        } else {
            var dialog: OpenFile = .{ .owner = w.window, .file = &path, .max_file = path.len, .initial_dir = initial, .title = L("送信ファイルを選択"), .flags = 0x8180c };
            if (GetOpenFileNameW(&dialog) == 0) {
                if (CommDlgExtendedError() != 0) return error.FileSelectionFailed;
                return;
            }
        }
        const utf8 = try std.unicode.wtf16LeToWtf8Alloc(w.model.allocator, std.mem.sliceTo(&path, 0));
        defer w.model.allocator.free(utf8);
        if (directory) {
            try w.model.setOutput(utf8);
            w.setText(w.output, w.model.output);
            w.setText(w.notice, "保存先を変更しました。");
        } else w.setText(w.file, utf8);
    }
    fn action(w: *Window, id: u16, notification: u16) !void {
        if (id == 1005 and notification == 1) {
            const index = SendMessageW(w.peers, 0x147, 0, 0);
            if (index > 0 and index <= w.peer_cache.len) w.setText(w.peer, w.peer_cache.items[@intCast(index - 1)].slice());
            return;
        }
        if (notification != 0) return;
        switch (id) {
            1001 => try w.choose(true),
            1002 => try w.choose(false),
            1003 => {
                const file = try w.getText(w.file);
                defer w.model.allocator.free(file);
                const peer = try w.getText(w.peer);
                defer w.model.allocator.free(peer);
                const index = SendMessageW(w.connections, 0x147, 0, 0);
                const count: u16 = switch (index) {
                    1 => 2,
                    2 => 4,
                    3 => 8,
                    else => 1,
                };
                try w.model.sendFile(file, peer, count);
                w.setText(w.notice, "送信を開始しました。");
            },
            1004 => try w.model.startScan(),
            else => {},
        }
    }
    fn tick(w: *Window) void {
        var buffer: [2048]u8 = undefined;
        w.setText(w.send_text, ui.progressText(&buffer, &progress.sending, w.model.io) catch "進捗エラー");
        w.setText(w.receive_text, ui.progressText(&buffer, &progress.receiving, w.model.io) catch "進捗エラー");
        _ = SendMessageW(w.send_bar, 0x402, @intFromFloat(ui.percentage(&progress.sending) * 10), 0);
        _ = SendMessageW(w.receive_bar, 0x402, @intFromFloat(ui.percentage(&progress.receiving) * 10), 0);
        _ = EnableWindow(w.send_button, @intFromBool(!w.model.busy.load(.acquire)));
        const phase = progress.receiving.phase.load(.acquire);
        _ = EnableWindow(w.output_button, @intFromBool(phase != .transferring and phase != .finalizing));
        _ = EnableWindow(w.scan_button, @intFromBool(!w.model.scanning.load(.acquire)));
        if (w.model.receive_error.load(.acquire)) {
            const code = w.model.receive_error_code.load(.monotonic);
            w.setText(w.listener, std.fmt.bufPrint(&buffer, "受信を開始できません: {s}（ポート・保存先を確認してください）", .{@errorName(@as(anyerror, @errorFromInt(code)))}) catch "受信エラー");
        } else w.setText(w.listener, if (@import("../receiver.zig").listening.load(.acquire)) "受信待ち · LAN内から検出できます" else "受信を開始しています…");
        const revision = w.model.revision.load(.acquire);
        if (revision != w.revision and !w.model.scanning.load(.acquire)) {
            const selected = if (SendMessageW(w.peers, 0x147, 0, 0) > 0) w.getText(w.peers) catch null else null;
            defer if (selected) |text| w.model.allocator.free(text);
            _ = SendMessageW(w.peers, 0x14b, 0, 0);
            var peers = w.model.getPeers();
            w.peer_cache = peers;
            w.comboAdd(w.peers, if (peers.len == 0) "受信端末が見つかりません（直接入力も可能）" else "検出した端末を選択");
            var selected_index: usize = 0;
            var label_buffer: [512]u8 = undefined;
            for (peers.items[0..peers.len], 1..) |*peer, index| {
                const label = peer.label(&label_buffer) catch peer.slice();
                w.comboAdd(w.peers, label);
                if (selected) |text| {
                    if (std.mem.eql(u8, text, label)) selected_index = index;
                }
            }
            _ = SendMessageW(w.peers, 0x14e, selected_index, 0);
            w.revision = revision;
        }
        const scan_error = w.model.scan_error.load(.acquire);
        if (scan_error != 0) w.setText(w.notice, std.fmt.bufPrint(&buffer, "スキャン失敗: {s}", .{@errorName(@as(anyerror, @errorFromInt(scan_error)))}) catch "スキャン失敗");
        w.ticks += 1;
        if (w.ticks % 40 == 0) w.model.startScan() catch |err| w.setText(w.notice, ui.errorText(err));
    }
};
var current: ?*Window = null;
fn browseCallback(window: H, message: u32, _: isize, data: isize) callconv(.winapi) i32 {
    if (message == 1) _ = SendMessageW(window, 0x467, 1, data);
    return 0;
}
fn windowProc(window: H, message: u32, wp: usize, lp: isize) callconv(.winapi) isize {
    switch (message) {
        // Keep Enter directed at Send and avoid IDOK/IDCANCEL collisions.
        0x400 => return 0x534b0000 | 1003, // DM_GETDEFID / DC_HASDEFID
        0x111 => {
            if (current) |w| w.action(@truncate(wp), @truncate(wp >> 16)) catch |err| w.setText(w.notice, ui.errorText(err));
            return 0;
        },
        0x113 => {
            if (current) |w| w.tick();
            return 0;
        },
        0x10 => {
            _ = DestroyWindow(window);
            return 0;
        },
        2 => {
            PostQuitMessage(0);
            return 0;
        },
        else => return DefWindowProcW(window, message, wp, lp),
    }
}
pub fn run(init: std.process.Init, options: Options) !void {
    _ = SetProcessDPIAware();
    if (CoInitializeEx(null, 2) < 0) return error.ComInitializationFailed;
    defer CoUninitialize();
    const controls: CommonControls = .{};
    if (InitCommonControlsEx(&controls) == 0) return error.NativeControlInitializationFailed;
    var model = try ui.Model.init(init, options);
    defer model.deinit();
    const instance = GetModuleHandleW(null);
    const class: WindowClass = .{ .proc = &windowProc, .instance = instance, .class_name = L("ZcpDesktopWindow"), .cursor = LoadCursorW(null, @ptrFromInt(32512)), .icon = LoadIconW(instance, @ptrFromInt(1)), .small_icon = LoadIconW(instance, @ptrFromInt(1)) };
    if (RegisterClassExW(&class) == 0) return error.NativeClassCreationFailed;
    defer _ = UnregisterClassW(class.class_name, instance);
    const dpi: i32 = @intCast(GetDpiForSystem());
    const font = CreateFontW(-@divTrunc(14 * dpi, 96), 0, 0, 0, 400, 0, 0, 0, 1, 0, 0, 5, 0, L("Segoe UI")) orelse return error.NativeFontCreationFailed;
    defer _ = DeleteObject(font);
    const logo = LoadImageW(instance, @ptrFromInt(1), 1, @divTrunc(36 * dpi, 96), @divTrunc(36 * dpi, 96), 0) orelse return error.NativeIconCreationFailed;
    defer _ = DestroyIcon(logo);
    var w: Window = .{ .model = &model, .instance = instance, .font = font, .logo = logo, .dpi = dpi };
    current = &w;
    defer current = null;
    const style: u32 = 0xca0000;
    var frame: Rect = .{ .left = 0, .top = 0, .right = w.scale(850), .bottom = w.scale(770) };
    if (AdjustWindowRectEx(&frame, style, 0, 0) == 0) return error.NativeWindowCreationFailed;
    w.window = CreateWindowExW(0, class.class_name, L("ZCP — LANファイル転送"), style, std.math.minInt(i32), std.math.minInt(i32), frame.right - frame.left, frame.bottom - frame.top, null, null, instance, null) orelse return error.NativeWindowCreationFailed;
    defer _ = DestroyWindow(w.window);
    try w.layout();
    try model.startReceiver();
    model.startScan() catch |err| w.setText(w.notice, ui.errorText(err));
    if (SetTimer(w.window, 1, 250, null) == 0) return error.NativeTimerCreationFailed;
    defer _ = KillTimer(w.window, 1);
    _ = ShowWindow(w.window, 5);
    _ = UpdateWindow(w.window);
    var message: Message = undefined;
    while (true) {
        const result = GetMessageW(&message, null, 0, 0);
        if (result == -1) return error.NativeMessageFailed;
        if (result == 0) break;
        if (IsDialogMessageW(w.window, &message) == 0) {
            _ = TranslateMessage(&message);
            _ = DispatchMessageW(&message);
        }
    }
}
pub fn fatal(text: []const u8) void {
    const wide = std.unicode.wtf8ToWtf16LeAllocZ(std.heap.page_allocator, text) catch return;
    defer std.heap.page_allocator.free(wide);
    _ = MessageBoxW(null, wide, L("ZCP"), 0x10);
}
