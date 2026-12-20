//! The Tcl scripts of gamekit, joined in the order of their layers
//! (docs/dev/architecture.md): the project files and the selection,
//! the models, the targets, then the editors, the bridge, and the
//! window. `mcp_server` is the script of `gamekit --mcp`.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

pub const models =
    @embedFile("project/files.tcl") ++
    @embedFile("project/selection.tcl") ++
    @embedFile("sprite/model.tcl") ++
    @embedFile("level/model.tcl") ++
    @embedFile("sound/model.tcl") ++
    @embedFile("target/c64/build.tcl") ++
    @embedFile("target/nes/export.tcl") ++
    @embedFile("project/sample.tcl") ++
    @embedFile("project/template.tcl");

pub const editors =
    @embedFile("ui/theme.tcl") ++
    @embedFile("sprite/editor.tcl") ++
    @embedFile("level/editor.tcl") ++
    @embedFile("sound/editor.tcl") ++
    @embedFile("game/play.tcl") ++
    @embedFile("game/tab.tcl") ++
    @embedFile("mcp/bridge.tcl") ++
    @embedFile("ui/app.tcl");

pub const all = models ++ editors;

pub const mcp_server = @embedFile("mcp/server.tcl") ++ @embedFile("mcp/tools.tcl") ++ "\ngk::mcp::serve\n";
