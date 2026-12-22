# The locked doors, the keys, and the goals of a level in the NES
# library (src/target/nes/lib.tcl).
#
# A locked door is an object of the kind `door` with `locked yes` in a
# topdown level. Its cells (w x h tiles, 1 x 1 with no size) are solid
# until `level_NAME_open`. The state is one bit for each door in the
# global `level_NAME_opened`, so a door stays open when the screen
# changes, and a write of 0 shuts them all. An open door has the tile
# that most of the cells with no wall have: the floor of the level. The
# level map stays in the ROM: `level_NAME_tile` and `level_NAME_solid`
# test the cell against the places of the doors, which are constants in
# the code.
#
# The cells of a door go to the picture in one of two ways: through the
# update list of the NMI, 4 bytes for each cell on the screen, or
# straight to the PPU while `level_NAME_show` has the picture off.
#
#   level_NAME_doorCell X Y   the number of the locked door at a pixel of
#                       the level, open or shut, else -1
#   level_NAME_doorAt X Y     the same for the shut doors only
#   level_NAME_open N   opens door N
#   level_NAME_keys, level_NAME_key N     the count of the keys, and a
#                       proc that sets level_NAME_x and level_NAME_y to
#                       the pixel of key N
#   level_NAME_goals, level_NAME_goal N   the same for the goals
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::nes {
    # The doors of a level: one bit of a positive int of 16 bits each.
    variable maxDoors 15
    # The cells of a door: the vblank has time for this many entries of
    # the update list.
    variable maxCells 16
}

# The locked doors of level D that the game opens: {x y w h ...}. A door
# past the limits gives a note.
proc gk::nes::lockedDoors {d} {
    variable maxDoors
    variable maxCells
    variable notes
    set out {}
    foreach o [dict get $d objects] {
        if {[dict get $o kind] ne "door" || [dict get [gk::things::settings $o] locked] ne "yes"} continue
        set w [expr {max(1, [dict getdef $o w 1])}]
        set h [expr {max(1, [dict getdef $o h 1])}]
        if {[llength $out] / 4 >= $maxDoors} {
            lappend notes "The door #[dict get $o id] of the level [dict get $d name] is not locked in the NES game: a level has at most $maxDoors locked doors."
            continue
        }
        if {$w * $h > $maxCells} {
            lappend notes "The door #[dict get $o id] of the level [dict get $d name] is not locked in the NES game: it has [expr {$w * $h}] tiles, and a locked door has at most $maxCells."
            continue
        }
        lappend out [dict get $o x] [dict get $o y] $w $h
    }
    return $out
}

# The tile of an open door: the CHR number that most cells of MAP with
# no solid tile have.
proc gk::nes::openTile {map solid} {
    set count {}
    foreach n $map {if {![lindex $solid $n]} {dict incr count $n}}
    set best 0
    set most 0
    dict for {n c} $count {if {$c > $most} {set best $n; set most $c}}
    return $best
}

# The lines of level_ID_show that draw the open doors, with the picture
# off.
proc gk::nes::doorShow {id doors} {
    set out ""
    for {set n 0} {$n < [llength $doors] / 4} {incr n} {
        append out "    if {\$level_${id}_opened & [expr {1 << $n}]} {level_${id}_doorDraw $n 0}\n"
    }
    if {$out ne ""} {set out "    global level_${id}_opened\n$out"}
    return $out
}

# The procs of the locked doors of a topdown level whose screens have
# WW x WH tiles. A level with no locked door has them too, so a game
# script builds after a person unlocks the last door.
proc gk::nes::doorProcs {id doors ww wh open} {
    set find ""
    set place ""
    set n 0
    foreach {x y w h} $doors {
        append find "    if {\$cx >= $x && \$cx < [expr {$x + $w}] && \$cy >= $y && \$cy < [expr {$y + $h}]} {return $n}\n"
        append place "    if {\$n == $n} {\n        set x $x\n        set y $y\n        set w $w\n        set h $h\n    }\n"
        incr n
    }
    if {$n == 0} {
        return "set level_${id}_opened 0
proc level_${id}_doorCell {px py} {return -1}
proc level_${id}_doorAt {px py} {return -1}
proc level_${id}_open {n} {return 0}
"
    }
    return [string map [list ID $id FIND $find PLACE $place COUNT $n OPEN $open WW $ww WH $wh] {set level_ID_opened 0
proc level_ID_doorCell {px py} {
    if {$px < 0 || $py < 0} {return -1}
    set cx [expr {$px / 8}]
    set cy [expr {$py / 8}]
FIND    return -1
}
proc level_ID_doorAt {px py} {
    global level_ID_opened
    set n [level_ID_doorCell $px $py]
    if {$n >= 0 && (($level_ID_opened >> $n) & 1)} {return -1}
    return $n
}
proc level_ID_doorDraw {n queue} {
    global level_ID_ox level_ID_oy
    set x 0
    set y 0
    set w 0
    set h 0
PLACE    set x [expr {$x - $level_ID_ox / 8}]
    set y [expr {$y - $level_ID_oy / 8}]
    set q 0x300
    for {set j 0} {$j < $h} {incr j} {
        for {set i 0} {$i < $w} {incr i} {
            set cx [expr {$x + $i}]
            set cy [expr {$y + $j}]
            if {$cx >= 0 && $cx < WW && $cy >= 0 && $cy < WH} {
                set a [expr {0x2000 + $cy * 32 + $cx}]
                if {$queue} {
                    ztcl::board::poke $q [expr {$a >> 8}]
                    ztcl::board::poke [expr {$q + 1}] [expr {$a & 255}]
                    ztcl::board::poke [expr {$q + 2}] 1
                    ztcl::board::poke [expr {$q + 3}] OPEN
                    incr q 4
                } else {
                    ztcl::board::poke 0x2006 [expr {$a >> 8}]
                    ztcl::board::poke 0x2006 [expr {$a & 255}]
                    ztcl::board::poke 0x2007 OPEN
                }
            }
        }
    }
    if {$queue} {
        ztcl::board::poke $q 255
        ztcl::board::poke 1 1
    }
}
proc level_ID_open {n} {
    global level_ID_opened
    if {$n < 0 || $n >= COUNT || (($level_ID_opened >> $n) & 1)} {return 0}
    while {[ztcl::board::peek 1] != 0} {}
    set level_ID_opened [expr {$level_ID_opened | (1 << $n)}]
    level_ID_doorDraw $n 1
    return 1
}
}]
}

# The count of the objects of level D that are a WHAT (key or goal), by
# their kind or their type, and the proc of their places.
proc gk::nes::places {d id what} {
    set n 0
    set body ""
    foreach o [dict get $d objects] {
        if {$what ni [list [dict get $o kind] [dict getdef $o type ""]]} continue
        append body "    if {\$n == $n} {\n        set level_${id}_x [expr {[dict get $o x] * 8}]\n        set level_${id}_y [expr {[dict get $o y] * 8}]\n    }\n"
        incr n
    }
    return "set level_${id}_${what}s $n\nproc level_${id}_$what {n} {\n    global level_${id}_x level_${id}_y\n$body}\n"
}
