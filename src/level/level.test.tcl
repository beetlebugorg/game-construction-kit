# Tests of the level model (src/level/model.tcl) and the level editor:
# the "point at it" query, the checks, and the clicks of the canvas.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later


test level-hit-tile {
    set d [gk::level::load levels/garden-1.level]
    set s [gk::level::hit $d 5 11]
    list [dict get $s what] [dict get $s layer] [dict get $s tile] [dict get $s tilename] [dict get $s solid] [dict get $s run]
} {tile ground G grass 1 {0 17}}

test level-hit-object {
    set d [gk::level::load levels/garden-1.level]
    set s [gk::level::hit $d 19 8]
    list [dict get $s what] [dict get $s object id] [dict get $s object kind] [dict get $s object w]
} {object 3 platform 3}

test level-hit-no-objects {
    set d [gk::level::load levels/garden-1.level]
    dict get [gk::level::hit $d 19 8 "" 0] what
} tile

test level-hit-back-layer {
    set d [gk::level::load levels/garden-1.level]
    set s [gk::level::hit $d 7 6]
    list [dict get $s layer] [dict get $s tilename]
} {back stem}

test level-hit-outside {
    dict get [gk::level::hit [gk::level::load levels/garden-1.level] 99 2] what
} outside

test level-describe {
    gk::level::describe [gk::level::hit [gk::level::load levels/garden-1.level] 5 11]
} {tile 'G' grass, solid on layer ground at (5,11), run x 0 to 17}

test level-topdown-room {
    gk::test::in $gk::test::nesdir {
        set d [gk::level::load levels/keep.level]
        set s [gk::level::hit $d 20 3]
        list [dict get $s what] [dict get $s room] [dict get $s roomcell] [dict get $s exits] [dict get $s object type]
    }
} {object {1 0} {4 3} {west {0 0}} key}

test level-check-good {
    list [gk::level::check [gk::level::load levels/garden-1.level]] \
        [gk::test::in $gk::test::nesdir {gk::level::check [gk::level::load levels/keep.level]}]
} {{} {}}

test level-check-bad {
    set d [gk::level::load levels/garden-1.level]
    set rows [dict get $d layers ground]
    lset rows 0 [string range [lindex $rows 0] 1 end]
    lset rows 1 [string replace [lindex $rows 1] 0 0 Z]
    dict set d layers ground $rows
    dict set d objects [concat [dict get $d objects] {{id 1 kind enemy x 100 y 1}}]
    gk::level::check $d
} {{layer ground row 0 has 47 tiles: the width is 48} {layer ground row 1: no tile has the key Z} {object id 1 is used twice} {object 1 is outside the map}}

test level-set-tile {
    set d [gk::level::load levels/garden-1.level]
    set d [gk::level::setTile $d ground 3 9 B]
    list [gk::level::tileAt $d ground 3 9] [gk::level::tileAt [gk::level::setTile $d ground 999 9 B] ground 999 9]
} {B .}

test level-round-trip {
    set d [gk::level::load levels/garden-1.level]
    gk::level::save levels/copy.level $d
    set e [gk::level::load levels/copy.level]
    file delete [gk::files::abs levels/copy.level]
    expr {$d eq $e}
} 1

# A click on the canvas of the editor gives the selection and the text
# of the status bar.
test leveled-click {
    gk::app::show levels
    gk::leveled::open levels/garden-1.level
    set ::gk::leveled::tool select
    set s [expr {8 * $::gk::leveled::zoom}]
    $::gk::leveled::w.main.view.c xview moveto 0
    $::gk::leveled::w.main.view.c yview moveto 0
    set c $::gk::leveled::w.main.view.c
    gk::leveled::press [expr {19 * $s + 2 - [$c canvasx 0]}] [expr {8 * $s + 2 - [$c canvasy 0]}]
    set sel [gk::sel::get]
    list [dict get $sel file] [dict get $sel what] [dict get $sel object id] [string match "You picked platform #3*" [.status.sel cget -text]]
} {levels/garden-1.level object 3 1}

test leveled-selection-file {
    string match "levels/garden-1.level: platform #3*" [gk::files::read .gamekit/selection.txt]
} 1

test leveled-paint {
    gk::leveled::open levels/garden-1.level
    set ::gk::leveled::tool paint
    set ::gk::leveled::layer ground
    set ::gk::leveled::paintkey B
    gk::leveled::paintCell 2 9
    gk::leveled::release
    set ::gk::leveled::tool select
    set ::gk::leveled::layer ""
    gk::level::tileAt [gk::level::load levels/garden-1.level] ground 2 9
} B

test leveled-reload-on-change {
    gk::leveled::open levels/garden-1.level
    set d [gk::level::load levels/garden-1.level]
    dict set d name {Garden One}
    gk::level::save levels/garden-1.level $d
    gk::app::fileChanged levels/garden-1.level
    dict get $::gk::leveled::d name
} {Garden One}

# The tools of the tiles, on a new level of 8 x 5.
test level-tools {
    set d [gk::level::new side 8 5]
    set d [gk::level::box $d ground 0 0 4 3 W]
    set d [gk::level::fill $d ground 2 2 F]
    set d [gk::level::line $d ground 5 0 7 2 L]
    set clip [gk::level::copy $d ground 0 0 1 1]
    set d [gk::level::paste $d ground 6 3 $clip]
    dict get $d layers ground
} {WWWWWL.. WFFFW.L. WFFFW..L WWWWW.WW ......WF}

test level-place {
    set d [gk::level::new side 10 5]
    set d [gk::level::place $d item coin 3 2 4 {value 1}]
    set d [gk::level::place $d item coin 1 2 4]
    set r [lmap o [dict get $d objects] {list [dict get $o id] [dict get $o x] [dict get $o type]}]
    catch {gk::level::place $d item coin 9 2 4} m
    lappend r $m
} {{1 2 coin} {2 4 coin} {3 6 coin} {4 3 coin} {there is no room for 6 more on this row}}

# "Put 3 coins here": the MCP tool places them at the cell that the
# person clicked, and the undo takes them away.
test level-tool-here {
    gk::app::openFile levels/garden-1.level
    gk::leveled::selectCell 10 4
    set n0 [llength [dict get [gk::level::load levels/garden-1.level] objects]]
    gk::tools::level {path levels/garden-1.level action place args {kind item type coin n 3}}
    set objs [dict get [gk::level::load levels/garden-1.level] objects]
    set r [list [expr {[llength $objs] - $n0}] [dict get [lindex $objs end] y]]
    gk::undo::oops
    lappend r [expr {[llength [dict get [gk::level::load levels/garden-1.level] objects]] - $n0}]
} {3 4 0}

# The Fill tool of the editor: a click fills the area under it.
test level-editor-fill {
    gk::app::openFile levels/garden-1.level
    set gk::leveled::layer ""
    set gk::leveled::paintkey B
    set before [gk::level::tileAt $gk::leveled::d [gk::leveled::toolLayer] 0 0]
    set gk::leveled::start {0 0}
    gk::leveled::useTool fill 0 0
    gk::leveled::release
    set gk::leveled::tool select
    list [gk::level::tileAt [gk::level::load levels/garden-1.level] [gk::leveled::toolLayer] 0 0] [expr {$before ne "B"}]
} {B 1}

# A resize keeps the tiles at their place from the top left, adds empty
# cells, moves the objects with LEFT and TOP, and names what falls off.
test level-resize {
    set d [gk::level::new side 4 2]
    set d [gk::level::box $d ground 0 0 3 1 W 1]
    set d [gk::level::place $d item coin 2 0 1]
    lassign [gk::level::resize $d 5 3 1 0] a dropped
    set r [list [dict get $a layers ground] [lmap o [dict get $a objects] {dict get $o x}] $dropped]
    lassign [gk::level::resize $d 2 2] b dropped
    lappend r [dict get $b layers ground] [llength [dict get $b objects]] $dropped [gk::level::check $b]
} {{.WWWW .WWWW .....} {1 3} {} {WW WW} 1 {{coin 2 at 2,1}} {}}

test level-resize-topdown {
    set d [gk::level::load levels/garden-1.level]
    set r [catch {gk::level::resize [gk::level::new topdown 32 22] 40 22} m]
    lappend r $m
    set t [gk::level::new topdown 32 22]
    dict set t links {{from {0 0} side east to {1 0}} {from {0 1} side east to {1 1}}}
    lassign [gk::level::resize $t 32 11] t2 dropped
    lappend r [llength [dict get $t2 links]] $dropped
} {1 {a topdown level grows and shrinks by whole rooms of 16 x 11 tiles} 1 {{the exit from room 0,1 to room 1,1}}}

# By voice: a shrink that takes objects away changes nothing until the
# agent asks again with force 1.
test level-tool-resize {
    set rel levels/garden-1.level
    set d [gk::level::load $rel]
    set n [llength [dict get $d objects]]
    set a [lindex [lindex [gk::tools::level [list path $rel action resize args {w 10}]] 0] 1]
    set same [expr {[dict get [gk::level::load $rel] width] == 48}]
    set b [lindex [lindex [gk::tools::level [list path $rel action resize args {w 60}]] 0] 1]
    set w60 [dict get [gk::level::load $rel] width]
    set n60 [llength [dict get [gk::level::load $rel] objects]]
    gk::undo::oops
    list [string match "No change: the new size would take away *" $a] $same $b $w60 [expr {$n60 == $n}] [dict get [gk::level::load $rel] width]
} {1 1 {levels/garden-1.level is now 60x14} 60 1 48}

# A drag of the right grip to the left stops at the last object, and
# says so; a drag to the right makes the map wider.
test level-editor-grip {
    gk::app::openFile levels/garden-1.level
    set c $gk::leveled::w.main.view.c
    $c xview moveto 0
    $c yview moveto 0
    set s [expr {8 * $gk::leveled::zoom}]
    lassign [$c coords gripright] x0 y0 x1 y1
    set gx [expr {int(($x0 + $x1) / 2 - [$c canvasx 0])}]
    set gy [expr {int(($y0 + $y1) / 2 - [$c canvasy 0])}]
    set grip [gk::leveled::gripAt $gx $gy]
    gk::leveled::press $gx $gy
    gk::leveled::motion [expr {$s / 2}] $gy
    gk::leveled::release [expr {$s / 2}] $gy
    set d [gk::level::load levels/garden-1.level]
    lassign [gk::level::minSize $d] mw
    set r [list $grip [expr {[dict get $d width] == $mw}] [expr {$gk::leveled::note ne ""}]]
    gk::undo::oops
    set r
} {right 1 1}
