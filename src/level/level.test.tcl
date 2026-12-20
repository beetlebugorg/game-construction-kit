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
    list [dict get $sel file] [dict get $sel what] [dict get $sel object id] [string match "Selected levels/garden-1.level: platform #3*" [.status.sel cget -text]]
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
