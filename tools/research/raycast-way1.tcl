# Way 1 of docs/dev/research/c64-raycast.md: steps of a cell and turns
# of 90 degrees, as the dungeon games of the C64 drew them.
#
# The view is nested frames of characters, one for each depth from 0
# (the cell of the player) to 3. Each frame clears the screen with the
# ceiling and the floor, then, for each depth from 3 to 0, fills a block
# for the wall on the left, on the right, and ahead, with
# ztcl::board::fill (13 cycles a byte). The frame of depth D has the
# columns from X(D) to 39 - X(D) and the rows from Y(D) to 24 - Y(D).
# A turn or a step draws the whole screen again, so the two cost the
# same for one view.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval research::way1 {
    variable moves {turn step}
}

proc research::way1::script {frames move} {
    set s "ztcl::board::data 0xC000 {[research::map]}\n"
    append s {
set px 2
set py 2
set dir 0
set xs {0 6 12 16 18}
set ys {0 4 8 10 11}
set dxs {1 0 -1 0}
set dys {0 1 0 -1}
proc wall {x y} {
    if {$x < 0 || $y < 0 || $x > 15 || $y > 15} {return 1}
    return [ztcl::board::peek [expr {-16384 + $y * 16 + $x}]]
}
# A block of the screen at $0400: columns X0 to X1 - 1, rows Y0 to Y1 - 1.
proc block {x0 x1 y0 y1 ch} {
    set p [expr {1024 + $y0 * 40 + $x0}]
    set w [expr {$x1 - $x0}]
    for {set y $y0} {$y < $y1} {incr y} {
        ztcl::board::fill $p $w $ch
        incr p 40
    }
}
proc frame {} {
    global px py dir xs ys dxs dys
    ztcl::board::fill 1024 480 32
    ztcl::board::fill 1504 520 46
    set fx [lindex $dxs $dir]
    set fy [lindex $dys $dir]
    set lx $fy
    set ly [expr {-$fx}]
    for {set d 3} {$d >= 0} {incr d -1} {
        set cx [expr {$px + $fx * $d}]
        set cy [expr {$py + $fy * $d}]
        set x0 [lindex $xs $d]
        set x1 [lindex $xs [expr {$d + 1}]]
        set y0 [lindex $ys $d]
        set y1 [lindex $ys [expr {$d + 1}]]
        if {[wall [expr {$cx + $fx}] [expr {$cy + $fy}]]} {
            block $x1 [expr {40 - $x1}] $y1 [expr {25 - $y1}] 160
        }
        if {[wall [expr {$cx + $lx}] [expr {$cy + $ly}]]} {
            block $x0 $x1 $y0 [expr {25 - $y0}] 102
        }
        if {[wall [expr {$cx - $lx}] [expr {$cy - $ly}]]} {
            block [expr {40 - $x1}] [expr {40 - $x0}] $y0 [expr {25 - $y0}] 102
        }
    }
}
}
    append s "for {set i 0} {\$i < $frames} {incr i} {\n"
    if {$move eq "turn"} {
        append s "    set dir \[expr {(\$dir + 1) & 3}\]\n"
    } else {
        append s "    if {!\[wall \[expr {\$px + \[lindex \$dxs \$dir\]}\] \[expr {\$py + \[lindex \$dys \$dir\]}\]\]} {incr px \[lindex \$dxs \$dir\]} else {set dir \[expr {(\$dir + 1) & 3}\]}\n"
    }
    append s "    frame\n}\nputs done\n"
}
