const std = @import("std");
pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const macos_sdk = b.option([]const u8, "macos-sdk", "macOS SDK path for cross-compiling macOS targets");
    const strip = b.option(bool, "strip", "Strip debug symbols from release binaries") orelse (optimize != .debug);
    const module = b.createModule(.{ .root_source_file = b.path("src/main.zig"), .target = target, .optimize = optimize, .link_libc = true, .strip = strip });
    module.addAnonymousImport("brand", .{ .root_source_file = b.path("resources/brand.zig") });
    linkNative(module, target.result.os.tag, macos_sdk);
    const exe = b.addExecutable(.{ .name = "zcp", .root_module = module });
    b.installArtifact(exe);
    if (target.result.os.tag == .macos or target.result.os.tag == .windows) {
        const desktop_module = b.createModule(.{ .root_source_file = b.path("src/desktop_main.zig"), .target = target, .optimize = optimize, .link_libc = true, .strip = strip });
        desktop_module.addAnonymousImport("brand", .{ .root_source_file = b.path("resources/brand.zig") });
        linkNative(desktop_module, target.result.os.tag, macos_sdk);
        const desktop = b.addExecutable(.{ .name = "zcp-desktop", .root_module = desktop_module, .win32_manifest = b.path("resources/zcp.manifest") });
        if (target.result.os.tag == .windows) desktop.subsystem = .windows;
        b.installArtifact(desktop);
        if (target.result.os.tag == .macos) {
            b.getInstallStep().dependOn(&b.addInstallFile(desktop.getEmittedBin(), "ZCP.app/Contents/MacOS/zcp-desktop").step);
            b.getInstallStep().dependOn(&b.addInstallFile(b.path("resources/Info.plist"), "ZCP.app/Contents/Info.plist").step);
            b.getInstallStep().dependOn(&b.addInstallFile(b.path("resources/AppIcon.icns"), "ZCP.app/Contents/Resources/AppIcon.icns").step);
        }
    }
    const run = b.addRunArtifact(exe);
    run.addPassthruArgs();
    b.step("run", "Run zcp").dependOn(&run.step);
    const tests = b.addTest(.{ .root_module = module });
    b.step("test", "Unit tests").dependOn(&b.addRunArtifact(tests).step);
    const network_tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/discovery_test.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    }) });
    b.step("test-network", "LAN discovery tests (requires UDP sockets)").dependOn(&b.addRunArtifact(network_tests).step);
}
fn linkNative(module: *std.Build.Module, os: std.Target.Os.Tag, sdk: ?[]const u8) void {
    switch (os) {
        .macos => {
            if (sdk) |path| {
                module.addLibraryPath(.{ .cwd_relative = module.owner.pathJoin(&.{ path, "usr/lib" }) });
                module.addFrameworkPath(.{ .cwd_relative = module.owner.pathJoin(&.{ path, "System/Library/Frameworks" }) });
                module.addSystemIncludePath(.{ .cwd_relative = module.owner.pathJoin(&.{ path, "usr/include" }) });
            }
            module.linkFramework("AppKit", .{ .needed = true });
            module.linkSystemLibrary("objc", .{ .use_pkg_config = .no });
        },
        .windows => {
            for ([_][]const u8{ "user32", "gdi32", "comctl32", "comdlg32", "shell32", "ole32" }) |name| module.linkSystemLibrary(name, .{ .use_pkg_config = .no });
            module.addWin32ResourceFile(.{ .file = module.owner.path("resources/zcp.rc"), .include_paths = &.{module.owner.path("resources")} });
        },
        else => {},
    }
}
