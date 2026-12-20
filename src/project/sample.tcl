# The demo projects of a new folder: "Comet Garden" for the C64 and
# "Lantern Keep" for the NES. Each has a tile set, sprites, a side
# scroller or a grid of rooms, and sounds, so each editor has something
# to show. The art and the names are made up for gamekit.
#
# The files of the demos are a separate work under CC BY-NC 4.0
# (licenses/game-assets.txt), in assets/games/ of the source tree; this
# file copies the files of one demo into the project, with no change,
# all but the license note of the folder.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::sample {
    variable demos {c64 comet-garden nes lantern-keep}
}

# The files of folder DIR, as paths relative to DIR.
proc gk::sample::files {dir {prefix ""}} {
    set out {}
    foreach p [lsort [glob -nocomplain -directory [file join $dir $prefix] *]] {
        set rel [string trimleft [file join $prefix [file tail $p]] /]
        if {[file isdirectory $p]} {
            lappend out {*}[files $dir $rel]
        } elseif {$rel ne "LICENSE.txt"} {
            lappend out $rel
        }
    }
    return $out
}

# Makes a demo project in an empty folder.
proc gk::sample::make {target} {
    variable demos
    if {![dict exists $demos $target]} {error "bad target \"$target\": must be c64 or nes"}
    set dir [gk::files::asset games/[dict get $demos $target]]
    if {$dir eq ""} {error "the demo games of gamekit are missing: its share/gamekit folder is not beside the program"}
    foreach rel [files $dir] {
        set ch [open [file join $dir $rel] rb]
        set bytes [read $ch]
        close $ch
        gk::files::writeBytes $rel $bytes
    }
}
