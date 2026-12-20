//! The build of gamekit: the program, the unit tests, and the script tests.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    // The window backends of ztk, such as "direct,headless" for a static
    // Linux program of another host (tools/release/build.tcl).
    const backends = b.option([]const u8, "backends", "The backends of ztk, separated by commas (default: those of the target)");
    const ztk_dep = if (backends) |be|
        b.dependency("ztk", .{ .target = target, .optimize = optimize, .backends = be })
    else
        b.dependency("ztk", .{ .target = target, .optimize = optimize });
    const ztk_mod = ztk_dep.module("ztk");
    // The ztcl module of ztk, with the build options of ztk, so the
    // program has one copy of the interpreter.
    const ztcl_mod = ztk_mod.import_table.get("ztcl").?;
    const imports: []const std.Build.Module.Import = &.{
        .{ .name = "ztk", .module = ztk_mod },
        .{ .name = "ztcl", .module = ztcl_mod },
    };
    const use_lld = target.result.ofmt != .macho;

    // Nestopia UE, the NES machine of the Game tab: the C++ files of its
    // core from the release of build.zig.zon, and the C API of
    // src/target/nes/nestopia.cpp. -Dnestopia=false leaves it out.
    const with_nestopia = b.option(bool, "nestopia", "Build the NES machine (Nestopia UE)") orelse true;
    const options = b.addOptions();
    options.addOption(bool, "nestopia", with_nestopia);
    const options_mod = options.createModule();
    const nestopia_lib = if (with_nestopia) nestopia(b, target) else null;

    const root = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = imports,
    });
    root.addImport("build_options", options_mod);
    linkMachines(root, target, nestopia_lib);
    const exe = b.addExecutable(.{ .name = "gamekit", .root_module = root, .use_llvm = true, .use_lld = use_lld });
    b.installArtifact(exe);

    // The unit tests of the Zig models.
    const unit_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = imports,
    });
    unit_mod.addImport("build_options", options_mod);
    linkMachines(unit_mod, target, nestopia_lib);
    const unit = b.addTest(.{ .root_module = unit_mod, .use_llvm = true, .use_lld = use_lld });
    const run_unit = b.addRunArtifact(unit);
    // The script tests: tests/run.tcl runs each tests/*.test.tcl in the
    // headless app of the program of this build.
    const run_scripts = b.addRunArtifact(exe);
    run_scripts.addArgs(&.{ "--script", "tests/run.tcl" });
    run_scripts.setCwd(b.path("."));
    run_scripts.has_side_effects = true;
    run_scripts.expectExitCode(0);
    const test_step = b.step("test", "Run the unit tests and the script tests");
    test_step.dependOn(&run_unit.step);
    test_step.dependOn(&run_scripts.step);
    b.step("test-unit", "Run the unit tests").dependOn(&run_unit.step);

    const run = b.addRunArtifact(exe);
    run.addPassthruArgs();
    b.step("run", "Run gamekit").dependOn(&run.step);
}

/// The static library of the Nestopia core and of the C API of gamekit.
/// The core is C++98; it builds here as C++11 with its own flags, with
/// no zlib (as its Makefile does), and in ReleaseFast, so the Debug
/// program still plays at full speed.
fn nestopia(b: *std.Build, target: std.Build.ResolvedTarget) *std.Build.Step.Compile {
    const dep = b.dependency("nestopia", .{});
    const mod = b.createModule(.{ .target = target, .optimize = .ReleaseFast, .link_libcpp = true });
    const lib = b.addLibrary(.{ .name = "nestopia", .root_module = mod, .linkage = .static });
    const flags: []const []const u8 = &.{ "-std=c++11", "-DNST_NO_ZLIB", "-fno-sanitize=undefined", "-w" };
    mod.addIncludePath(dep.path("src"));
    var files: std.ArrayList([]const u8) = .empty;
    const src = dep.builder.root.join(b.allocator, "src") catch @panic("out of memory");
    const io = b.graph.io;
    var dir = src.root_dir.handle.openDir(io, if (src.sub_path.len == 0) "." else src.sub_path, .{ .iterate = true }) catch @panic("nestopia: no src folder");
    defer dir.close(io);
    var walker = dir.walk(b.allocator) catch @panic("out of memory");
    defer walker.deinit();
    while (walker.next(io) catch @panic("nestopia: cannot read src")) |entry| {
        if (entry.kind != .file or !std.mem.endsWith(u8, entry.path, ".cpp")) continue;
        files.append(b.allocator, b.fmt("src/{s}", .{entry.path})) catch @panic("out of memory");
    }
    std.mem.sort([]const u8, files.items, {}, struct {
        fn lt(_: void, a: []const u8, c: []const u8) bool {
            return std.mem.lessThan(u8, a, c);
        }
    }.lt);
    mod.addCSourceFiles(.{ .root = dep.path("."), .files = files.items, .flags = flags });
    mod.addCSourceFile(.{ .file = b.path("src/target/nes/nestopia.cpp"), .flags = flags });
    return lib;
}

/// Links the machines of the Game tab into a module of the program.
fn linkMachines(mod: *std.Build.Module, target: std.Build.ResolvedTarget, nestopia_lib: ?*std.Build.Step.Compile) void {
    if (nestopia_lib) |lib| mod.linkLibrary(lib);
    // The sound output of the Game tab (src/game/audio.zig).
    if (target.result.os.tag == .macos) mod.linkFramework("AudioToolbox", .{});
}
