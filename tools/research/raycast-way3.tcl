# Way 3 of docs/dev/research/c64-raycast.md: 80 columns in a multicolor
# bitmap.
#
# The rays are the rays of way 2: the tables of the export of the same
# map (research::way2::export, the map at $5000 and the deltas at
# $CB00), with the start of a walk from a multiply, for each of 80
# columns of 2 multicolor pixels. The distance gives the top of the wall
# from the table of heights of the middle band ($6000). Each column is
# then 200 lines of the bitmap, 8 lines in each of 25 rows of 320
# bytes: a read, a mask, and a write for each line, in the ceiling (00),
# the wall (11), and the floor (01). The bitmap is at $9000, which the
# simulator counts the same as the RAM that a VIC-II bank shows.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval research::way3 {
    variable moves {turn}
}

proc research::way3::script {frames move} {
    set s "[research::way2::export]\n"
    append s {
set pa 0
set ppx 40
set ppy 40
proc ray {a} {
    global ppx ppy
    set s [ztcl::board::peek [expr {20736 + $a}]]
    set dx [expr {[ztcl::board::peek [expr {-13568 + $a}]] + [ztcl::board::peek [expr {-13312 + $a}]] * 256}]
    set dy [expr {[ztcl::board::peek [expr {-13056 + $a}]] + [ztcl::board::peek [expr {-12800 + $a}]] * 256}]
    set f [expr {$ppx & 15}]
    set g [expr {$ppy & 15}]
    if {$s & 1} {set stx 1; set sx [expr {((16 - $f) * $dx) >> 4}]} else {set stx -1; set sx [expr {($f * $dx) >> 4}]}
    if {$s & 2} {set sty 16; set sy [expr {((16 - $g) * $dy) >> 4}]} else {set sty -16; set sy [expr {($g * $dy) >> 4}]}
    set cell [expr {20480 + ($ppy >> 4) * 16 + ($ppx >> 4)}]
    while {1} {
        if {$sx < $sy} {
            incr cell $stx
            if {[ztcl::board::peek $cell]} {return $sx}
            if {$sx > 2000} {return 255}
            incr sx $dx
        } else {
            incr cell $sty
            if {[ztcl::board::peek $cell]} {return $sy}
            if {$sy > 2000} {return 255}
            incr sy $dy
        }
    }
}
proc frame {} {
    global pa
    for {set c 0} {$c < 80} {incr c} {
        set d [ray [expr {($pa + ($c - 40) * 43 / 80) & 255}]]
        if {$d > 255} {set d 255}
        set t [ztcl::board::peek [expr {24576 + $d}]]
        set b [expr {200 - $t}]
        if {$c & 1} {set keep 240; set wall 15; set floor 5} else {set keep 15; set wall 240; set floor 80}
        set p [expr {-28672 + ($c >> 1) * 8}]
        set y 0
        for {set r 0} {$r < 25} {incr r} {
            for {set l 0} {$l < 8} {incr l} {
                set v [expr {[ztcl::board::peek $p] & $keep}]
                if {$y >= $b} {
                    set v [expr {$v | $floor}]
                } elseif {$y >= $t} {
                    set v [expr {$v | $wall}]
                }
                ztcl::board::poke $p $v
                incr p
                incr y
            }
            incr p 312
        }
    }
}
}
    append s "for {set i 0} {\$i < $frames} {incr i} {\n"
    append s "    set pa \[expr {(\$pa + 4) & 255}\]\n"
    append s "    frame\n}\nputs done\n"
}
