# A group of objects of a level: picked by a drag box, by shift and
# click, or by words ("all the coins"), then moved, deleted, or changed
# at once.
#
# The selection of a group is a dict like the selection of one object,
# with `what objects`, `ids` (the ids, in the order of the level), and
# `objects` (their dicts); `x` and `y` are the cell of the first one.
# `ids` gives the ids of the objects that a selection names, so a
# change by Bit with no `which` goes to the group, or to the one object
# that the child clicked.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::group {}

# The ids of the objects of D with a cell in the box of the two corners.
proc gk::group::inBox {d x0 y0 x1 y1} {
    lassign [list [expr {min($x0, $x1)}] [expr {min($y0, $y1)}] [expr {max($x0, $x1)}] [expr {max($y0, $y1)}]] ax ay bx by
    set out {}
    foreach o [dict get $d objects] {
        set ox [dict get $o x]
        set oy [dict get $o y]
        set ow [expr {[dict exists $o w] ? [dict get $o w] : 1}]
        set oh [expr {[dict exists $o h] ? [dict get $o h] : 1}]
        if {$ox <= $bx && $ox + $ow - 1 >= $ax && $oy <= $by && $oy + $oh - 1 >= $ay} {lappend out [dict get $o id]}
    }
    return $out
}

# The selection of the objects IDS of D in file REL: one object as a
# click gives it, or a group.
proc gk::group::selection {d rel ids} {
    set objs [lmap o [dict get $d objects] {if {[dict get $o id] in $ids} {set o} continue}]
    if {![llength $objs]} {return {}}
    set first [lindex $objs 0]
    if {[llength $objs] == 1} {
        set sel [gk::level::hit $d [dict get $first x] [dict get $first y]]
        dict set sel what object
        dict set sel object $first
    } else {
        set sel [dict create editor level x [dict get $first x] y [dict get $first y] what objects \
            ids [lmap o $objs {dict get $o id}] objects $objs]
    }
    dict set sel file $rel
    dict set sel level [dict get $d name]
    dict set sel kind [dict get $d kind]
    return $sel
}

# The ids that selection SEL names in file REL: a group, one object, or
# none.
proc gk::group::ids {sel rel} {
    if {![dict exists $sel file] || [dict get $sel file] ne $rel || ![dict exists $sel what]} {return {}}
    switch [dict get $sel what] {
        objects {return [dict get $sel ids]}
        object {return [list [dict get $sel object id]]}
    }
    return {}
}

proc gk::group::describe {sel} {
    set names [lmap o [dict get $sel objects] {
        set t "[dict get $o kind] #[dict get $o id]"
        if {[dict exists $o type]} {append t " [dict get $o type]"}
        set t
    }]
    return "[llength $names] objects: [join $names {, }]"
}

# D with the objects IDS moved by DX DY cells. An object stays inside
# the map: the whole group moves only as far as its first object can go
# inside the map.
proc gk::group::move {d ids dx dy} {
    if {$dx == 0 && $dy == 0} {return $d}
    set w [dict get $d width]
    set h [dict get $d height]
    foreach o [dict get $d objects] {
        if {[dict get $o id] ni $ids} continue
        # An object outside the map does not limit the move, so it is not
        # clamped to the map edge.
        if {[dict get $o x] < 0 || [dict get $o y] < 0 || [dict get $o x] >= $w || [dict get $o y] >= $h} continue
        set ow [expr {[dict exists $o w] ? [dict get $o w] : 1}]
        set oh [expr {[dict exists $o h] ? [dict get $o h] : 1}]
        set dx [expr {max(-[dict get $o x], min($w - $ow - [dict get $o x], $dx))}]
        set dy [expr {max(-[dict get $o y], min($h - $oh - [dict get $o y], $dy))}]
    }
    set objs {}
    foreach o [dict get $d objects] {
        if {[dict get $o id] in $ids} {
            dict incr o x $dx
            dict incr o y $dy
        }
        lappend objs $o
    }
    dict set d objects $objs
    return $d
}

proc gk::group::delete {d ids} {
    dict set d objects [lmap o [dict get $d objects] {if {[dict get $o id] in $ids} continue; set o}]
    return $d
}
