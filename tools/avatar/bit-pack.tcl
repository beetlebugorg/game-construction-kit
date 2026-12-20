# Writes the look of Bit that ships with gamekit, assets/bit/, as an
# avatar pack (docs/avatars.md), from the art below: the grid of Bit with
# no eyes and no mouth, then the eyes of each state, the mouth shapes,
# and the blink. Run it with `gamekit --script tools/avatar/bit-pack.tcl`
# in the folder of the repository after a change of the art.
#
# The art is a separate work under CC BY-NC 4.0 (assets/bit/LICENSE.txt);
# this script is GPL.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

set base {
    ......oaao......
    ......oaao......
    .......ss.......
    ....oooooooo....
    ...obbbbbbbbo...
    ..obhhbbbbbbbo..
    ..obhbbbbbbbbo..
    ..obbbbbbbbbbo..
    ..obbbbbbbbbbo..
    ..obbbbbbbbbbo..
    ..obbbbbbbbbbo..
    ..obbbbbbbbbbo..
    ...obbbbbbbbo...
    ....oooooooo....
    ................
    .....dddddd.....
}
# o outline, s stick, b body, h shine, e eye and mouth, r tongue,
# d shadow; the light of each state gets its own letter.
set colors {o #1d2238 s #1d2238 b #5ad1e6 h #ffffff e #161a2e r #e0505a d #8f866f
    i #b9a66a l #4cd964 t #f3bd2c T #8a6d1a k #ff6b9d y #8a8fa3}

# A frame: the base with the light LIGHT, eyes on ROWS moved by DX, and
# the cells of EXTRA ({row col letter ...}).
proc frame {light rows dx {extra {}}} {
    set g [lmap r $::base {string map [list a $light] [string trim $r]}]
    foreach r $rows {
        foreach c {5 6 9 10} {
            set c [expr {$c + $dx}]
            set row [lindex $g $r]
            lset g $r [string replace $row $c $c e]
        }
    }
    foreach {r c ch} $extra {
        lset g $r [string replace [lindex $g $r] $c $c $ch]
    }
    return $g
}

set think {}
foreach dx {0 0 1 1 0 0 -1 -1} light {t T t T t T t T} {lappend think [frame $light {6 7} $dx]}
set p [dict create name Bit size {16 16} colors $colors schemes {
    light {#b9a66a #7a6a33 #4cd964 #1f7a35 #f3bd2c #8a6200 #8a6d1a #5c4800 #ff6b9d #b8285c #8a8fa3 #5d6178}
    dark {#1d2238 #e8eefc #8f866f #54648f}
}]
dict set p lights {idle #b9a66a listening #4cd964 thinking #f3bd2c speaking #ff6b9d sorry #8a8fa3 download #b9a66a}
dict set p states idle [dict create fps 1 frames [list [frame i {7 8} 0]]]
dict set p states listening [dict create fps 1 frames [list [frame l {6 7 8} 0]]]
dict set p states thinking [dict create fps 3 frames $think]
dict set p states speaking [dict create fps 1 frames [list [frame k {7 8} 0]]]
dict set p states sorry [dict create fps 1 frames [list [frame y {8 9} 0 {10 7 e 10 8 e 11 6 e 11 9 e}]]]
dict set p states download [dict create fps 1 frames [list [frame i {7 8} 0]]]
dict set p mouth [dict create anchor {6 10} on {idle listening thinking speaking download} shapes {
    rest {eeee ....}
    E {erre ....}
    A {eeee erre}
    open {erre erre}
    O {.ee. erre}
}]
dict set p blink [dict create anchor {5 7} frames {{bb..bb ee..ee}}]
gk::avatar::save $p assets/bit
puts "wrote assets/bit"
exit
