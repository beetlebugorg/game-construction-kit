# The NES target. ztcl has no NES board yet (docs/dev/plan.md), so the
# game does not build or run. The export writes `build/NAME.nes`: an
# NROM file whose CHR ROM has the tiles of each NES tile set, then the
# frames of each NES sprite, 16 bytes for each 8 x 8 tile, and whose
# PRG ROM only stops the CPU (`gamekit::nes stubrom`). It also writes
# `build/chr-map.txt`, the tile number of each tile and frame.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::nes {}

proc gk::nes::chr {} {
    set chr {}
    set map {}
    foreach kind {tiles sprite} {
        foreach rel [gk::files::assets $kind] {
            set d [gk::sprite::load $rel]
            if {[gk::sprite::target $d] ne "nes"} continue
            set i 0
            foreach f [gk::sprite::frames $d] {
                set bytes [gamekit::sprite encode nes $f]
                lappend map "[format %3d [expr {[string length $chr] / 16}]] $rel frame $i ([expr {[string length $bytes] / 16}] tiles)"
                append chr $bytes
                incr i
            }
        }
    }
    return [list $chr $map]
}

proc gk::nes::export {} {
    lassign [chr] chr map
    set name [string tolower [dict get [gk::files::project] name]]
    regsub -all {[^a-z0-9]+} $name - name
    set rel build/[string trim $name -].nes
    gk::files::writeBytes $rel [gamekit::nes stubrom $chr]
    gk::files::write build/chr-map.txt "[join $map \n]\n"
    set note ""
    if {[string length $chr] > 8192} {set note " The CHR data has [string length $chr] bytes; the file keeps the first 8192."}
    return "$rel: [expr {[string length $chr] / 16}] tiles in the CHR ROM. The PRG ROM is a stub: no NES game backend yet.$note"
}
