const std = @import("std");
const ui = @import("../ui_model.zig");
const progress = @import("../progress.zig");
const Options = @import("../cli.zig").Options;

// AppKit is an OS framework. Objective-C dispatch is declared directly in Zig;
// no Objective-C source, SDK headers, third-party bindings or webview are used.
const Id = ?*anyopaque;
const Sel = *anyopaque;
const Point = extern struct { x: f64, y: f64 };
const Size = extern struct { width: f64, height: f64 };
const Rect = extern struct { origin: Point, size: Size };
extern "objc" fn objc_getClass([*:0]const u8) Id;
extern "objc" fn sel_registerName([*:0]const u8) Sel;
extern "objc" fn objc_msgSend() callconv(.c) void;
extern "objc" fn objc_allocateClassPair(Id, [*:0]const u8, usize) Id;
extern "objc" fn objc_registerClassPair(Id) void;
extern "objc" fn class_addMethod(Id, Sel, *const anyopaque, [*:0]const u8) bool;
const yes: i8 = 1;
const no: i8 = 0;

fn m0(comptime R: type, object: Id, name: [:0]const u8) R {
    return @as(*const fn (Id, Sel) callconv(.c) R, @ptrCast(&objc_msgSend))(object, sel_registerName(name));
}
fn m1(comptime R: type, object: Id, name: [:0]const u8, a: anytype) R {
    return @as(*const fn (Id, Sel, @TypeOf(a)) callconv(.c) R, @ptrCast(&objc_msgSend))(object, sel_registerName(name), a);
}
fn m2(comptime R: type, object: Id, name: [:0]const u8, a: anytype, b: anytype) R {
    return @as(*const fn (Id, Sel, @TypeOf(a), @TypeOf(b)) callconv(.c) R, @ptrCast(&objc_msgSend))(object, sel_registerName(name), a, b);
}
fn m3(comptime R: type, object: Id, name: [:0]const u8, a: anytype, b: anytype, c: anytype) R {
    return @as(*const fn (Id, Sel, @TypeOf(a), @TypeOf(b), @TypeOf(c)) callconv(.c) R, @ptrCast(&objc_msgSend))(object, sel_registerName(name), a, b, c);
}
fn m4(comptime R: type, object: Id, name: [:0]const u8, a: anytype, b: anytype, c: anytype, d: anytype) R {
    return @as(*const fn (Id, Sel, @TypeOf(a), @TypeOf(b), @TypeOf(c), @TypeOf(d)) callconv(.c) R, @ptrCast(&objc_msgSend))(object, sel_registerName(name), a, b, c, d);
}
fn m5(comptime R: type, object: Id, name: [:0]const u8, a: anytype, b: anytype, c: anytype, d: anytype, e: anytype) R {
    return @as(*const fn (Id, Sel, @TypeOf(a), @TypeOf(b), @TypeOf(c), @TypeOf(d), @TypeOf(e)) callconv(.c) R, @ptrCast(&objc_msgSend))(object, sel_registerName(name), a, b, c, d, e);
}
fn string(text: []const u8) Id {
    const value = m3(Id, m0(Id, objc_getClass("NSString"), "alloc"), "initWithBytes:length:encoding:", text.ptr, text.len, @as(usize, 4));
    return m0(Id, value, "autorelease");
}
fn rect(x: f64, y: f64, width: f64, height: f64) Rect {
    return .{ .origin = .{ .x = x, .y = y }, .size = .{ .width = width, .height = height } };
}
fn create(class: [*:0]const u8, frame: Rect) Id {
    return m1(Id, m0(Id, objc_getClass(class), "alloc"), "initWithFrame:", frame);
}
fn setText(view: Id, text: []const u8) void {
    m1(void, view, "setStringValue:", string(text));
}
fn getText(view: Id) []const u8 {
    return std.mem.span(m0([*:0]const u8, m0(Id, view, "stringValue"), "UTF8String"));
}

const Window = struct {
    model: *ui.Model,
    application: Id,
    window: Id,
    delegate: Id,
    output: Id = null,
    file: Id = null,
    peer: Id = null,
    peers: Id = null,
    connections: Id = null,
    send_button: Id = null,
    output_button: Id = null,
    scan_button: Id = null,
    send_bar: Id = null,
    receive_bar: Id = null,
    send_text: Id = null,
    receive_text: Id = null,
    listener: Id = null,
    notice: Id = null,
    revision: u64 = std.math.maxInt(u64),
    ticks: usize = 0,
    peer_cache: @import("../discovery.zig").Peers = .{},

    fn add(w: *Window, view: Id) Id {
        m1(void, m0(Id, w.window, "contentView"), "addSubview:", view);
        _ = m0(Id, view, "autorelease");
        return view;
    }
    fn label(w: *Window, text: []const u8, frame: Rect) Id {
        const view = create("NSTextField", frame);
        m1(void, view, "setEditable:", no);
        m1(void, view, "setSelectable:", yes);
        m1(void, view, "setBezeled:", no);
        m1(void, view, "setDrawsBackground:", no);
        setText(view, text);
        return w.add(view);
    }
    fn field(w: *Window, text: []const u8, frame: Rect, editable: i8) Id {
        const view = create("NSTextField", frame);
        m1(void, view, "setEditable:", editable);
        setText(view, text);
        return w.add(view);
    }
    fn button(w: *Window, title: []const u8, tag: isize, frame: Rect) Id {
        const view = create("NSButton", frame);
        m1(void, view, "setTitle:", string(title));
        m1(void, view, "setBezelStyle:", @as(usize, 1));
        m1(void, view, "setTag:", tag);
        m1(void, view, "setTarget:", w.delegate);
        m1(void, view, "setAction:", sel_registerName("action:"));
        return w.add(view);
    }
    fn bar(w: *Window, frame: Rect) Id {
        const view = create("NSProgressIndicator", frame);
        m1(void, view, "setIndeterminate:", no);
        m1(void, view, "setMinValue:", @as(f64, 0));
        m1(void, view, "setMaxValue:", @as(f64, 100));
        return w.add(view);
    }
    fn layout(w: *Window) void {
        const logo = @import("brand").png;
        const data = m2(Id, objc_getClass("NSData"), "dataWithBytes:length:", logo.ptr, logo.len);
        const image = m1(Id, m0(Id, objc_getClass("NSImage"), "alloc"), "initWithData:", data);
        defer m0(void, image, "release");
        const image_view = create("NSImageView", rect(24, 690, 40, 40));
        m1(void, image_view, "setImage:", image);
        m1(void, image_view, "setAccessibilityLabel:", string("ZCPロゴ"));
        _ = w.add(image_view);
        const title = w.label("zcp  ·  LANファイル転送", rect(78, 694, 736, 32));
        m1(void, title, "setFont:", m1(Id, objc_getClass("NSFont"), "boldSystemFontOfSize:", @as(f64, 24)));
        _ = w.label("受信先フォルダ", rect(24, 654, 700, 22));
        w.output = w.field(w.model.output, rect(24, 620, 678, 28), no);
        m1(void, w.output, "setAccessibilityLabel:", string("受信先フォルダ"));
        w.output_button = w.button("選択…", 1, rect(716, 617, 110, 34));
        w.listener = w.label("受信を開始しています…", rect(24, 587, 790, 24));
        _ = w.label("LAN内の受信端末", rect(24, 548, 600, 22));
        const peers = create("NSPopUpButton", rect(24, 510, 678, 32));
        m1(void, peers, "setTarget:", w.delegate);
        m1(void, peers, "setAction:", sel_registerName("peerSelected:"));
        m1(void, peers, "addItemWithTitle:", string("検出した端末を選択"));
        w.peers = w.add(peers);
        m1(void, w.peers, "setAccessibilityLabel:", string("LAN内の受信端末"));
        w.scan_button = w.button("再スキャン", 4, rect(716, 508, 110, 34));
        _ = w.label("転送先アドレス（IP:PORT・直接入力可能）", rect(24, 478, 790, 22));
        w.peer = w.field("", rect(24, 446, 790, 28), yes);
        m1(void, w.peer, "setAccessibilityLabel:", string("転送先アドレス"));
        _ = w.label("送信ファイル", rect(24, 409, 700, 22));
        w.file = w.field("", rect(24, 377, 678, 28), yes);
        m1(void, w.file, "setAccessibilityLabel:", string("送信ファイル"));
        _ = w.button("選択…", 2, rect(716, 374, 110, 34));
        _ = w.label("並列接続数", rect(24, 337, 140, 22));
        const connections = create("NSPopUpButton", rect(158, 331, 110, 32));
        for ([_][]const u8{ "1", "2", "4", "8" }) |n| m1(void, connections, "addItemWithTitle:", string(n));
        w.connections = w.add(connections);
        m1(void, w.connections, "setAccessibilityLabel:", string("並列接続数"));
        w.send_button = w.button("ファイルを送信", 3, rect(626, 328, 200, 36));
        _ = w.label("並列化の効果は回線・ディスクに依存します。再開時は前回と同じ接続数を選択してください。", rect(24, 293, 790, 24));
        _ = w.label("送信", rect(24, 257, 100, 22));
        w.send_bar = w.bar(rect(24, 239, 790, 16));
        m1(void, w.send_bar, "setAccessibilityLabel:", string("送信進捗"));
        w.send_text = w.label("待機中", rect(24, 193, 790, 42));
        _ = w.label("受信", rect(24, 168, 100, 22));
        w.receive_bar = w.bar(rect(24, 150, 790, 16));
        m1(void, w.receive_bar, "setAccessibilityLabel:", string("受信進捗"));
        w.receive_text = w.label("待機中", rect(24, 104, 790, 42));
        w.notice = w.label("", rect(24, 61, 790, 40));
        _ = w.label("信頼できるLANで使用してください。暗号化・認証はありません。画面を閉じると転送を中断して終了します。", rect(24, 16, 790, 40));
    }
    fn choose(w: *Window, directory: bool) !void {
        const panel = m0(Id, objc_getClass("NSOpenPanel"), "openPanel");
        m1(void, panel, "setCanChooseDirectories:", @as(i8, @intFromBool(directory)));
        m1(void, panel, "setCanChooseFiles:", @as(i8, @intFromBool(!directory)));
        m1(void, panel, "setAllowsMultipleSelection:", no);
        m1(void, panel, "setCanCreateDirectories:", yes);
        m1(void, panel, "setDirectoryURL:", m1(Id, objc_getClass("NSURL"), "fileURLWithPath:", string(w.model.output)));
        if (m0(isize, panel, "runModal") != 1) return;
        const path = std.mem.span(m0([*:0]const u8, m0(Id, m0(Id, panel, "URL"), "path"), "UTF8String"));
        if (directory) {
            try w.model.setOutput(path);
            setText(w.output, w.model.output);
            setText(w.notice, "保存先を変更しました。");
        } else setText(w.file, path);
    }
    fn tick(w: *Window) void {
        const pool = m0(Id, m0(Id, objc_getClass("NSAutoreleasePool"), "alloc"), "init");
        defer m0(void, pool, "drain");
        var buffer: [2048]u8 = undefined;
        setText(w.send_text, ui.progressText(&buffer, &progress.sending, w.model.io) catch "進捗を取得できません。");
        setText(w.receive_text, ui.progressText(&buffer, &progress.receiving, w.model.io) catch "進捗を取得できません。");
        m1(void, w.send_bar, "setDoubleValue:", ui.percentage(&progress.sending));
        m1(void, w.receive_bar, "setDoubleValue:", ui.percentage(&progress.receiving));
        m1(void, w.send_button, "setEnabled:", @as(i8, @intFromBool(!w.model.busy.load(.acquire))));
        const phase = progress.receiving.phase.load(.acquire);
        m1(void, w.output_button, "setEnabled:", @as(i8, @intFromBool(phase != .transferring and phase != .finalizing)));
        m1(void, w.scan_button, "setEnabled:", @as(i8, @intFromBool(!w.model.scanning.load(.acquire))));
        if (w.model.receive_error.load(.acquire)) {
            const code = w.model.receive_error_code.load(.monotonic);
            setText(w.listener, std.fmt.bufPrint(&buffer, "受信を開始できません: {s}（ポート・保存先を確認してください）", .{@errorName(@as(anyerror, @errorFromInt(code)))}) catch "受信エラー");
        } else setText(w.listener, if (@import("../receiver.zig").listening.load(.acquire)) "受信待ち · LAN内から検出できます" else "受信を開始しています…");
        const revision = w.model.revision.load(.acquire);
        if (revision != w.revision and !w.model.scanning.load(.acquire)) {
            const selected = m0(isize, w.peers, "indexOfSelectedItem");
            const old = if (selected > 0) m0(Id, w.peers, "titleOfSelectedItem") else null;
            _ = m0(Id, old, "retain");
            defer m0(void, old, "release");
            m0(void, w.peers, "removeAllItems");
            var peers = w.model.getPeers();
            w.peer_cache = peers;
            m1(void, w.peers, "addItemWithTitle:", string(if (peers.len == 0) "受信端末が見つかりません（直接入力も可能）" else "検出した端末を選択"));
            var label_buffer: [512]u8 = undefined;
            for (peers.items[0..peers.len]) |*peer| m1(void, w.peers, "addItemWithTitle:", string(peer.label(&label_buffer) catch peer.slice()));
            if (old != null) m1(void, w.peers, "selectItemWithTitle:", old);
            w.revision = revision;
        }
        const scan_error = w.model.scan_error.load(.acquire);
        if (scan_error != 0) setText(w.notice, std.fmt.bufPrint(&buffer, "スキャン失敗: {s}", .{@errorName(@as(anyerror, @errorFromInt(scan_error)))}) catch "スキャン失敗");
        w.ticks += 1;
        if (w.ticks % 40 == 0) w.model.startScan() catch |err| setText(w.notice, ui.errorText(err));
    }
};
var current: ?*Window = null;
fn action(_: Id, _: Sel, sender: Id) callconv(.c) void {
    const w = current orelse return;
    switch (m0(isize, sender, "tag")) {
        1 => w.choose(true) catch |err| setText(w.notice, ui.errorText(err)),
        2 => w.choose(false) catch |err| setText(w.notice, ui.errorText(err)),
        3 => {
            const count = std.fmt.parseInt(u16, std.mem.span(m0([*:0]const u8, m0(Id, w.connections, "titleOfSelectedItem"), "UTF8String")), 10) catch 1;
            w.model.sendFile(getText(w.file), getText(w.peer), count) catch |err| {
                setText(w.notice, ui.errorText(err));
                return;
            };
            setText(w.notice, "送信を開始しました。");
        },
        4 => w.model.startScan() catch |err| setText(w.notice, ui.errorText(err)),
        else => {},
    }
}
fn peerSelected(_: Id, _: Sel, _: Id) callconv(.c) void {
    const w = current orelse return;
    const index = m0(isize, w.peers, "indexOfSelectedItem");
    if (index > 0 and index <= w.peer_cache.len) setText(w.peer, w.peer_cache.items[@intCast(index - 1)].slice());
}
fn tick(_: Id, _: Sel, _: Id) callconv(.c) void {
    if (current) |w| w.tick();
}
fn shouldClose(_: Id, _: Sel, _: Id) callconv(.c) i8 {
    if (current) |w| m1(void, w.application, "stop:", @as(Id, null));
    return yes;
}
fn shouldTerminate(_: Id, _: Sel, _: Id) callconv(.c) usize {
    if (current) |w| m1(void, w.application, "stop:", @as(Id, null));
    return 0;
}

pub fn run(init: std.process.Init, options: Options) !void {
    const pool = m0(Id, m0(Id, objc_getClass("NSAutoreleasePool"), "alloc"), "init");
    defer m0(void, pool, "drain");
    const application = m0(Id, objc_getClass("NSApplication"), "sharedApplication");
    const icon_bytes = @import("brand").app_png;
    const icon_data = m2(Id, objc_getClass("NSData"), "dataWithBytes:length:", icon_bytes.ptr, icon_bytes.len);
    const icon = m1(Id, m0(Id, objc_getClass("NSImage"), "alloc"), "initWithData:", icon_data);
    defer m0(void, icon, "release");
    m1(void, application, "setApplicationIconImage:", icon);
    _ = m1(i8, application, "setActivationPolicy:", @as(isize, 0));
    var model = try ui.Model.init(init, options);
    defer model.deinit();
    const class = objc_allocateClassPair(objc_getClass("NSObject"), "ZcpNativeDelegate", 0) orelse return error.NativeClassCreationFailed;
    if (!class_addMethod(class, sel_registerName("action:"), @ptrCast(&action), "v@:@") or
        !class_addMethod(class, sel_registerName("peerSelected:"), @ptrCast(&peerSelected), "v@:@") or
        !class_addMethod(class, sel_registerName("tick:"), @ptrCast(&tick), "v@:@") or
        !class_addMethod(class, sel_registerName("windowShouldClose:"), @ptrCast(&shouldClose), "c@:@") or
        !class_addMethod(class, sel_registerName("applicationShouldTerminate:"), @ptrCast(&shouldTerminate), "Q@:@")) return error.NativeClassCreationFailed;
    objc_registerClassPair(class);
    const delegate = m0(Id, m0(Id, class, "alloc"), "init");
    defer m0(void, delegate, "release");
    const window = m4(Id, m0(Id, objc_getClass("NSWindow"), "alloc"), "initWithContentRect:styleMask:backing:defer:", rect(0, 0, 850, 750), @as(usize, 7), @as(usize, 2), no);
    defer m0(void, window, "release");
    m1(void, window, "setReleasedWhenClosed:", no);
    m1(void, window, "setTitle:", string("ZCP — LANファイル転送"));
    m1(void, window, "setDelegate:", delegate);
    m1(void, application, "setDelegate:", delegate);
    var ui_window: Window = .{ .model = &model, .application = application, .window = window, .delegate = delegate };
    current = &ui_window;
    defer current = null;
    ui_window.layout();
    const menu = m0(Id, m0(Id, objc_getClass("NSMenu"), "alloc"), "init");
    defer m0(void, menu, "release");
    const item = m0(Id, m0(Id, objc_getClass("NSMenuItem"), "alloc"), "init");
    defer m0(void, item, "release");
    const app_menu = m0(Id, m0(Id, objc_getClass("NSMenu"), "alloc"), "init");
    defer m0(void, app_menu, "release");
    _ = m3(Id, app_menu, "addItemWithTitle:action:keyEquivalent:", string("ZCPを終了"), sel_registerName("terminate:"), string("q"));
    m1(void, item, "setSubmenu:", app_menu);
    m1(void, menu, "addItem:", item);
    const edit_item = m3(Id, m0(Id, objc_getClass("NSMenuItem"), "alloc"), "initWithTitle:action:keyEquivalent:", string("編集"), @as(?Sel, null), string(""));
    defer m0(void, edit_item, "release");
    const edit_menu = m1(Id, m0(Id, objc_getClass("NSMenu"), "alloc"), "initWithTitle:", string("編集"));
    defer m0(void, edit_menu, "release");
    _ = m3(Id, edit_menu, "addItemWithTitle:action:keyEquivalent:", string("取り消す"), sel_registerName("undo:"), string("z"));
    _ = m3(Id, edit_menu, "addItemWithTitle:action:keyEquivalent:", string("切り取り"), sel_registerName("cut:"), string("x"));
    _ = m3(Id, edit_menu, "addItemWithTitle:action:keyEquivalent:", string("コピー"), sel_registerName("copy:"), string("c"));
    _ = m3(Id, edit_menu, "addItemWithTitle:action:keyEquivalent:", string("ペースト"), sel_registerName("paste:"), string("v"));
    _ = m3(Id, edit_menu, "addItemWithTitle:action:keyEquivalent:", string("すべてを選択"), sel_registerName("selectAll:"), string("a"));
    m1(void, edit_item, "setSubmenu:", edit_menu);
    m1(void, menu, "addItem:", edit_item);
    m1(void, application, "setMainMenu:", menu);
    try model.startReceiver();
    model.startScan() catch |err| setText(ui_window.notice, ui.errorText(err));
    const timer = m5(Id, objc_getClass("NSTimer"), "scheduledTimerWithTimeInterval:target:selector:userInfo:repeats:", @as(f64, 0.25), delegate, sel_registerName("tick:"), @as(Id, null), yes);
    defer m0(void, timer, "invalidate");
    m0(void, window, "center");
    m1(void, window, "makeKeyAndOrderFront:", @as(Id, null));
    m0(void, application, "finishLaunching");
    m1(void, application, "activateIgnoringOtherApps:", yes);
    m0(void, application, "run");
    m1(void, application, "setDelegate:", @as(Id, null));
    m1(void, window, "setDelegate:", @as(Id, null));
}
pub fn fatal(text: []const u8) void {
    const pool = m0(Id, m0(Id, objc_getClass("NSAutoreleasePool"), "alloc"), "init");
    defer m0(void, pool, "drain");
    _ = m0(Id, objc_getClass("NSApplication"), "sharedApplication");
    const alert = m0(Id, m0(Id, objc_getClass("NSAlert"), "alloc"), "init");
    defer m0(void, alert, "release");
    m1(void, alert, "setMessageText:", string("ZCP"));
    m1(void, alert, "setInformativeText:", string(text));
    _ = m0(isize, alert, "runModal");
}
