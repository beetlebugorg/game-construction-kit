# The model of the levels, with no UI.
#
# A level file (`levels/NAME.level`) is a dict:
#
#   name      the title of the level
#   kind      side (a side scroller) or topdown (a grid of rooms)
#   tileset   the name of a tile set in tilesets/
#   width, height   the size of the map in tiles
#   room      topdown only: {w N h N}, the size of a room in tiles
#   layers    a dict: the name of each layer, and its rows; a row is a
#             string of tile keys, and `.` is no tile. The first layer
#             is at the back.
#   objects   a list of dicts: id, kind (spawn, enemy, item, platform,
#             door, trigger, or another word), x, y, w, h in tiles, and
#             props, a dict for the game
#   links     topdown only: a list of {from {RX RY} side north|south|
#             east|west to {RX RY}} for the exits of a room
#
# `hit` is the "point at it" query of the editor: the object or the tile
# under a cell, with its layer, its key, its tile, and its room. The
# selection of the editor is the dict of `hit`.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::level {}

proc gk::level::new {kind {w 32} {h 14}} {
    set d [dict create name Untitled kind $kind tileset "" width $w height $h]
    if {$kind eq "topdown"} {dict set d room {w 16 h 11}}
    dict set d layers [dict create ground [lrepeat $h [string repeat . $w]]]
    dict set d objects {}
    if {$kind eq "topdown"} {dict set d links {}}
    return $d
}

proc gk::level::load {rel} {
    set d [gk::files::readDict $rel]
    set kind [expr {[dict exists $d kind] ? [dict get $d kind] : "side"}]
    return [dict merge [new $kind 1 1] $d]
}

proc gk::level::text {d} {
    set out {}
    dict for {k v} $d {
        switch $k {
            layers {
                append out "layers \{\n"
                dict for {name rows} $v {
                    append out "    [list $name] \{\n"
                    foreach row $rows {append out "        $row\n"}
                    append out "    \}\n"
                }
                append out "\}\n"
            }
            objects - links {
                append out "$k \{\n"
                foreach o $v {append out "    [list $o]\n"}
                append out "\}\n"
            }
            default {append out "[list $k] [list $v]\n"}
        }
    }
    return $out
}

proc gk::level::save {rel d} {
    gk::files::write $rel [text $d]
}

# The tile set dict of a level, or an empty tile set.
proc gk::level::tileset {d} {
    set name [dict get $d tileset]
    if {$name ne "" && [file exists [gk::files::abs tilesets/$name.tiles]]} {
        return [gk::sprite::load tilesets/$name.tiles]
    }
    return {target nes palette {0x0f 0x00 0x10 0x30} tiles {}}
}

# A dict of key -> tile dict.
proc gk::level::tileIndex {tileset} {
    set out {}
    foreach t [dict get $tileset tiles] {dict set out [dict get $t key] $t}
    return $out
}

proc gk::level::layerNames {d} {
    dict keys [dict get $d layers]
}

proc gk::level::tileAt {d layer x y} {
    set rows [dict get $d layers $layer]
    set c [string index [lindex $rows $y] $x]
    return [expr {$c eq "" ? "." : $c}]
}

proc gk::level::setTile {d layer x y key} {
    set rows [dict get $d layers $layer]
    if {$y < 0 || $y >= [llength $rows]} {return $d}
    set row [lindex $rows $y]
    if {$x < 0 || $x >= [string length $row]} {return $d}
    lset rows $y [string replace $row $x $x $key]
    dict set d layers $layer $rows
    return $d
}

# The room {RX RY} of a cell of a topdown level, or "".
proc gk::level::roomOf {d x y} {
    if {[dict get $d kind] ne "topdown"} {return ""}
    set rw [dict get $d room w]
    set rh [dict get $d room h]
    return [list [expr {$x / $rw}] [expr {$y / $rh}]]
}

proc gk::level::objectsAt {d x y} {
    set out {}
    foreach o [dict get $d objects] {
        set ox [dict get $o x]
        set oy [dict get $o y]
        set ow [expr {[dict exists $o w] ? [dict get $o w] : 1}]
        set oh [expr {[dict exists $o h] ? [dict get $o h] : 1}]
        if {$x >= $ox && $x < $ox + $ow && $y >= $oy && $y < $oy + $oh} {lappend out $o}
    }
    return $out
}

proc gk::level::objectById {d id} {
    foreach o [dict get $d objects] {
        if {[dict get $o id] eq $id} {return $o}
    }
    return ""
}

# The selection for a click on cell x y. `layer` is the layer of the
# editor, or "" for the top layer with a tile. Objects come first,
# unless `objects` is 0.
proc gk::level::hit {d x y {layer ""} {objects 1}} {
    set sel [dict create editor level x $x y $y]
    if {$x < 0 || $y < 0 || $x >= [dict get $d width] || $y >= [dict get $d height]} {
        dict set sel what outside
        return $sel
    }
    set room [roomOf $d $x $y]
    if {$room ne ""} {
        dict set sel room $room
        lassign $room rx ry
        dict set sel roomcell [list [expr {$x - $rx * [dict get $d room w]}] [expr {$y - $ry * [dict get $d room h]}]]
        set exits {}
        foreach l [dict get $d links] {
            if {[dict get $l from] eq $room} {lappend exits [dict get $l side] [dict get $l to]}
        }
        dict set sel exits $exits
    }
    set objs [objectsAt $d $x $y]
    if {$objects && [llength $objs]} {
        dict set sel what object
        dict set sel object [lindex $objs end]
        if {[llength $objs] > 1} {dict set sel under [lrange $objs 0 end-1]}
        return $sel
    }
    set names [layerNames $d]
    if {$layer ne ""} {
        set order [list $layer]
    } else {
        set order [lreverse $names]
    }
    set ts [tileIndex [tileset $d]]
    foreach l $order {
        set k [tileAt $d $l $x $y]
        if {$k eq "." && $layer eq "" && $l ne [lindex $names 0]} continue
        dict set sel what tile
        dict set sel layer $l
        dict set sel tile $k
        if {[dict exists $ts $k]} {
            dict set sel tilename [dict get $ts $k name]
            dict set sel solid [dict get $ts $k solid]
        } elseif {$k eq "."} {
            dict set sel tilename empty
        } else {
            dict set sel tilename "unknown key"
        }
        # The run of the same tile on the row, so "make this longer"
        # has the span.
        set x0 $x
        while {$x0 > 0 && [tileAt $d $l [expr {$x0 - 1}] $y] eq $k} {incr x0 -1}
        set x1 $x
        while {$x1 < [dict get $d width] - 1 && [tileAt $d $l [expr {$x1 + 1}] $y] eq $k} {incr x1}
        dict set sel run [list $x0 $x1]
        return $sel
    }
    return $sel
}

# The problems of a level: rows of the wrong size, keys that the tile
# set has no tile for, objects outside the map, and bad links.
proc gk::level::check {d} {
    set out {}
    set w [dict get $d width]
    set h [dict get $d height]
    set keys [dict keys [tileIndex [tileset $d]]]
    if {[dict get $d kind] ni {side topdown}} {lappend out "kind must be side or topdown"}
    dict for {name rows} [dict get $d layers] {
        if {[llength $rows] != $h} {lappend out "layer $name has [llength $rows] rows: the height is $h"}
        set y 0
        foreach row $rows {
            if {[string length $row] != $w} {lappend out "layer $name row $y has [string length $row] tiles: the width is $w"}
            foreach c [lsort -unique [split $row ""]] {
                if {$c ne "." && [llength $keys] && $c ni $keys} {lappend out "layer $name row $y: no tile has the key $c"}
            }
            incr y
        }
    }
    set ids {}
    foreach o [dict get $d objects] {
        foreach k {id kind x y} {
            if {![dict exists $o $k]} {lappend out "an object has no $k: $o"}
        }
        if {![dict exists $o id]} continue
        set id [dict get $o id]
        if {$id in $ids} {lappend out "object id $id is used twice"}
        lappend ids $id
        if {[dict exists $o x] && ([dict get $o x] < 0 || [dict get $o x] >= $w || [dict get $o y] < 0 || [dict get $o y] >= $h)} {
            lappend out "object $id is outside the map"
        }
    }
    if {[dict get $d kind] eq "topdown"} {
        set rw [dict get $d room w]
        set rh [dict get $d room h]
        if {$w % $rw || $h % $rh} {lappend out "the map is not a whole number of rooms of $rw x $rh"}
        foreach l [dict get $d links] {
            if {[dict get $l side] ni {north south east west}} {lappend out "a link has the side [dict get $l side]"}
        }
    }
    return $out
}

# A one-line text of a selection of a level, for the status bar.
proc gk::level::describe {sel} {
    set where "([dict get $sel x],[dict get $sel y])"
    if {[dict exists $sel room]} {append where " in room [join [dict get $sel room] ,]"}
    switch [dict get $sel what] {
        object {
            set o [dict get $sel object]
            set text "[dict get $o kind] #[dict get $o id]"
            if {[dict exists $o type]} {append text " [dict get $o type]"}
            if {[dict exists $o w]} {append text " [dict get $o w]x[dict get $o h]"}
            return "$text at $where"
        }
        tile {
            set solid [expr {[dict exists $sel solid] && [dict get $sel solid] ? ", solid" : ""}]
            lassign [dict get $sel run] a b
            return "tile '[dict get $sel tile]' [dict get $sel tilename]$solid on layer [dict get $sel layer] at $where, run x $a to $b"
        }
        default {return "outside the map at $where"}
    }
}
