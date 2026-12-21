# The list of the MCP tools of gamekit, as the JSON of `tools/list`.
# Each tool is a proc of `gk::tools` in `bridge.tcl`.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::mcp {
    # The tools for a developer, off for the agent of Bit: on only when
    # the variable GAMEKIT_MCP_DEV is 1 in the environment of the window
    # (the MCP server inherits it). eval runs any Tcl in the window,
    # which has the files and the programs of the host.
    variable dev [expr {[info exists ::env(GAMEKIT_MCP_DEV)] && $::env(GAMEKIT_MCP_DEV) eq "1"}]
    variable devTools {eval}
    # name description properties required
    variable tools {
        selection "What the person clicked last in an editor: a level tile or object, a sprite pixel rectangle, or a point of a sound plot. Gives a line of text and a dict with the file, the cell, the layer, the tile key and name, the object and its props, or the frame and the pixels. Call it when the person says this, that, here, or it." {} {}
        project "The project: its name, its target (c64 or nes), the asset files of each kind with their count of problems, and the open tab." {} {}
        check "The problems of one asset file, from the checks that the editors run: sizes, color indexes, palette limits of the target, tile keys, objects outside the map, and the parameters of a sound." {path {type string description "The path of the file in the project, for example levels/garden-1.level."}} {path}
        screenshot "A PNG of the window or of one editor tab." {editor {type string description "window (the default), sprites, levels, sound, or game. A tab other than window becomes the open tab."}} {}
        open "Show an asset file in its editor." {path {type string}} {path}
        select "Point at a part of an asset for the person, as a click does: a cell of a level, a rectangle of a sprite frame, or a parameter of a sound. Gives the text of the new selection." {path {type string} x {type integer} y {type integer} x1 {type integer description "Sprites: the right column of the rectangle."} y1 {type integer description "Sprites: the bottom row of the rectangle."} frame {type integer description "Sprites: the frame or the tile."} param {type string description "Sounds: the parameter."}} {path}
        play "Render a sound file and play it on the speakers of the person." {path {type string}} {path}
        build "Build the game of the target. C64: the .prg file, then a run in the 6502 simulator with the text of the screen and the SID writes. NES: the .nes file of game.tcl after build/nes-lib.tcl (the procs of the levels, the sprites, and the tunes), then a run in the NES simulator; a gamekit with no ztcl::nes writes the .nes export of the tiles." {} {}
        game "Drive the game in the Game tab. action play: export and play the game in the machine of the target (NES now; C64 later). pause, reset, or stop. press: hold the buttons for a count of frames while the game runs one frame at a time, then give a PNG of the screen of the machine. peek: a byte of the work RAM of the machine, for a test of the state of the game." {action {type string description "play, pause, reset, stop, press, or peek."} buttons {type string description "press: the buttons, from a b select start up down left right, separated by spaces. Empty: no button."} frames {type integer description "press: the count of frames, 1 to 600 (60 is one second). The default is 30."} address {type integer description "peek: the address, 0 to 2047."}} {action}
        level "Change the tiles or the objects of a level with a tool, as the Levels tab does. action fill (x y key), line (x y x1 y1 key), box (x y x1 y1 key, filled 0 or 1), paste (x y rows: a list of rows of tile keys), place (kind: enemy, coin, door, platform, spawn, item, or trigger; type, n, props: n objects from x y to the right, one cell in two, on free cells; for \"put 3 coins here\"), maze (first person only: a maze in the box x y w h, default the whole map, with walls of key; seed for the same maze again; for \"make a maze\"), replace (each tile from, default the tile at x y, becomes key on the layer; for \"make the walls red bricks\"), colors (NES only: set 1 to 4, and w h in tiles, default 1: each area of 2 x 2 tiles there takes that color set; the 4 sets are the level key palettes, color 0 the same in all), select (which: picks those objects, as a drag box does; for \"all the coins\"), move (which, dx, dy in cells; the group stays in the map), delete (which), set (which: an object id, a list of ids, a kind like enemies or coins, or all, by default the objects that the person picked; then setting and value, or words like faster: the settings are enemy speed 1-5, moves walk/fly/stay, range 1-12; coin points 1-100; door to LEVEL, locked no/yes; platform moves still/left-right/up-down, speed 1-5, range 1-12; value can be more or less; for \"make the enemy faster\"), or resize (w, h, and left/top: the columns and rows added at the left and the top, negative to take away; objects move with the tiles; with objects outside the new map it changes nothing and names them, unless force is 1). x and y default to the cell that the person clicked last. layer defaults to the top layer. The level shows the change at once; one undo step." {path {type string} action {type string} args {type string description "a Tcl dict of the fields: x y x1 y1 key filled rows kind type n props layer w h left top force set which setting value words seed from dx dy"}} {path action}
        tune "A tune of the Music tab (music/NAME.tune; docs/music.md has the format). action make (mood: happy, sad, spooky, fast, or calm; chip sid or apu, else the chip of the target) writes a song and plays it; play plays the file; export writes build/music-c64.tcl (the player for game.tcl) and build/music-nes.txt. To write the notes yourself, write the file, then play it. One undo step." {path {type string} action {type string} mood {type string} chip {type string}} {path action}
        avatar "Bit's own look, when the person asks Bit to change itself (a hat, a color). action get: the look as text grids (one letter a cell, . for none). action set: change it with the fields colors (a dict LETTER #rrggbb), paint {x y ROWS} (over each frame of each state, . keeps a cell: for a hat), state + frame + rows (one frame), shape + rows (a mouth shape), anchor {x y}, name; each field is Tcl list text. A change that breaks the six states or the mouth is refused with the reason. action reset: back to normal. Each change is one undo step." {action {type string description "get, set, or reset"} fields {type string description "for set: a Tcl dict of the fields"}} {action}
        voice "Bit's own voice, when the person asks Bit to sound different. action get: the voice and the voices of this computer. action set: fields base (a voice name or empty), pitch (-12 to 12), speed (0.5 to 2), character (none, robot, echo, tiny, giant), strength (0 to 1), as a Tcl dict. action reset: back to normal. Each change is one undo step." {action {type string description "get, set, or reset"} fields {type string description "for set: a Tcl dict of the fields"}} {action}
        detail "The detail level of your answers, when the person asks for more or less (\"tell me more\", \"explain it\", \"just do it\", \"less talking\", \"expert mode\"). level simple: plain words. more: plain words and the main numbers. expert: the numbers, the register names, and the bytes. The state line of the next message shows the level." {level {type string description "simple, more, or expert"}} {level}
        undo "Put back the last change, as the Oops button does, when the person asks for it in other words (\"put that back the way it was\", \"undo the last thing\"). Gives what it did." {} {}
        preview "Bit says TEXT in its look and voice now, and gives a PNG of Bit. Use it to show a change of the look or the voice." {text {type string}} {text}
        log "The messages of the window since the last call: reload errors, builds, and tool errors." {} {}
        eval "For a developer only: run Tcl in the window, at the global level. Gives the result." {script {type string}} {script}
    }
}

proc gk::mcp::toolsJson {} {
    variable tools
    variable dev
    variable devTools
    set out {}
    foreach {name desc props required} $tools {
        if {!$dev && $name in $devTools} continue
        set p {}
        foreach {pname spec} $props {
            set fields {}
            foreach {k v} $spec {lappend fields "[str $k]:[str $v]"}
            lappend p "[str $pname]:\{[join $fields ,]\}"
        }
        set req {}
        foreach r $required {lappend req [str $r]}
        lappend out "\{\"name\":[str $name],\"description\":[str $desc],\"inputSchema\":\{\"type\":\"object\",\"properties\":\{[join $p ,]\},\"required\":\[[join $req ,]\]\}\}"
    }
    return "\{\"tools\":\[[join $out ,]\]\}"
}
