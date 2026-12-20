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
    const root = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = imports,
    });
    const exe = b.addExecutable(.{ .name = "gamekit", .root_module = root, .use_llvm = true, .use_lld = use_lld });
    b.installArtifact(exe);

    // The unit tests of the Zig models.
    const unit = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = imports,
    }), .use_llvm = true, .use_lld = use_lld });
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
