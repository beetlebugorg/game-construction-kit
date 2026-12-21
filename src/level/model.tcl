# The model of the levels, with no UI.
#
# A level file (`levels/NAME.level`) is a dict:
#
#   name      the title of the level
#   kind      side (a side scroller), topdown (a grid of rooms), or
#             firstperson (a grid of walls, seen in 3D: firstperson.tcl)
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
#   palettes  NES only: the 4 color sets of the background
#   attrs     NES only: the color set of each area of 2 x 2 tiles
#
# `hit` is the "point at it" query of the editor: the object or the tile
# under a cell, with its layer, its key, its tile, and its room. The
# selection of the editor is the dict of `hit`.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::level {}

proc gk::level::new {kind {w 32} {h 14}} {
    if {$kind ni {side topdown firstperson}} {error "unknown level kind \"$kind\": use side, topdown, or firstperson"}
    set d [dict create name Untitled kind $kind tileset "" width $w height $h]
    if {$kind eq "topdown"} {dict set d room {w 16 h 11}}
    set layer [expr {$kind eq "firstperson" ? "walls" : "ground"}]
    dict set d layers [dict create $layer [lrepeat $h [string repeat . $w]]]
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
            objects - links - palettes {
                append out "$k \{\n"
                foreach o $v {append out "    [list $o]\n"}
                append out "\}\n"
            }
            attrs {
                append out "attrs \{\n"
                foreach row $v {append out "        $row\n"}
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
    if {[string length $key] != 1} {error "a tile key is one character, not \"$key\""}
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
    if {$rw < 1 || $rh < 1} {error "a room is at least 1 x 1 tiles, not $rw x $rh"}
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
    if {[dict get $d kind] ni {side topdown firstperson}} {lappend out "kind must be side, topdown, or firstperson"}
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
        if {[dict exists $o x] && [dict exists $o y] && ([dict get $o x] < 0 || [dict get $o x] >= $w || [dict get $o y] < 0 || [dict get $o y] >= $h)} {
            lappend out "object $id is outside the map"
        }
    }
    if {[dict get $d kind] eq "topdown"} {
        set rw [dict get $d room w]
        set rh [dict get $d room h]
        if {$rw < 1 || $rh < 1} {
            lappend out "a room is at least 1 x 1 tiles, not $rw x $rh"
        } elseif {$w % $rw || $h % $rh} {
            lappend out "the map is not a whole number of rooms of $rw x $rh"
        }
        foreach l [dict get $d links] {
            if {[dict get $l side] ni {north south east west}} {lappend out "a link has the side [dict get $l side]"}
        }
    }
    lappend out {*}[checkColors $d]
    lappend out {*}[gk::things::check $d]
    if {[dict get $d kind] eq "firstperson"} {lappend out {*}[gk::fp::check $d]}
    return $out
}

# A one-line text of a selection of a level, for the status bar.
proc gk::level::describe {sel} {
    if {[dict exists $sel what] && [dict get $sel what] eq "objects"} {return [gk::group::describe $sel]}
    set where "([dict get $sel x],[dict get $sel y])"
    if {[dict exists $sel room]} {append where " in room [join [dict get $sel room] ,]"}
    switch [dict get $sel what] {
        object {
            set o [dict get $sel object]
            set text "[dict get $o kind] #[dict get $o id]"
            if {[dict exists $o type]} {append text " [dict get $o type]"}
            if {[dict exists $o w]} {append text " [dict get $o w]x[dict get $o h]"}
            set s [gk::things::describe $o]
            if {$s ne ""} {append text " ($s)"}
            return "$text at $where"
        }
        tile {
            set solid [expr {[dict exists $sel solid] && [dict get $sel solid] ? ", solid" : ""}]
            lassign [dict get $sel run] a b
            set face [expr {[dict exists $sel face] ? ", its [dict get $sel face] face in the 3D view" : ""}]
            return "tile '[dict get $sel tile]' [dict get $sel tilename]$solid on layer [dict get $sel layer] at $where, run x $a to $b$face"
        }
        default {return "outside the map at $where"}
    }
}

# The tools of the tiles: fill, line, box, copy, and paste. Each gives
# the new level; a cell outside the map is left out.

# Fills the area of cells of the same tile as x y (4 neighbors) with KEY.
proc gk::level::fill {d layer x y key} {
    if {[string length $key] != 1} {error "a tile key is one character, not \"$key\""}
    set old [tileAt $d $layer $x $y]
    set rows [dict get $d layers $layer]
    if {$old eq $key || $y < 0 || $y >= [llength $rows] || $x < 0 || $x >= [string length [lindex $rows 0]]} {return $d}
    # The queue is a list read by index: lassign would copy the rest of
    # the list on each pop.
    set todo [list $x $y]
    set head 0
    while {$head < [llength $todo]} {
        set cx [lindex $todo $head]
        set cy [lindex $todo [expr {$head + 1}]]
        incr head 2
        if {$cy < 0 || $cy >= [llength $rows]} continue
        set row [lindex $rows $cy]
        if {$cx < 0 || $cx >= [string length $row]} continue
        set c [string index $row $cx]
        if {($c eq "" ? "." : $c) ne $old} continue
        lset rows $cy [string replace $row $cx $cx $key]
        lappend todo [expr {$cx + 1}] $cy [expr {$cx - 1}] $cy $cx [expr {$cy + 1}] $cx [expr {$cy - 1}]
    }
    dict set d layers $layer $rows
    return $d
}

# The cells of a line from x0 y0 to x1 y1 (Bresenham).
proc gk::level::lineCells {x0 y0 x1 y1} {
    set dx [expr {abs($x1 - $x0)}]
    set dy [expr {-abs($y1 - $y0)}]
    set sx [expr {$x0 < $x1 ? 1 : -1}]
    set sy [expr {$y0 < $y1 ? 1 : -1}]
    set err [expr {$dx + $dy}]
    set out {}
    while 1 {
        lappend out $x0 $y0
        if {$x0 == $x1 && $y0 == $y1} break
        set e2 [expr {2 * $err}]
        if {$e2 >= $dy} {incr err $dy; incr x0 $sx}
        if {$e2 <= $dx} {incr err $dx; incr y0 $sy}
    }
    return $out
}

proc gk::level::line {d layer x0 y0 x1 y1 key} {
    foreach {x y} [lineCells $x0 $y0 $x1 $y1] {set d [setTile $d $layer $x $y $key]}
    return $d
}

# A box from x0 y0 to x1 y1: its edge, or all of it when FILLED is 1.
# Each row is changed once. A setTile per cell copies the rows of the layer
# for each cell, which is slow on a large map.
proc gk::level::box {d layer x0 y0 x1 y1 key {filled 0}} {
    if {[string length $key] != 1} {error "a tile key is one character: got \"$key\""}
    lassign [list [expr {min($x0, $x1)}] [expr {min($y0, $y1)}] [expr {max($x0, $x1)}] [expr {max($y0, $y1)}]] ax ay bx by
    set rows [dict get $d layers $layer]
    for {set y [expr {max($ay, 0)}]} {$y <= $by && $y < [llength $rows]} {incr y} {
        set row [lindex $rows $y]
        set len [string length $row]
        if {$filled || $y == $ay || $y == $by} {
            # The whole run of the row inside the box.
            set from [expr {max($ax, 0)}]
            set to [expr {min($bx, $len - 1)}]
            if {$to >= $from} {set row [string replace $row $from $to [string repeat $key [expr {$to - $from + 1}]]]}
        } else {
            # Only the two sides of the box.
            foreach x [expr {$ax == $bx ? [list $ax] : [list $ax $bx]}] {
                if {$x >= 0 && $x < $len} {set row [string replace $row $x $x $key]}
            }
        }
        lset rows $y $row
    }
    dict set d layers $layer $rows
    return $d
}

# The tiles of a region: a list of rows.
proc gk::level::copy {d layer x0 y0 x1 y1} {
    set out {}
    for {set y [expr {min($y0, $y1)}]} {$y <= max($y0, $y1)} {incr y} {
        set row ""
        for {set x [expr {min($x0, $x1)}]} {$x <= max($x0, $x1)} {incr x} {append row [tileAt $d $layer $x $y]}
        lappend out $row
    }
    return $out
}

# Puts the ROWS of a copy with their top left at x y.
proc gk::level::paste {d layer x y rows} {
    set j 0
    foreach row $rows {
        set i 0
        foreach c [split $row ""] {
            set d [setTile $d $layer [expr {$x + $i}] [expr {$y + $j}] $c]
            incr i
        }
        incr j
    }
    return $d
}

# Places N objects of KIND and TYPE from x y to the right, one cell in
# two, each on a cell with no object (the next free cell). Gives the
# level; the new objects get the next ids.
proc gk::level::place {d kind type n x y {props {}}} {
    if {![string is integer -strict $n] || $n < 1 || $n > 50} {error "I can put from 1 to 50 things at a time"}
    if {$x < 0 || $y < 0 || $x >= [dict get $d width] || $y >= [dict get $d height]} {error "there is no place at $x,$y on the map"}
    set objs [dict get $d objects]
    set id 0
    foreach o $objs {set id [expr {max($id, [dict get $o id])}]}
    set w [dict get $d width]
    set cx $x
    for {set k 0} {$k < $n} {incr k} {
        while {$cx < $w && [llength [objectsAt $d $cx $y]]} {incr cx}
        if {$cx >= $w} {error "there is no room for [expr {$n - $k}] more on this row"}
        set o [dict create id [incr id] kind $kind]
        if {$type ne ""} {dict set o type $type}
        dict set o x $cx
        dict set o y $y
        if {[dict size $props]} {dict set o props $props}
        dict lappend d objects $o
        incr cx 2
    }
    return $d
}

# Changes the size of a level to W x H tiles. LEFT and TOP are the
# columns and the rows that the change adds at the left and the top (a
# negative count takes them away); the rest of the change is at the
# right and the bottom. The objects and the links move with the tiles.
# Gives {LEVEL DROPPED}: DROPPED has a line for each object and link
# that is outside the new map, and the new level has none of them.
proc gk::level::resize {d w h {left 0} {top 0}} {
    foreach v {w h left top} {
        if {![string is integer -strict [set $v]]} {error "$v must be a whole number"}
    }
    if {$w < 1 || $h < 1 || $w > 1024 || $h > 1024} {error "a level is 1 to 1024 tiles wide and high"}
    if {[dict get $d kind] eq "topdown"} {
        set rw [dict get $d room w]
        set rh [dict get $d room h]
        if {$rw < 1 || $rh < 1} {error "a room is at least 1 x 1 tiles, not $rw x $rh"}
        if {$w % $rw || $h % $rh || $left % $rw || $top % $rh} {
            error "a topdown level grows and shrinks by whole rooms of $rw x $rh tiles"
        }
    }
    set ow [dict get $d width]
    set oh [dict get $d height]
    set layers {}
    dict for {name rows} [dict get $d layers] {
        set out {}
        for {set y 0} {$y < $h} {incr y} {
            set src [lindex $rows [expr {$y - $top}]]
            if {$y - $top < 0 || $y - $top >= $oh} {set src ""}
            set row ""
            for {set x 0} {$x < $w} {incr x} {
                set sx [expr {$x - $left}]
                set c [expr {$sx < 0 ? "" : [string index $src $sx]}]
                append row [expr {$c eq "" ? "." : $c}]
            }
            lappend out $row
        }
        dict set layers $name $out
    }
    dict set d layers $layers
    set dropped {}
    set objs {}
    foreach o [dict get $d objects] {
        set x [expr {[dict get $o x] + $left}]
        set y [expr {[dict get $o y] + $top}]
        if {$x < 0 || $y < 0 || $x >= $w || $y >= $h} {
            set what [expr {[dict exists $o type] ? [dict get $o type] : [dict get $o kind]}]
            lappend dropped "$what [dict get $o id] at [dict get $o x],[dict get $o y]"
            continue
        }
        dict set o x $x
        dict set o y $y
        lappend objs $o
    }
    dict set d objects $objs
    if {[dict get $d kind] eq "topdown"} {
        set dx [expr {$left / [dict get $d room w]}]
        set dy [expr {$top / [dict get $d room h]}]
        set nx [expr {$w / [dict get $d room w]}]
        set ny [expr {$h / [dict get $d room h]}]
        set links {}
        foreach l [dict get $d links] {
            lassign [dict get $l from] fx fy
            lassign [dict get $l to] tx ty
            set f [list [expr {$fx + $dx}] [expr {$fy + $dy}]]
            set t [list [expr {$tx + $dx}] [expr {$ty + $dy}]]
            set out 0
            foreach {rx ry} [concat $f $t] {
                if {$rx < 0 || $ry < 0 || $rx >= $nx || $ry >= $ny} {set out 1}
            }
            if {$out} {
                lappend dropped "the exit from room [join [dict get $l from] ,] to room [join [dict get $l to] ,]"
                continue
            }
            dict set l from $f
            dict set l to $t
            lappend links $l
        }
        dict set d links $links
    }
    if {[dict exists $d attrs]} {
        # Each new area takes the color set of the old area of its top
        # left tile.
        set old $d
        set attrs {}
        for {set ay 0} {$ay < ($h + 1) / 2} {incr ay} {
            set row ""
            for {set ax 0} {$ax < ($w + 1) / 2} {incr ax} {
                set ox [expr {$ax * 2 - $left}]
                set oy [expr {$ay * 2 - $top}]
                append row [expr {$ox >= 0 && $oy >= 0 && $ox < $ow && $oy < $oh ? [areaAt $old $ox $oy] : 0}]
            }
            lappend attrs $row
        }
        dict set d attrs $attrs
    }
    dict set d width $w
    dict set d height $h
    return [list $d $dropped]
}

# The smallest size that keeps each object, and in a topdown level the
# rooms of its exits: {W H}, for a change at the right and the bottom.
proc gk::level::minSize {d} {
    set w 1
    set h 1
    foreach o [dict get $d objects] {
        set w [expr {max($w, [dict get $o x] + 1)}]
        set h [expr {max($h, [dict get $o y] + 1)}]
    }
    if {[dict get $d kind] eq "topdown"} {
        set rw [dict get $d room w]
        set rh [dict get $d room h]
        foreach l [dict get $d links] {
            foreach room [list [dict get $l from] [dict get $l to]] {
                lassign $room rx ry
                set w [expr {max($w, ($rx + 1) * $rw)}]
                set h [expr {max($h, ($ry + 1) * $rh)}]
            }
        }
    }
    return [list $w $h]
}

# The color sets of an NES level. The NES gives the background 4
# palettes of 4 colors, and each area of 2 x 2 tiles (16 x 16 pixels)
# uses one of them: the attribute table. Color 0 is one color for all 4
# palettes (the hardware reads $3F00 for it). A level keeps `palettes`
# (4 lists of 4 colors) and `attrs` (a row of characters 0 to 3 for each
# 2 rows of tiles, one for each 2 columns). With no `palettes`, set 1 is
# the palette of the tile set, and sets 2 to 4 share its color 0.

proc gk::level::palettes {d} {
    if {[dict exists $d palettes] && [llength [dict get $d palettes]] == 4} {return [dict get $d palettes]}
    set ts [tileset $d]
    set p0 [lrange [dict get $ts palette] 0 3]
    set bg [lindex $p0 0]
    return [list $p0 [list $bg 0x16 0x27 0x30] [list $bg 0x1a 0x2a 0x3a] [list $bg 0x12 0x22 0x32]]
}

# The size of the attribute grid: {W H} in areas of 2 x 2 tiles.
proc gk::level::areaSize {d} {
    list [expr {([dict get $d width] + 1) / 2}] [expr {([dict get $d height] + 1) / 2}]
}

# The color set (0 to 3) of the area of the tile x y.
proc gk::level::areaAt {d x y} {
    if {![dict exists $d attrs]} {return 0}
    set c [string index [lindex [dict get $d attrs] [expr {$y / 2}]] [expr {$x / 2}]]
    return [expr {$c in {0 1 2 3} ? $c : 0}]
}

# Sets the color set of the area of the tile x y to P (0 to 3).
proc gk::level::setArea {d x y p} {
    if {$p ni {0 1 2 3}} {error "a color set is 1 to 4"}
    lassign [areaSize $d] aw ah
    set ax [expr {$x / 2}]
    set ay [expr {$y / 2}]
    if {$x < 0 || $y < 0 || $ax >= $aw || $ay >= $ah} {return $d}
    set rows [expr {[dict exists $d attrs] ? [dict get $d attrs] : {}}]
    while {[llength $rows] < $ah} {lappend rows ""}
    set rows [lrange $rows 0 [expr {$ah - 1}]]
    set out {}
    foreach r $rows {
        set r [string range $r 0 [expr {$aw - 1}]]
        append r [string repeat 0 [expr {$aw - [string length $r]}]]
        lappend out $r
    }
    lset out $ay [string replace [lindex $out $ay] $ax $ax $p]
    dict set d attrs $out
    if {![dict exists $d palettes]} {dict set d palettes [palettes $d]}
    return $d
}

# The problems of the color sets of an NES level, in plain words.
proc gk::level::checkColors {d} {
    set out {}
    if {[dict exists $d palettes]} {
        set pals [dict get $d palettes]
        if {[llength $pals] != 4} {
            lappend out "an NES level has 4 color sets: palettes has [llength $pals]"
        } else {
            set bg ""
            set k 1
            foreach p $pals {
                if {[llength $p] != 4} {lappend out "color set $k has [llength $p] colors: it must have 4"}
                foreach n $p {
                    if {[catch {gk::sprite::num $n} v] || $v < 0 || $v > 63} {lappend out "color set $k: $n is not \$00 to \$3F"}
                }
                set c0 [expr {[catch {gk::sprite::num [lindex $p 0]} v] ? "" : $v}]
                if {$bg eq ""} {set bg $c0} elseif {$c0 ne $bg} {
                    lappend out "color set $k: color 0 must be the same in all 4 sets, because the NES has one background color"
                }
                incr k
            }
        }
    }
    if {[dict exists $d attrs]} {
        lassign [areaSize $d] aw ah
        set rows [dict get $d attrs]
        if {[llength $rows] != $ah} {lappend out "attrs has [llength $rows] rows: the level needs $ah (one for each 2 rows of tiles)"}
        set y 0
        foreach r $rows {
            if {[string length $r] != $aw} {lappend out "attrs row $y has [string length $r] areas: the level needs $aw (one for each 2 columns)"}
            if {![regexp {^[0-3]*$} $r]} {lappend out "attrs row $y: each area is 0 to 3"}
            incr y
        }
    }
    return $out
}

# The 64 bytes of the attribute table of the first screen (32 x 30
# tiles): each byte has the sets of 4 areas, top left in bits 0 and 1,
# top right 2 and 3, bottom left 4 and 5, bottom right 6 and 7.
proc gk::level::attrBytes {d} {
    set out {}
    for {set by 0} {$by < 8} {incr by} {
        for {set bx 0} {$bx < 8} {incr bx} {
            set b 0
            foreach {dx dy shift} {0 0 0 1 0 2 0 1 4 1 1 6} {
                set x [expr {($bx * 2 + $dx) * 2}]
                set y [expr {($by * 2 + $dy) * 2}]
                if {$x < [dict get $d width] && $y < [dict get $d height]} {
                    set b [expr {$b | ([areaAt $d $x $y] << $shift)}]
                }
            }
            lappend out $b
        }
    }
    return $out
}
