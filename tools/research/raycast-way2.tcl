# Way 2 of docs/dev/research/c64-raycast.md: the raycaster in character
# mode of the export of a first person level (src/target/c64/maze.tcl),
# 20 columns of 2 characters, on the map of research::map with the wall
# tiles of the Star Maze demo. A turn adds 4 to the angle (5.6 degrees),
# and a walk adds 2/16 of a cell on x. The frame is level_lvl_frame, so
# the measure follows each change of the export.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval research::way2 {
    variable moves {turn walk}
    variable text ""
}

# The export of the map as a first person level, once.
proc research::way2::export {} {
    variable text
    if {$text ne ""} {return $text}
    set src [gk::files::asset games/star-maze/tilesets/walls.tiles]
    if {$src eq ""} {error "no tile set games/star-maze/tilesets/walls.tiles in the assets"}
    file mkdir [gk::files::abs tilesets]
    file copy -force $src [gk::files::abs tilesets/walls.tiles]
    set d [gk::level::new firstperson 16 16]
    dict set d tileset walls
    set rows {}
    set map [research::map]
    for {set y 0} {$y < 16} {incr y} {
        lappend rows [string map {0 . 1 S} [join [lrange $map [expr {$y * 16}] [expr {$y * 16 + 15}]] ""]]
    }
    dict set d layers walls $rows
    dict set d objects {{id 1 kind spawn x 2 y 2 props {dir east}}}
    gk::level::save levels/lvl.level $d
    set text [gk::c64::exportMaze levels/lvl.level]
    return $text
}

proc research::way2::script {frames move} {
    set s "[export]\nlevel_lvl_show\nfor {set i 0} {\$i < $frames} {incr i} {\n"
    if {$move eq "turn"} {
        append s "    set l_lvl_pa \[expr {(\$l_lvl_pa + 4) & 255}\]\n"
    } else {
        append s "    incr l_lvl_px 2\n"
    }
    append s "    level_lvl_frame\n}\nputs done\n"
}
