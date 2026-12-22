# The NES target. ztcl has no NES board yet (docs/dev/plan.md), so the
# game script does not build. The export writes `build/NAME.nes`: an
# NROM file whose CHR ROM has the tiles of each NES tile set, then the
# frames of each NES sprite, 16 bytes for each 8 x 8 tile, and whose
# program is the preview of `gamekit::nes preview`: the first screen
# (32 x 30 cells) of the first NES level, and the first frame of the
# first NES sprite that is no type of an object of the level (a key, an
# enemy) as a metasprite of 2 x 2 tiles at the spawn object, which the
# pad moves. The Game tab plays the file in the NES machine.
# The export also writes `build/chr-map.txt`, the tile number of each
# tile and frame.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::nes {}

proc gk::nes::chr {} {
    variable base
    set base {}
    set chr {}
    set map {}
    foreach kind {tiles sprite} {
        foreach rel [gk::files::assets $kind] {
            set d [gk::sprite::load $rel]
            if {[gk::sprite::target $d] ne "nes"} continue
            set i 0
            dict set base $rel [expr {[string length $chr] / 16}]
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
    set rel [gk::nes::romName]
    gk::files::writeBytes $rel [gamekit::nes preview $chr {*}[screen]]
    gk::files::write build/chr-map.txt "[join $map \n]\n"
    set note ""
    if {[string length $chr] > 8192} {set note " The CHR data has [string length $chr] bytes; the file keeps the first 8192."}
    if {[string length $chr] > 4096} {append note " The preview shows only tiles 0 to 255: the rest show as other tiles."}
    variable screenNotes
    foreach n $screenNotes {append note " $n"}
    return "$rel: [expr {[string length $chr] / 16}] tiles in the CHR ROM, and the preview program: the first screen of the first level, and the first sprite on the pad.$note"
}

# The NES sprites of the project: first the ones that are no type of an
# object of LEVEL, then the others.
proc gk::nes::playerFirst {level} {
    set types {}
    if {[dict exists $level objects]} {
        foreach o [dict get $level objects] {if {[dict exists $o type]} {lappend types [dict get $o type]}}
    }
    set first {}
    set rest {}
    foreach rel [gk::files::assets sprite] {
        if {[gk::sprite::target [gk::sprite::load $rel]] ne "nes"} continue
        if {[file rootname [file tail $rel]] in $types} {lappend rest $rel} else {lappend first $rel}
    }
    return [concat $first $rest]
}

# The arguments of `gamekit::nes preview` after CHR: the names, the
# palette, the 4 tiles of the sprite, its x and y, and the attribute
# table. The 4 background palettes are the color sets of the level
# (gk::level::palettes), and the attribute table has the set of each
# area of 2 x 2 tiles. Call after chr.
proc gk::nes::screen {} {
    variable base
    variable screenNotes {}
    set far 0
    set names [lrepeat 960 0]
    set palette [lrepeat 32 15]
    set sprite {0 0 0 0}
    set x 120
    set y 112
    set level {}
    set attrs [lrepeat 64 0]
    foreach rel [gk::files::assets level] {
        set d [gk::level::load $rel]
        set ts [gk::level::tileset $d]
        if {[gk::sprite::target $ts] eq "nes"} {set level $d; break}
    }
    if {[dict size $level]} {
        set ts [gk::level::tileset $level]
        set first [expr {[dict exists $base tilesets/[dict get $level tileset].tiles] ? [dict get $base tilesets/[dict get $level tileset].tiles] : 0}]
        set index {}
        set i 0
        foreach t [dict get $ts tiles] {dict set index [dict get $t key] [expr {$first + $i}]; incr i}
        set layers [gk::level::layerNames $level]
        for {set cy 0} {$cy < min(30, [dict get $level height])} {incr cy} {
            for {set cx 0} {$cx < min(32, [dict get $level width])} {incr cx} {
                foreach layer $layers {
                    set k [gk::level::tileAt $level $layer $cx $cy]
                    if {$k ne "." && [dict exists $index $k]} {
                        set n [dict get $index $k]
                        if {$n > 255} {set far 1}
                        lset names [expr {$cy * 32 + $cx}] [expr {$n & 255}]
                    }
                }
            }
        }
        set p 0
        foreach set [gk::level::palettes $level] {
            set pal [lmap n [lrange $set 0 3] {expr {[gk::sprite::num $n] & 63}}]
            foreach n $pal j {0 1 2 3} {if {$n ne ""} {lset palette [expr {$p * 4 + $j}] $n}}
            incr p
        }
        set attrs [gk::level::attrBytes $level]
        if {$far} {lappend screenNotes "The level [file rootname [file tail $rel]] uses tiles past 256: the NES name table addresses 256 tiles, so those cells show other tiles."}
        foreach o [dict get $level objects] {
            if {[dict get $o kind] eq "spawn"} {
                set x [expr {max(0, min(240, [dict get $o x] * 8))}]
                set y [expr {max(0, min(216, [dict get $o y] * 8))}]
                if {$x != [dict get $o x] * 8 || $y != [dict get $o y] * 8} {
                    lappend screenNotes "The spawn of the level [file rootname [file tail $rel]] is outside the preview screen: the preview puts it at the edge."
                }
                break
            }
        }
    }
    # With no NES sprite, the metasprite goes below the screen (line 240).
    set y 240
    foreach rel [playerFirst $level] {
        set d [gk::sprite::load $rel]
        if {[dict exists $level objects]} {
            foreach o [dict get $level objects] {
                if {[dict get $o kind] eq "spawn"} {set y [expr {max(0, min(216, [dict get $o y] * 8))}]; break}
            }
        }
        if {$y == 240} {set y 112}
        set t [dict get $base $rel]
        set f [lindex [gk::sprite::frames $d] 0]
        # The 2 x 2 tiles of the metasprite are the tiles of the frame,
        # and a tile outside the frame repeats the nearest one of it.
        set cols [expr {max(1, [string length [lindex $f 0]] / 8)}]
        set rows [expr {max(1, [llength $f] / 8)}]
        set sprite {}
        set spriteFar 0
        foreach {r c} {0 0 0 1 1 0 1 1} {
            set n [expr {$t + min($r, $rows - 1) * $cols + min($c, $cols - 1)}]
            if {$n > 255} {set spriteFar 1}
            lappend sprite [expr {$n & 255}]
        }
        if {$spriteFar} {lappend screenNotes "The sprite [file rootname [file tail $rel]] is past tile 256: its tiles show other tiles."}
        set pal [lmap n [lrange [dict get $d palette] 0 3] {expr {[gk::sprite::num $n] & 63}}]
        foreach n $pal j {16 17 18 19} {lset palette $j $n}
        break
    }
    return [list $names $palette $sprite $x $y $attrs]
}
