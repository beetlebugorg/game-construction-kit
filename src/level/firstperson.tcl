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

# The camera at the spawn of D: the middle of its cell, at its dir.
proc gk::fp::start {d} {
    variable dirs
    foreach o [dict get $d objects] {
        if {[dict get $o kind] ne "spawn"} continue
        set dir east
        if {[dict exists $o props dir] && [dict exists $dirs [dict get $o props dir]]} {set dir [dict get $o props dir]}
        return [list [expr {[dict get $o x] + 0.5}] [expr {[dict get $o y] + 0.5}] [dict get $dirs $dir]]
    }
    return [list [expr {[dict get $d width] / 2 + 0.5}] [expr {[dict get $d height] / 2 + 0.5}] 0]
}

proc gk::fp::free {d x y} {
    expr {[gk::level::tileAt $d walls [expr {int(floor($x))}] [expr {int(floor($y))}]] eq "."}
}

# The camera CAM after a walk of N cells (back when N < 0). Each axis
# stops on its own, so the camera slides along a wall; a margin of 0.2
# cells keeps it off the wall.
proc gk::fp::step {d cam n} {
    lassign $cam x y a
    set r [expr {$a * acos(-1) / 180.0}]
    set dx [expr {cos($r) * $n}]
    set dy [expr {sin($r) * $n}]
    set m [expr {$dx < 0 ? -0.2 : 0.2}]
    if {[free $d [expr {$x + $dx + $m}] $y]} {set x [expr {$x + $dx}]}
    set m [expr {$dy < 0 ? -0.2 : 0.2}]
    if {[free $d $x [expr {$y + $dy + $m}]]} {set y [expr {$y + $dy}]}
    list [expr {round($x * 1000) / 1000.0}] [expr {round($y * 1000) / 1000.0}] $a
}

proc gk::fp::turn {cam deg} {
    lassign $cam x y a
    set a [expr {fmod($a + $deg + 360, 360)}]
    if {$a == int($a)} {set a [expr {int($a)}]}
    list $x $y $a
}

# A maze in the box x y w h of D, with walls of KEY. The box gets a
# border of walls; the rooms are at odd offsets from its corner.
proc gk::fp::maze {d x y w h key {seed 1}} {
    if {$w < 5 || $h < 5} {error "a maze needs a box of 5 x 5 cells or more"}
    set x1 [expr {min($x + $w, [dict get $d width]) - 1}]
    set y1 [expr {min($y + $h, [dict get $d height]) - 1}]
    # An even box has its last row and column as wall too.
    for {set cy $y} {$cy <= $y1} {incr cy} {
        for {set cx $x} {$cx <= $x1} {incr cx} {set d [gk::level::setTile $d walls $cx $cy $key]}
    }
    set state [expr {$seed & 0x7fffffff}]
    set seen [dict create]
    set stack [list [list [expr {$x + 1}] [expr {$y + 1}]]]
    dict set seen [lindex $stack 0] 1
    set d [gk::level::setTile $d walls [expr {$x + 1}] [expr {$y + 1}] .]
    while {[llength $stack]} {
        lassign [lindex $stack end] cx cy
        set next {}
        foreach {dx dy} {2 0 -2 0 0 2 0 -2} {
            set nx [expr {$cx + $dx}]
            set ny [expr {$cy + $dy}]
            if {$nx > $x && $ny > $y && $nx < $x1 && $ny < $y1 && ![dict exists $seen [list $nx $ny]]} {
                lappend next [list $nx $ny]
            }
        }
        if {![llength $next]} {
            set stack [lrange $stack 0 end-1]
            continue
        }
        # A step of the generator of the C library rand (the LCG of
        # ANSI C), the same on each machine.
        set state [expr {($state * 1103515245 + 12345) & 0x7fffffff}]
        lassign [lindex $next [expr {($state >> 16) % [llength $next]}]] nx ny
        set d [gk::level::setTile $d walls [expr {($cx + $nx) / 2}] [expr {($cy + $ny) / 2}] .]
        set d [gk::level::setTile $d walls $nx $ny .]
        dict set seen [list $nx $ny] 1
        lappend stack [list $nx $ny]
    }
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
