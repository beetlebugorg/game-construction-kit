# The objects of the C64 first person view (maze.tcl): the key, the
# doors, the coins, and the enemies of a first person level.
#
# A door is a cell of the map with the character 30 (open, green) or 31
# (locked, red). A walk into a door opens it: the cell becomes free. A
# locked door opens only after the key.
#
# Each other object is one of the 8 sprites of the VIC-II, in the order
# of the level; an object past the eighth is left out. Its picture is
# the first frame of the sprite of its type, or a shape of its kind
# (gk::c64::thingShape), at $C000 to $C3FF: 16 frames at most.
#
# The place of a sprite on the screen comes from its angle and its
# distance from the player, with no multiply:
#
#   - dx and dy (1/16 cells) become positive, with a bit for each sign,
#     and the larger one is b, the other a. The distance is about
#     b + 3a/8.
#   - Shifts bring b into 16 to 31, with a by the same factor, and the
#     table at $5400 gives atan(a / b) in 256ths of a turn for each
#     (b - 16) * 32 + a. The signs and the order of a and b turn it into
#     the angle on the map.
#   - The angle less the angle of the player is the angle in the view.
#     The table at $5600 gives the x of the middle of the sprite, in
#     pairs of pixels, for each angle from -32 to 31 (255: out of the
#     view), as the columns of the view have their angles.
#   - The table of heights of the middle band ($6000) gives the top of a
#     wall at that distance. The sprite stands on the floor below it,
#     twice its size when it is 2 cells away or closer, and it hides
#     when the wall of its column is closer than it.
#
# The angle and the top of an object stay until it or the player moves,
# so a frame of a turn only adds the angle of the player. An enemy walks
# (moves 1: on x, 2: on y) its range in cells each way of its place,
# SPEED sixteenths of a cell for each 4 ticks of the clock of the KERNAL
# ($A2, 60 a second). When it meets the player, the player goes back to
# the start. A walk over a key or a coin picks it up: l_ID_key becomes 1,
# and l_ID_score grows by the points of the coin.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::c64 {}

# The rows of the hires shape of an object of KIND with no sprite of
# its own: 24 x 21 pixels, 0 or 1. A coin is a disc, a key a ring with
# a blade, and an enemy (and each other kind) a ghost with 2 eyes.
proc gk::c64::thingShape {kind} {
    set rows {}
    for {set y 0} {$y < 21} {incr y} {
        set row ""
        for {set x 0} {$x < 24} {incr x} {
            set dx [expr {$x - 11.5}]
            set dy [expr {$y - 10}]
            switch $kind {
                coin {set on [expr {$dx * $dx + $dy * $dy < 49}]}
                key {
                    set r [expr {($x - 6.5) ** 2 + $dy * $dy}]
                    set on [expr {($r < 25 && $r > 6) || ($y >= 9 && $y <= 11 && $x >= 11 && $x <= 21) || ($y > 11 && $y <= 14 && ($x == 17 || $x == 20))}]
                }
                default {
                    set body [expr {($dy < 0 ? $dx * $dx + $dy * $dy < 64 : abs($dx) < 8) && $y <= 18}]
                    set eye [expr {$y >= 7 && $y <= 9 && (($x >= 7 && $x <= 9) || ($x >= 14 && $x <= 16))}]
                    set on [expr {$body && !$eye}]
                }
            }
            append row [expr {$on ? 1 : 0}]
        }
        lappend rows $row
    }
    return $rows
}

# The objects of the first person level D for the export of maze.tcl,
# with the level id ID. Gives a dict:
#   doors  {X Y CODE ...}: the door cells of the map
#   data   the `ztcl::board::data` lines of the frames and the tables
#   setup  the lines of level_ID_show that set the sprite pointers and
#          colors
#   list   the objects, 7 numbers each: kind (1 enemy, 2 coin, 4 key),
#          x and y in 1/16 cells, moves, speed, range in 1/16 cells, and
#          the points of a coin
#   count  the number of objects in list
#   left   the number of objects past the eighth
# A picture that has a frame in the memory map keeps it (memory.tcl).
# NAME is the name of the level, for the error of a level that has no
# room for its pictures.
proc gk::c64::mazeThings {d name} {
    variable mem
    set doors {}
    set data ""
    set setup ""
    set list {}
    set n 0
    set left 0
    set shared {}
    set multi 0
    foreach o [dict get $d objects] {
        set kind [dict get $o kind]
        if {$kind eq "spawn"} continue
        set s [gk::things::settings $o]
        if {$kind eq "door"} {
            lappend doors [dict get $o x] [dict get $o y] [expr {[dict getdef $s locked no] eq "yes" ? 31 : 30}]
            continue
        }
        if {$n == 8} {incr left; continue}
        # The picture: the sprite of the type, else the shape of the kind.
        set key kind:$kind
        if {[dict exists $o type] && ![catch {gk::sprite::load sprites/[dict get $o type].sprite} sd]
            && [gk::sprite::target $sd] eq "c64" && ![dict exists $sd tiles]} {
            set key type:[dict get $o type]
        } else {
            set color [dict get {coin 7 key 7 enemy 2} [expr {$kind in {coin key enemy} ? $kind : "enemy"}]]
            set sd [dict create format c64hires colors [list bg 0 sprite $color] frames [list [thingShape $kind]]]
        }
        if {![dict exists $mem frames $key]} {
            lassign [memFrames 1] frame count
            if {!$count} {error "the level $name has no room for the picture of its $kind: the C64 has 16 sprite frames in all"}
            dict set mem frames $key $frame
            binary scan [gamekit::sprite encode [dict get $sd format] [lindex [gk::sprite::frames $sd] 0]] cu* bytes
            append data [dataLines [expr {0xC000 + 64 * $frame}] $bytes]
        }
        set frame [dict get $mem frames $key]
        set c [dict get $sd colors]
        append setup "    ztcl::board::poke [expr {0xC7F8 + $n}] $frame\n"
        append setup "    ztcl::board::poke [expr {0xD027 + $n}] [gk::sprite::num [dict get $c sprite]]\n"
        if {[dict get $sd format] eq "c64multi"} {
            set multi [expr {$multi | (1 << $n)}]
            if {$shared eq ""} {set shared [list [gk::sprite::num [dict get $c mc1]] [gk::sprite::num [dict get $c mc2]]]}
        }
        set code [dict get {enemy 1 coin 2 key 4} [expr {$kind in {coin key} ? $kind : "enemy"}]]
        set moves 0
        set speed 0
        set range 0
        if {[dict exists $s moves]} {
            set moves [dict getdef {walk 1 left-right 1 fly 2 up-down 2} [dict get $s moves] 0]
            set speed [dict get $s speed]
            set range [expr {[dict get $s range] * 16}]
        }
        lappend list $code [expr {[dict get $o x] * 16 + 8}] [expr {[dict get $o y] * 16 + 8}] \
            $moves $speed $range [dict getdef $s points 0]
        incr n
    }
    append setup "    ztcl::board::poke 0xD01C $multi\n"
    if {$shared ne ""} {
        append setup "    ztcl::board::poke 0xD025 [lindex $shared 0]\n    ztcl::board::poke 0xD026 [lindex $shared 1]\n"
    }
    dict create doors $doors data $data setup $setup list $list count $n left $left
}

# The data lines of the tables of the objects: the angles at ADDR, and the
# places on the screen 512 bytes after them.
proc gk::c64::mazeAngles {addr} {
    set atan {}
    for {set b 16} {$b < 32} {incr b} {
        for {set a 0} {$a < 32} {incr a} {
            lappend atan [expr {$a > $b ? 32 : int(round(atan(double($a) / $b) * 128 / acos(-1)))}]
        }
    }
    set xs {}
    for {set rel -32} {$rel < 32} {incr rel} {
        set x [expr {160 + $rel * 320 / 43.0}]
        lappend xs [expr {$x < -12 || $x > 332 ? 255 : max(0, int(round($x / 2)))}]
    }
    return [dataLines $addr $atan][dataLines [expr {$addr + 0x200}] $xs]
}

# The procs of the objects in the export of maze.tcl, with ID for the
# id of the level, and SX, SY, and PA for the place and the angle of the
# start.
proc gk::c64::mazeThingsProcs {} {
    return {
proc level_ID_dirty {} {
    global l_ID_n l_ID_odirty
    for {set i 0} {$i < $l_ID_n} {incr i} {set l_ID_odirty($i) 1}
}
# The angle and the top of object I, from the place of the player.
proc level_ID_place {i} {
    global l_ID_px l_ID_py l_ID_ox l_ID_oy l_ID_oth l_ID_ot
    set dx [expr {$l_ID_ox($i) - $l_ID_px}]
    set dy [expr {$l_ID_oy($i) - $l_ID_py}]
    set q 0
    if {$dx < 0} {set dx [expr {-$dx}]; set q 1}
    if {$dy < 0} {set dy [expr {-$dy}]; set q [expr {$q | 2}]}
    if {$dx < $dy} {
        set a $dx
        set b $dy
        set o 1
    } else {
        set a $dy
        set b $dx
        set o 0
    }
    set dist [expr {$b + ($a >> 2) + ($a >> 3)}]
    if {$dist > 255} {set dist 255}
    set th 0
    if {$b > 0} {
        while {$b > 31} {
            set a [expr {$a >> 1}]
            set b [expr {$b >> 1}]
        }
        while {$b < 16} {
            set a [expr {$a << 1}]
            set b [expr {$b << 1}]
        }
        set th [ztcl::board::peek [expr {ATAN + (($b - 16) << 5) + $a}]]
    }
    if {$o} {set th [expr {64 - $th}]}
    if {$q & 1} {set th [expr {128 - $th}]}
    if {$q & 2} {set th [expr {256 - $th}]}
    set l_ID_oth($i) [expr {$th & 255}]
    set l_ID_ot($i) [ztcl::board::peek [expr {HEIGHTS + $dist}]]
}
# Places the sprites of the objects in the view.
proc level_ID_sprites {} {
    global l_ID_n l_ID_pa l_ID_kind l_ID_oth l_ID_ot l_ID_odirty
    set on 0
    set big 0
    set msb 0
    set bit 1
    for {set i 0} {$i < $l_ID_n} {incr i} {
        if {$l_ID_kind($i)} {
            if {$l_ID_odirty($i)} {
                level_ID_place $i
                set l_ID_odirty($i) 0
            }
            set rel [expr {($l_ID_oth($i) - $l_ID_pa + 32) & 255}]
            if {$rel < 64} {
                set x [ztcl::board::peek [expr {PLACES + $rel}]]
                if {$x != 255} {
                    set x [expr {$x << 1}]
                    set c [expr {$x >> 4}]
                    if {$c > 19} {set c 19}
                    set t $l_ID_ot($i)
                    if {$t <= [ztcl::board::peek [expr {-13744 + ($c << 1)}]]} {
                        if {$t < 50} {
                            set y [expr {208 - $t}]
                            set big [expr {$big | $bit}]
                        } else {
                            set x [expr {$x + 12}]
                            set y [expr {229 - $t}]
                        }
                        set p [expr {-12288 + ($i << 1)}]
                        ztcl::board::poke $p $x
                        ztcl::board::poke [expr {$p + 1}] $y
                        if {$x > 255} {set msb [expr {$msb | $bit}]}
                        set on [expr {$on | $bit}]
                    }
                }
            }
        }
        set bit [expr {$bit << 1}]
    }
    ztcl::board::poke 0xD010 $msb
    ztcl::board::poke 0xD017 $big
    ztcl::board::poke 0xD01D $big
    ztcl::board::poke 0xD015 $on
}
# Moves the enemies by the clock, and picks up a key or a coin under the
# player. Gives 0, 1 when a sprite moved or went, or 2 when the player
# went back to the start.
proc level_ID_things {} {
    global l_ID_n l_ID_kind l_ID_ox l_ID_oy l_ID_moves l_ID_speed l_ID_range l_ID_off l_ID_v l_ID_bx l_ID_by l_ID_points
    global l_ID_odirty l_ID_px l_ID_py l_ID_pa l_ID_key l_ID_score l_ID_tick
    set out 0
    set n [expr {(([ztcl::board::peek 0xA2] - $l_ID_tick) & 255) >> 2}]
    if {$n} {set l_ID_tick [expr {($l_ID_tick + ($n << 2)) & 255}]}
    for {set i 0} {$i < $l_ID_n} {incr i} {
        set k $l_ID_kind($i)
        if {$k} {
            if {$n && $l_ID_moves($i)} {
                set off [expr {$l_ID_off($i) + $l_ID_v($i) * $n}]
                if {$off > $l_ID_range($i)} {
                    set off $l_ID_range($i)
                    set l_ID_v($i) [expr {-$l_ID_speed($i)}]
                } elseif {$off < -$l_ID_range($i)} {
                    set off [expr {-$l_ID_range($i)}]
                    set l_ID_v($i) $l_ID_speed($i)
                }
                set l_ID_off($i) $off
                if {$l_ID_moves($i) == 1} {
                    set l_ID_ox($i) [expr {$l_ID_bx($i) + $off}]
                } else {
                    set l_ID_oy($i) [expr {$l_ID_by($i) + $off}]
                }
                set l_ID_odirty($i) 1
                set out 1
            }
            set dx [expr {$l_ID_ox($i) - $l_ID_px}]
            set dy [expr {$l_ID_oy($i) - $l_ID_py}]
            if {$dx > -8 && $dx < 8 && $dy > -8 && $dy < 8} {
                if {$k == 1} {
                    set l_ID_px SX
                    set l_ID_py SY
                    set l_ID_pa PA
                    level_ID_dirty
                    return 2
                }
                if {$k == 4} {set l_ID_key 1} else {incr l_ID_score $l_ID_points($i)}
                set l_ID_kind($i) 0
                set out 1
            }
        }
    }
    return $out
}
}
}
