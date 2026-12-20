# `./dev raycast ?WAY ...?`: measures the 3 ways of a first person view
# on the C64 of docs/dev/research/c64-raycast.md in the 6502 simulator
# of ztcl::c64, and prints the cycles of a frame and the frames a
# second of each.
#
# Each way is a file of this folder that gives the text of a script of
# the 6502 subset of Tcl: `research::wayN::script FRAMES MOVE`, which
# sets up the view and draws FRAMES frames, each after a turn (MOVE
# turn) or a step forward (MOVE walk). The cost of a frame is (the
# cycles of N frames - the cycles of 0 frames) / N, so the setup and the
# tables do not count. The frames a second are 985,248 / cycles, the
# clock of a PAL C64, with no bad lines.
#
# All 3 ways use one map of 16 x 16 cells (research::map): a closed
# border, a pillar every 4 cells, and a wall of 8 cells in the middle,
# with the player at the middle of cell 2, 2, looking east.
#
# The scripts need a ztcl::c64 with `ztcl::board::data`: a ztcl program
# from 2026-12-20 or later through GAMEKIT_ZTCL (gk::c64::backend).
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval research {
    variable dir [file dirname [info script]]
    variable frames 8
}

foreach f {raycast-way1.tcl raycast-way2.tcl raycast-way3.tcl} {
    source [file join $research::dir $f]
}

# The map: 256 bytes, row by row, 0 for a free cell and 1 for a wall.
proc research::map {} {
    set out {}
    for {set y 0} {$y < 16} {incr y} {
        for {set x 0} {$x < 16} {incr x} {
            set wall [expr {$x == 0 || $y == 0 || $x == 15 || $y == 15
                || ($x % 4 == 0 && $y % 4 == 0) || ($y == 8 && $x >= 4 && $x < 12)}]
            lappend out $wall
        }
    }
    return $out
}

# The cycles of one frame of WAY after MOVE, over N frames.
proc research::measure {way move {n 0}} {
    variable frames
    if {$n == 0} {set n $frames}
    set c {}
    foreach k [list 0 $n] {
        set r [gk::c64::run 200000000 [${way}::script $k $move]]
        if {[dict get $r status] eq "error" || [string trim [dict get $r out]] ne "done"} {
            error "$way $move: [dict get $r status]: [string trim [dict get $r out]]"
        }
        lappend c [dict get $r cycles]
    }
    expr {([lindex $c 1] - [lindex $c 0]) / $n}
}

proc research::run {args} {
    if {[catch {gk::c64::run 100000 "ztcl::board::data 0xC000 {1 2 3 4}\nputs ok"}]} {
        error "the ztcl::c64 of this gamekit has no ztcl::board::data: set GAMEKIT_ZTCL to a newer ztcl program"
    }
    if {[llength $args] == 0} {set args {way1 way2 way3}}
    set dir [file join [pwd] build/research]
    file mkdir $dir
    set old $::gk::project
    set ::gk::project $dir
    try {
        foreach way $args {
            if {[llength [info commands ::research::${way}::script]] == 0} {error "bad way \"$way\": must be way1, way2, or way3"}
            foreach move [set ${way}::moves] {
                set n [expr {$way eq "way3" ? 1 : 8}]
                set c [measure $way $move $n]
                puts [format "%-5s %-5s %10s cycles  %6.2f frames a second" $way $move [commas $c] [expr {985248.0 / $c}]]
                flush stdout
            }
        }
    } finally {
        set ::gk::project $old
    }
    return 0
}

proc research::commas {n} {
    set out ""
    while {[string length $n] > 3} {
        set out ,[string range $n end-2 end]$out
        set n [string range $n 0 end-3]
    }
    return $n$out
}
