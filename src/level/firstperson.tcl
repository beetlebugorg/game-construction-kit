# The first person levels: a grid of walls that the child walks in.
#
# A level of kind `firstperson` has one layer, `walls`: a tile key for a
# wall, whose tile is its texture, and `.` for a free cell. The objects
# stand in free cells: `spawn` (the start; props `dir` north, east,
# south, or west), `door`, `key`, `enemy`, and `coin`.
#
# The camera is {X Y ANGLE} in cells and degrees, 0 east and 90 south
# (the rows go down). `start` puts it at the spawn, `step` walks it
# forward or back and stops it short of a wall, and `turn` turns it.
# `maze` carves a maze with a seed, so a test gets the same maze: the
# cells at odd places are rooms, and a walk with a stack opens the wall
# between a room and an unseen neighbor, in an order from the seed.
# `textures` makes the RGBA bytes of each tile of the tile set for
# `gamekit::ray`; `sprites` places the objects with the sprite of their
# type, or a small block of the color of their kind.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::fp {
    variable dirs {east 0 south 90 west 180 north 270}
}

# The problems of a first person level.
proc gk::fp::check {d} {
    set out {}
    set w [dict get $d width]
    set h [dict get $d height]
    if {![dict exists $d layers walls]} {return [list "a first person level needs the layer walls"]}
    set spawns [lmap o [dict get $d objects] {if {[dict get $o kind] eq "spawn"} {set o} continue}]
    if {[llength $spawns] != 1} {lappend out "a first person level needs one start (spawn): it has [llength $spawns]"}
    set open 0
    for {set x 0} {$x < $w} {incr x} {
        foreach y [list 0 [expr {$h - 1}]] {if {[gk::level::tileAt $d walls $x $y] eq "."} {incr open}}
    }
    for {set y 1} {$y < $h - 1} {incr y} {
        foreach x [list 0 [expr {$w - 1}]] {if {[gk::level::tileAt $d walls $x $y] eq "."} {incr open}}
    }
    if {$open} {lappend out "the edge of the map has $open open cells: it needs walls all around"}
    foreach o [dict get $d objects] {
        if {[dict get $o kind] ne "door" && [gk::level::tileAt $d walls [dict get $o x] [dict get $o y]] ne "."} {
            lappend out "[dict get $o kind] #[dict get $o id] is in a wall"
        }
    }
    return $out
}

# The camera at the spawn of D: the middle of its cell, at its dir. A
# map without a spawn starts at the first free cell.
proc gk::fp::start {d} {
    variable dirs
    foreach o [dict get $d objects] {
        if {[dict get $o kind] ne "spawn"} continue
        set dir east
        if {[dict exists $o props dir] && [dict exists $dirs [dict get $o props dir]]} {set dir [dict get $o props dir]}
        return [list [expr {[dict get $o x] + 0.5}] [expr {[dict get $o y] + 0.5}] [dict get $dirs $dir]]
    }
    set cell [expr {[dict exists $d layers walls] ? [nearest $d [expr {[dict get $d width] / 2}] [expr {[dict get $d height] / 2}]] : {}}]
    if {![llength $cell]} {return [list [expr {[dict get $d width] / 2 + 0.5}] [expr {[dict get $d height] / 2 + 0.5}] 0]}
    list {*}$cell 0
}

# The cell of D that is free and nearest to the cell x y, as the middle
# of the cell {X Y}, or {} when the map has no free cell.
proc gk::fp::nearest {d x y} {
    set any 0
    foreach row [dict get $d layers walls] {
        if {[string first . $row] >= 0} {set any 1; break}
    }
    if {!$any} {return {}}
    set cx [expr {int(floor($x))}]
    set cy [expr {int(floor($y))}]
    set far [expr {max([dict get $d width], [dict get $d height])}]
    for {set r 0} {$r <= $far} {incr r} {
        # The cells of the ring at the distance r: its top and bottom
        # rows, then its left and right columns.
        set ring {}
        for {set dx [expr {-$r}]} {$dx <= $r} {incr dx} {
            lappend ring [list $dx [expr {-$r}]] [list $dx $r]
        }
        for {set dy [expr {1 - $r}]} {$dy <= $r - 1} {incr dy} {
            lappend ring [list [expr {-$r}] $dy] [list $r $dy]
        }
        foreach {dx dy} [join $ring] {
            set px [expr {$cx + $dx + 0.5}]
            set py [expr {$cy + $dy + 0.5}]
            if {[free $d $px $py]} {return [list $px $py]}
        }
    }
    return {}
}

# Whether the cell of the point x y is a free cell of the map: a point
# past the edge of the map is not free, so a walk stops at the edge.
proc gk::fp::free {d x y} {
    set cx [expr {int(floor($x))}]
    set cy [expr {int(floor($y))}]
    if {$cx < 0 || $cy < 0 || $cx >= [dict get $d width] || $cy >= [dict get $d height]} {return 0}
    expr {[gk::level::tileAt $d walls $cx $cy] eq "."}
}

# The camera CAM after a walk of N cells (back when N < 0). The walk is
# cut into steps of at most 0.2 cells, so a long walk stops at the first
# wall on its way. Each axis stops on its own, so the camera slides
# along a wall; a margin of 0.2 cells keeps it off the wall.
proc gk::fp::step {d cam n} {
    lassign $cam x y a
    set r [expr {$a * acos(-1) / 180.0}]
    set steps [expr {max(1, int(ceil(abs($n) / 0.2)))}]
    set sx [expr {cos($r) * $n / $steps}]
    set sy [expr {sin($r) * $n / $steps}]
    for {set i 0} {$i < $steps} {incr i} {
        set x0 $x
        set y0 $y
        set m [expr {$sx < 0 ? -0.2 : 0.2}]
        if {[free $d [expr {$x + $sx + $m}] $y]} {set x [expr {$x + $sx}]}
        set m [expr {$sy < 0 ? -0.2 : 0.2}]
        if {[free $d $x [expr {$y + $sy + $m}]]} {set y [expr {$y + $sy}]}
        # A step of 0 cells gives the same result for each
        # step after it, so the walk is done.
        if {$x == $x0 && $y == $y0} break
    }
    list [expr {round($x * 1000) / 1000.0}] [expr {round($y * 1000) / 1000.0}] $a
}

proc gk::fp::turn {cam deg} {
    lassign $cam x y a
    set a [expr {fmod(fmod($a + $deg, 360) + 360, 360)}]
    if {$a == int($a)} {set a [expr {int($a)}]}
    list $x $y $a
}

# A maze in the box x y w h of D, with walls of KEY. The box gets a
# border of walls; the rooms are at odd offsets from its corner.
proc gk::fp::maze {d x y w h key {seed 1}} {
    if {$w < 5 || $h < 5} {error "a maze needs a box of 5 x 5 cells or more"}
    if {![string is integer -strict $seed]} {error "the seed of a maze must be a whole number: got \"$seed\""}
    set x1 [expr {min($x + $w, [dict get $d width]) - 1}]
    set y1 [expr {min($y + $h, [dict get $d height]) - 1}]
    # The rows are changed in place, one row at a time: setTile per cell
    # copies the rows for each cell, which is slow on a large map.
    set rows [dict get $d layers walls]
    # An even box has its last row and column as wall too.
    for {set cy $y} {$cy <= $y1} {incr cy} {
        set row [lindex $rows $cy]
        set to [expr {min($x1, [string length $row] - 1)}]
        if {$to >= $x} {lset rows $cy [string replace $row $x $to [string repeat $key [expr {$to - $x + 1}]]]}
    }
    set state [expr {$seed & 0x7fffffff}]
    set seen [dict create]
    # The stack of the walk is an array with its top, so a pop is O(1).
    set stack [list [list [expr {$x + 1}] [expr {$y + 1}]]]
    set top 0
    dict set seen [lindex $stack 0] 1
    lset rows [expr {$y + 1}] [string replace [lindex $rows [expr {$y + 1}]] [expr {$x + 1}] [expr {$x + 1}] .]
    while {$top >= 0} {
        lassign [lindex $stack $top] cx cy
        set next {}
        foreach {dx dy} {2 0 -2 0 0 2 0 -2} {
            set nx [expr {$cx + $dx}]
            set ny [expr {$cy + $dy}]
            if {$nx > $x && $ny > $y && $nx < $x1 && $ny < $y1 && ![dict exists $seen [list $nx $ny]]} {
                lappend next [list $nx $ny]
            }
        }
        if {![llength $next]} {
            incr top -1
            continue
        }
        # A step of the generator of the C library rand (the LCG of
        # ANSI C), the same on each machine.
        set state [expr {($state * 1103515245 + 12345) & 0x7fffffff}]
        lassign [lindex $next [expr {($state >> 16) % [llength $next]}]] nx ny
        foreach {px py} [list [expr {($cx + $nx) / 2}] [expr {($cy + $ny) / 2}] $nx $ny] {
            lset rows $py [string replace [lindex $rows $py] $px $px .]
        }
        dict set seen [list $nx $ny] 1
        incr top
        if {$top < [llength $stack]} {lset stack $top [list $nx $ny]} else {lappend stack [list $nx $ny]}
    }
    dict set d layers walls $rows
    return $d
}

# The textures of tile set TS for gamekit::ray: {KEYS TEXTURES}.
proc gk::fp::textures {ts} {
    set keys ""
    set out {}
    set wide [gk::sprite::wide $ts]
    set i 0
    foreach t [dict get $ts tiles] {
        append keys [dict get $t key]
        lappend out [rgba [dict get $t rows] [gk::sprite::colors $ts $i] $wide]
        incr i
    }
    list $keys $out
}

# The texture {W H BYTES} of ROWS with COLORS (#rrggbb by index; "" is
# clear), each pixel WIDE pixels wide.
proc gk::fp::rgba {rows colors {wide 1} {clear 0}} {
    set bytes {}
    foreach row $rows {
        foreach ch [split $row ""] {
            if {$ch eq "."} {set ch 0}
            set c [lindex $colors $ch]
            if {($clear && $ch eq "0") || $c eq ""} {
                set px [binary format cu4 {0 0 0 0}]
            } else {
                scan $c "#%2x%2x%2x" r g b
                set px [binary format cu4 [list $r $g $b 255]]
            }
            append bytes [string repeat $px $wide]
        }
    }
    list [expr {[string length [lindex $rows 0]] * $wide}] [llength $rows] $bytes
}

# The objects of D as sprites for gamekit::ray, with their textures
# after the N textures of the walls: {SPRITES TEXTURES}.
proc gk::fp::sprites {d n} {
    set sprites {}
    set textures {}
    set index {}
    foreach o [dict get $d objects] {
        set kind [dict get $o kind]
        if {$kind eq "spawn"} continue
        set key [expr {[dict exists $o type] ? "type:[dict get $o type]" : "kind:$kind"}]
        if {![dict exists $index $key]} {
            set t ""
            if {[dict exists $o type] && ![catch {gk::sprite::load sprites/[dict get $o type].sprite} sd]} {
                set f [lindex [gk::sprite::frames $sd] 0]
                set t [rgba $f [gk::sprite::colors $sd] [expr {[dict get $sd format] eq "c64multi" ? 2 : 1}] 1]
            }
            if {$t eq ""} {
                # A block of the color of the kind, in the middle.
                set rows [lrepeat 2 ........]
                lappend rows {*}[lrepeat 4 ..1111..] {*}[lrepeat 2 ........]
                set t [rgba [string map {. 0} $rows] [list "" [gk::theme::color $kind]] 1 1]
            }
            dict set index $key [expr {$n + [llength $textures]}]
            lappend textures $t
        }
        lappend sprites [list [expr {[dict get $o x] + 0.5}] [expr {[dict get $o y] + 0.5}] [dict get $index $key]]
    }
    list $sprites $textures
}
