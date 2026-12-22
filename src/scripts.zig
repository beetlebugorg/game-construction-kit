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
    @embedFile("level/things.tcl") ++
    @embedFile("level/firstperson.tcl") ++
    @embedFile("level/group.tcl") ++
    @embedFile("sound/model.tcl") ++
    @embedFile("music/model.tcl") ++
    @embedFile("target/c64/build.tcl") ++
    @embedFile("target/c64/memory.tcl") ++
    @embedFile("target/c64/maze.tcl") ++
    @embedFile("target/c64/mazethings.tcl") ++
    @embedFile("target/nes/export.tcl") ++
    @embedFile("target/nes/lib.tcl") ++
    @embedFile("target/nes/things.tcl") ++
    @embedFile("target/nes/build.tcl") ++
    @embedFile("project/sample.tcl") ++
    @embedFile("project/undo.tcl") ++
    @embedFile("project/template.tcl") ++
    @embedFile("agent/ack.tcl") ++
    @embedFile("agent/agent.tcl") ++
    @embedFile("voice/voice.tcl") ++
    @embedFile("voice/command.tcl") ++
    @embedFile("voice/endpoint.tcl") ++
    @embedFile("voice/names.tcl") ++
    @embedFile("voice/stt_speech.tcl") ++
    @embedFile("voice/stt_system.tcl") ++
    @embedFile("voice/stt_cloud.tcl") ++
    @embedFile("voice/tts_ours.tcl") ++
    @embedFile("voice/tts_system.tcl") ++
    @embedFile("voice/tts_cloud.tcl") ++
    @embedFile("avatar/lipsync.tcl") ++
    @embedFile("voice/bitvoice.tcl");

pub const editors =
    @embedFile("ui/theme.tcl") ++
    @embedFile("ui/scroll.tcl") ++
    @embedFile("sprite/editor.tcl") ++
    @embedFile("level/editor.tcl") ++
    @embedFile("level/thingsui.tcl") ++
    @embedFile("level/view3d.tcl") ++
    @embedFile("sound/editor.tcl") ++
    @embedFile("music/editor.tcl") ++
    @embedFile("game/job.tcl") ++
    @embedFile("game/play.tcl") ++
    @embedFile("game/tab.tcl") ++
    @embedFile("mcp/bridge.tcl") ++
    @embedFile("avatar/pack.tcl") ++
    @embedFile("ui/bit.tcl") ++
    @embedFile("avatar/edit.tcl") ++
    @embedFile("ui/drawer.tcl") ++
    @embedFile("ui/looked.tcl") ++
    @embedFile("ui/grownups.tcl") ++
    @embedFile("ui/access.tcl") ++
    @embedFile("voice/talk.tcl") ++
    @embedFile("ui/machine.tcl") ++
    @embedFile("ui/firstrun.tcl") ++
    @embedFile("ui/app.tcl");

pub const all = models ++ editors;

pub const fetch_speech = @embedFile("voice/fetch.tcl");

pub const mcp_server = @embedFile("mcp/server.tcl") ++ @embedFile("mcp/tools.tcl") ++ "\ngk::mcp::serve\n";
