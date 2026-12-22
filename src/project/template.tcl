# The files that gamekit puts in a project folder for the agent
# program: `CLAUDE.md` with the formats and the tools, and `.mcp.json`
# with the MCP server of gamekit. `setup` writes each file that is not
# there, writes a CLAUDE.md of an earlier gamekit again (`old`), writes
# a .mcp.json whose command is an earlier gamekit path again, and makes
# a demo project in an empty folder.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::template {
    # 1 when setup made the project from a demo (a new project).
    variable fresh 0
    # The demo that setup made, or "".
    variable demo ""
    # The CRC-32 of each CLAUDE.md that an earlier gamekit wrote, for the
    # Commodore 64 and the NES: `setup` writes the new text over such a
    # file, and never over a file that a person wrote or changed. Add the
    # two values of the old text when the text below changes.
    variable old {3038747101 66663662 2497576353 1453658596 1798301093 2685220960 1837285452 37001754 1774923823 2928319327 3308974292 1015298288 2802449343 2608766008 4116329751 1278997245 953318975 3193966264 3267532518 3045188444 1287043027 89960130}
    variable claude_md {# This project

This folder is a game for the TARGET, made with gamekit (Game Construction Kit). The person sees each asset in an editor of the gamekit window. The editors reload a file after each change, so edit the files and the person sees the result. How to talk with the person is in the system prompt of gamekit; this file has the facts of the game.

## Files

Each asset is a Tcl dict in a text file. Lines that start with `#` are comments.

| Folder | Kind | Keys |
|---|---|---|
| `sprites/NAME.sprite` | sprite | `format` (c64multi 12x21, c64hires 24x21, or nes WxH in multiples of 8), `colors` (C64: `bg mc1 sprite mc2`, each 0 to 15), `palette` (NES: 4 color numbers $00 to $3F, index 0 is transparent), `fps`, `frames` (a list of frames; a frame is a list of rows; a row has one character 0 to 3 for each pixel) |
| `tilesets/NAME.tiles` | tile set | `target` (c64 or nes), `palette` (4 colors of the target), `tiles` (a list of dicts: `key` one character, `name`, `solid` 0 or 1, `rows` 8 rows of 8 characters 0 to 3); with `mode chars`, a C64 character set: `palette` 3 colors (bg mc1 mc2), each tile 8 rows of 4 characters and `color` 0 to 7 (color RAM) |
| `levels/NAME.level` | level | `name`, `kind` (side, topdown, or firstperson: a maze with one layer walls, each key a wall texture, `.` free, and a spawn with props dir), `tileset`, `width`, `height`, `room` (topdown: `w h` of a room), `layers` (name and rows of tile keys; `.` is empty; the first layer is at the back), `objects` (dicts: `id kind x y` and `w h type props`; the settings of enemy, coin, door, and platform are in props, and the level tool action set changes them), `links` (topdown: `from {RX RY} side north/south/east/west to {RX RY}`), `palettes` (NES: 4 color sets of 4 colors, the same color 0), `attrs` (NES: the set 0 to 3 of each 2 x 2 tiles, a row for each 2 rows) |
| `sounds/NAME.sound` | sound | `chip` (sid or apu), `name`, `description` (the words of the person), and the parameters of the chip: the Sound tab lists each one with its range |
| `music/NAME.tune` | tune | `chip`, `name`, `description`, `bpm` (a beat is 4 steps), `steps`, `tracks` (at most 3 for sid, 4 for apu: dicts of `name`, `sound` (sound parameters with no freq), `notes` (a flat list STEP NOTE LENGTH, as `0 C4 2`; one note at a time on a track))) |
| `game.tcl` | game script | C64: the 6502 subset of Tcl of ztcl::c64. NES: the same subset; the build puts `build/nes-lib.tcl` first (read it after the tool `build`): `level_NAME_show`, `level_NAME_scroll`, `level_NAME_solid`, `sprite_NAME_show SLOT FRAME X Y FLIP`, `tune_NAME_start` and `tune_NAME_tick`, `sound_NAME_play`, `nes_pad`, and `nes_wait` once a frame |

In a C64 multicolor sprite the index is the bit pair: 1 is mc1 ($D025), 2 the sprite color, 3 mc2 ($D026).

## The person points at things

The person clicks a tile, an object, a pixel region, or a point of a sound plot, then says a short request such as "make this longer". "This", "that", "here", and "it" mean the selection: the selected line of the message names it, and the `selection` tool gives the details. It gives a line of text and a dict: the file, the layer, the tile key and name, the cell, the run of the same tile on the row, the object with its id and props, or the frame and the pixel rectangle. The file `.gamekit/selection.txt` has the same text.

## The tools of the gamekit MCP server

| Tool | Use |
|---|---|
| `selection` | What the person pointed at last. |
| `project` | The target, the files of each kind, the open tab, and the problems of each file. |
| `check` | The problems of one file, from the same checks that the editors run. Call it after each edit. |
| `screenshot` | A PNG of an editor (`sprites`, `levels`, `sound`, `game`) or of the window. |
| `open` | Show a file in its editor. |
| `select` | Point at a part for the person: a level cell, a sprite rectangle. |
| `play` | Play a sound file. |
| `build` | Build the game of the target, and run it in the simulator when the target has one. |
| `level` | Change the tiles or the objects of a level, as the Levels tab does. |
| `tune` | Make, play, or export a tune. |
| `avatar`, `voice`, `preview` | Bit's own look and voice. |
| `detail` | The detail level of the answers. |
| `undo` | Put back the last change. |
| `game` | Play the game in the Game tab (NES now), hold buttons for some frames and get a PNG of its screen, or read a byte of its RAM. |
| `log` | The messages of the app since the last call. |

A good cycle: call `selection`, edit the file, call `check`, then `screenshot` to see the result.

## Sounds

The person describes a sound in words. Write the parameters of the chip that make it, and keep the words in `description`. The Sound tab plots the waveform, the envelope, the pitch, the filter, and the output, and plays the sound.
}
}

proc gk::template::mcpJson {} {
    set exe [string map {\\ \\\\ \" \\\"} $::gk::exe]
    return "\{\n  \"mcpServers\": \{\n    \"gamekit\": \{\n      \"command\": \"$exe\",\n      \"args\": \[\"--mcp\", \".\"\]\n    \}\n  \}\n\}\n"
}

# 1 when HAVE is the .mcp.json of WANT with another command path: the
# text of an earlier gamekit, which setup writes again. A file with any
# other change stays.
proc gk::template::sameMcpExcept {have want} {
    set re {"command": "[^\n]*",\n}
    regsub $re $have {} a
    regsub $re $want {} b
    expr {$a eq $b}
}

# Writes the files of the agent program that the folder does not have,
# and a demo project when the folder has no project.gk and no asset.
# `demo` is c64, nes, maze, or "" for none.
proc gk::template::setup {{demo c64}} {
    file mkdir [gk::files::abs .gamekit]
    if {![file exists [gk::files::abs project.gk]] && ![llength [gk::files::all]] && $demo ne ""} {
        gk::sample::make $demo
        set ::gk::template::fresh 1
        set ::gk::template::demo $demo
    }
    set target [string toupper [dict get [gk::files::project] target]]
    if {$target eq "C64"} {set target "Commodore 64"}
    variable claude_md
    variable old
    set text [string map [list TARGET $target] $claude_md]
    set path [gk::files::abs CLAUDE.md]
    if {![file exists $path]} {
        gk::files::write CLAUDE.md $text
    } else {
        # A file of gamekit has the text of a target, so a switch of the
        # target rewrites it; other files are kept.
        set have [gk::files::readBytes CLAUDE.md]
        set texts {}
        foreach t {{Commodore 64} NES} {
            lappend texts [encoding convertto utf-8 [string map [list TARGET $t] $claude_md]]
        }
        if {([zlib crc32 $have] in $old || $have in $texts) && $have ne [encoding convertto utf-8 $text]} {
            gk::files::write CLAUDE.md $text
        }
    }
    # The file has the selection of the last session until now.
    gk::sel::save
    if {$::gk::exe ne ""} {
        set want [mcpJson]
        if {![file exists [gk::files::abs .mcp.json]]} {
            gk::files::write .mcp.json $want
        } else {
            set have [gk::files::read .mcp.json]
            if {$have ne $want && [sameMcpExcept $have $want]} {
                gk::files::write .mcp.json $want
            }
        }
    }
}
