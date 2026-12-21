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
    // VICE x64sc, the C64 machine: the C and C++ files of the release of
    // build.zig.zon that x64sc links, with the arch layer of
    // src/target/c64/vice/. -Dvice=false leaves it out.
    const with_vice = b.option(bool, "vice", "Build the C64 machine (VICE x64sc)") orelse (target.result.os.tag != .windows);
    options.addOption(bool, "vice", with_vice);
    const options_mod = options.createModule();
    const nestopia_lib = if (with_nestopia) nestopia(b, target) else null;
    const vice_libs: []*std.Build.Step.Compile = if (with_vice) vice(b, target) else &.{};

    const root = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = imports,
    });
    root.addImport("build_options", options_mod);
    linkMachines(root, target, nestopia_lib, vice_libs);
    const exe = b.addExecutable(.{ .name = "gamekit", .root_module = root, .use_llvm = true, .use_lld = use_lld });
    b.installArtifact(exe);
    // The assets: the demo games, the art of Bit, and the prompt of the
    // agent, separate works under CC BY-NC 4.0 (licenses/), beside the
    // program in share/gamekit. Only these folders go in: no ROM of the
    // C64 is ever in the program or beside it.
    inline for (.{ "agent", "bit", "games" }) |dir| {
        b.installDirectory(.{ .source_dir = b.path("assets/" ++ dir), .install_dir = .prefix, .install_subdir = "share/gamekit/" ++ dir });
    }

    // The unit tests of the Zig models.
    const unit_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = imports,
    });
    unit_mod.addImport("build_options", options_mod);
    linkMachines(unit_mod, target, nestopia_lib, vice_libs);
    const unit = b.addTest(.{ .root_module = unit_mod, .use_llvm = true, .use_lld = use_lld });
    const run_unit = b.addRunArtifact(unit);
    // The script tests: tests/run.tcl runs each tests/*.test.tcl in the
    // headless app of the program of this build.
    const run_scripts = b.addRunArtifact(exe);
    run_scripts.addArgs(&.{ "--script", "tests/run.tcl" });
    run_scripts.setCwd(b.path("."));
    // The program of the cache has no share/gamekit beside it; the
    // path is from the cwd of the run, the root of the source tree.
    run_scripts.setEnvironmentVariable("GAMEKIT_ASSETS", "assets");
    // GAMEKIT_ZTCL names a ztcl program with the NES and C64 modules: the
    // tests of those targets run with it, and skip without it.
    if (b.graph.environ_map.get("GAMEKIT_ZTCL")) |ztcl| run_scripts.setEnvironmentVariable("GAMEKIT_ZTCL", ztcl);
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
fn linkMachines(mod: *std.Build.Module, target: std.Build.ResolvedTarget, nestopia_lib: ?*std.Build.Step.Compile, vice_libs: []*std.Build.Step.Compile) void {
    if (nestopia_lib) |lib| mod.linkLibrary(lib);
    for (vice_libs) |lib| mod.linkLibrary(lib);
    if (vice_libs.len > 0) {
        // zfile.c of VICE reads and writes gzip files with the zlib of
        // the system; archdep_sound.c watches the audio devices of macOS.
        mod.linkSystemLibrary("z", .{});
        if (target.result.os.tag == .macos) mod.linkFramework("CoreAudio", .{});
    }
    // The sound output of the Game tab (src/game/audio.zig).
    if (target.result.os.tag == .macos) mod.linkFramework("AudioToolbox", .{});
}

/// The static libraries of VICE x64sc with the arch layer of gamekit
/// (src/target/c64/vice/arch.c, in place of the files of the headless UI
/// that it names). src/target/c64/vice/sources.txt has the groups of the
/// files that x64sc links, each with the include folders of its folder in
/// the Makefiles of VICE; each group is one library. config.h is the file
/// of gamekit; version.h, debug.h, and resid/siddefs.h come from their
/// templates in the release. ReleaseFast, as for Nestopia.
fn vice(b: *std.Build, target: std.Build.ResolvedTarget) []*std.Build.Step.Compile {
    const dep = b.dependency("vice", .{});
    const version = b.addConfigHeader(.{ .style = .{ .autoconf_at = dep.path("src/version.h.in") }, .include_path = "version.h" }, .{
        .VICE_VERSION_MAJOR = 3,
        .VICE_VERSION_MINOR = 10,
        .VICE_VERSION_BUILD = 0,
        .VERSION = "3.10",
        .VERSION_RC = "3,10,0,0",
        .PACKAGE = "vice",
    });
    const debug = b.addConfigHeader(.{ .style = .{ .autoconf_at = dep.path("src/debug.h.in") }, .include_path = "debug.h" }, .{
        .DEBUGBUILD = 0,
    });
    const siddefs = b.addConfigHeader(.{ .style = .{ .autoconf_at = dep.path("src/resid/siddefs.h.in") }, .include_path = "siddefs.h" }, .{
        .RESID_INLINING = 1,
        .RESID_INLINE = "inline",
        .RESID_BRANCH_HINTS = 1,
        .NEW_8580_FILTER = 1,
        .HAVE_BOOL = 1,
        .HAVE_BUILTIN_EXPECT = 1,
        .HAVE_LOG1P = 1,
    });
    const listp = b.root.join(b.allocator, "src/target/c64/vice/sources.txt") catch @panic("out of memory");
    const text = listp.root_dir.handle.readFileAlloc(b.graph.io, listp.sub_path, b.allocator, .limited(1 << 20)) catch @panic("vice: no sources.txt");
    var libs: std.ArrayList(*std.Build.Step.Compile) = .empty;
    var mod: ?*std.Build.Module = null;
    var flags: []const []const u8 = &.{};
    var files: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    var n: usize = 0;
    while (true) {
        const next = lines.next();
        const line = next orelse "";
        const is_group = line.len > 0 and line[0] != '#' and line[0] != ' ';
        if (next == null or is_group) {
            if (mod) |m| m.addCSourceFiles(.{ .root = dep.path("."), .files = files.toOwnedSlice(b.allocator) catch @panic("out of memory"), .flags = flags });
            if (next == null) break;
            var parts = std.mem.splitSequence(u8, line, " | ");
            const lang = parts.first();
            const incs = parts.next() orelse "";
            const defs = parts.next() orelse "";
            const cxx = std.mem.eql(u8, lang, "c++");
            const m = b.createModule(.{ .target = target, .optimize = .ReleaseFast, .link_libc = true, .link_libcpp = cxx });
            m.addIncludePath(b.path("src/target/c64/vice"));
            m.addConfigHeader(version);
            m.addConfigHeader(debug);
            m.addConfigHeader(siddefs);
            var it = std.mem.tokenizeScalar(u8, incs, ' ');
            while (it.next()) |d| m.addIncludePath(dep.path(d));
            var f: std.ArrayList([]const u8) = .empty;
            f.appendSlice(b.allocator, if (cxx)
                &.{ "-std=c++11", "-fno-exceptions" }
            else
                &.{ "-std=gnu99", "-fcommon" }) catch @panic("out of memory");
            f.appendSlice(b.allocator, &.{ "-DHAVE_CONFIG_H", "-DNDEBUG", "-fno-sanitize=undefined", "-w" }) catch @panic("out of memory");
            var dt = std.mem.tokenizeScalar(u8, defs, ' ');
            while (dt.next()) |d| f.append(b.allocator, d) catch @panic("out of memory");
            flags = f.items;
            if (n == 0) m.addCSourceFile(.{ .file = b.path("src/target/c64/vice/arch.c"), .flags = flags });
            const lib = b.addLibrary(.{ .name = b.fmt("vice{d}", .{n}), .root_module = m, .linkage = .static });
            libs.append(b.allocator, lib) catch @panic("out of memory");
            mod = m;
            n += 1;
            continue;
        }
        const t = std.mem.trim(u8, line, " ");
        if (t.len == 0 or t[0] == '#') continue;
        files.append(b.allocator, b.fmt("src/{s}", .{t})) catch @panic("out of memory");
    }
    return libs.items;
}
