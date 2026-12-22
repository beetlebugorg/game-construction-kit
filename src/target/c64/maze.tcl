# The C64 export of a first person level: a raycaster in character mode
# for the 6502 subset of Tcl (ztcl::c64), as docs/dev/research/c64-raycast.md
# chose it after the cycle counts of the simulator.
#
# 20 columns of 2 characters each. For each column a ray walks the grid
# of 16 x 16 cells in units of 1/16 of a cell (a DDA) to the first wall.
# The tables come from here, so the 6502 does no multiply:
#
#   $5000  the map: one byte a cell, 0 free, else the character of the wall
#   $5100  the signs of the ray of each of 256 angles (bit 0 x, bit 1 y)
#   $5200  the step of each angle on x + 8, then on y + 8 ($5300)
#   $5400  the angles of the objects, and $5600 their places on the screen
#          (mazethings.tcl)
#   $C000  the frames of the sprites of the objects, 16 at most
#   $C400  the screen; $C7F8 the sprite pointers
#   $C800  the characters: 0 ceiling, 1 floor, 2-9 the top of a wall in 1
#          to 8 pixels, 10-17 its bottom, 30 an open door, 31 a locked
#          door, 32 on the tiles of the set
#   $CA00  2 bytes for each column C, read at 2C: its angle, then ($CA28)
#          the address of its table of heights; $CA50 the top of its wall
#          in the last frame, $CA78 its wall; $CAA0 the rows times 40
#          for each 8 pixels of a top, 2 bytes each
#   $CB00  the delta of a cell on x for each angle, in 1/16 cells (at
#          most 2047): the low bytes, then the high bytes at $CC00;
#          $CD00 and $CE00 the same on y
#   $6000  8 tables of 256 bytes: the top of the wall in pixels (0 to 96)
#          for a distance, for a band of columns: the fish-eye fix
#   $8000  17 rows of 128: f * delta / 16, the start of the walk for a
#          delta under 128; a larger delta (a ray close to an axis)
#          multiplies
#
# These are the places of a level that is alone in the library. With more
# than one level, memory.tcl gives each level a map and a copy of its
# characters in the RAM of the program, and all the levels share one copy
# of the tables. level_NAME_show then copies the characters to $C800 and
# the tables of the columns to $CA00.
#
# A column keeps the top and the wall of the last frame and writes only
# the rows between the old top and the new one, the top half and its
# mirror. The frame calls the column with 2C, so the tables of the
# columns need no multiply, and the rows come from a table, so a
# column has no multiply but the one of a ray close to an axis. The color RAM of a column changes only with its wall. The
# objects of the level are sprites and doors (mazethings.tcl).
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::c64 {}

# The byte lines of `ztcl::board::data` for BYTES at ADDR, 64 a line.
proc gk::c64::dataLines {addr bytes} {
    set out ""
    for {set i 0} {$i < [llength $bytes]} {incr i 64} {
        append out "ztcl::board::data [format 0x%04X [expr {$addr + $i}]] {[lrange $bytes $i [expr {$i + 63}]]}\n"
    }
    return $out
}

# The text of the export of the first person level REL. In a library,
# STORED is 0 for a level that is alone and 1 for one of more levels
# (memory.tcl). With no STORED the text is for a script with no library:
# it starts a memory map of its own.
proc gk::c64::exportMaze {rel {stored ""}} {
    if {$stored eq ""} {
        memNew
        set stored 0
    }
    set d [gk::level::load $rel]
    set ts [gk::level::tileset $d]
    set name [file rootname [file tail $rel]]
    if {![gk::sprite::chars $ts]} {error "the tile set of level $name has no pictures for the C64: pick a tile set with the C64 characters"}
    set w [dict get $d width]
    set h [dict get $d height]
    if {$w > 16 || $h > 16} {error "the level $name is $w x $h cells: the C64 first person view takes at most 16 x 16"}
    set id [string map {- _} $name]
    regsub -all {[^A-Za-z0-9_]} $id _ id
    set pi 3.14159265358979
    # The characters: the tiles from 32, and the colors of their walls.
    set codes {}
    set colors {}
    set chars {}
    for {set i 0} {$i < 32} {incr i} {
        set rows {}
        for {set r 0} {$r < 8} {incr r} {
            if {$i == 0} {
                lappend rows 0
            } elseif {$i == 1} {
                lappend rows 0x55
            } elseif {$i < 10} {
                lappend rows [expr {$r >= 8 - ($i - 1) ? 0xFF : 0}]
            } elseif {$i < 18} {
                lappend rows [expr {$r < $i - 9 ? 0xFF : 0x55}]
            } elseif {$i >= 30} {
                # A door: boards of the color of the door, a gap of the
                # first shared color, and a frame at the top.
                lappend rows [expr {$r == 0 ? 0xFF : 0xF7}]
            } else {
                lappend rows 0
            }
        }
        lappend chars {*}$rows
    }
    set i 0
    foreach t [dict get $ts tiles] {
        if {$i >= 32} break
        dict set codes [dict get $t key] [expr {32 + $i}]
        binary scan [gamekit::sprite encode c64char [dict get $t rows]] cu* b
        lappend chars {*}$b
        lappend colors [expr {([dict exists $t color] ? [gk::sprite::num [dict get $t color]] : 1) & 7 | 8}]
        incr i
    }
    # The map, with a closed border.
    set map {}
    for {set y 0} {$y < 16} {incr y} {
        for {set x 0} {$x < 16} {incr x} {
            set code [expr {[dict size $codes] ? [lindex [dict values $codes] 0] : 32}]
            if {$x < $w && $y < $h} {
                set k [gk::level::tileAt $d walls $x $y]
                if {$k eq "."} {set code 0} elseif {[dict exists $codes $k]} {set code [dict get $codes $k]}
            }
            lappend map $code
        }
    }
    set things [mazeThings $d $name]
    if {$stored} {
        set at [memTables]
        dict set at map [memTake 256]
        set charsAt [memTake [llength $chars]]
    } else {
        set at [dict replace [memAlone] new 1]
        set charsAt 0xC800
    }
    set rays [dict get $at rays]
    set heights [dict get $at heights]
    set columns [dict get $at columns]
    foreach {x y code} [dict get $things doors] {
        if {$x < 16 && $y < 16} {lset map [expr {$y * 16 + $x}] $code}
    }
    # The rays.
    set sg {}; set dXl {}; set dXh {}; set dYl {}; set dYh {}; set mx {}; set my {}
    for {set a 0} {$a < 256} {incr a} {
        set t [expr {$a * 2 * $pi / 256}]
        set c [expr {cos($t)}]
        set s [expr {sin($t)}]
        set vx [expr {abs($c) < 16 / 2047.0 ? 2047 : min(2047, int(16 / abs($c)))}]
        set vy [expr {abs($s) < 16 / 2047.0 ? 2047 : min(2047, int(16 / abs($s)))}]
        lappend dXl [expr {$vx & 255}]
        lappend dXh [expr {$vx >> 8}]
        lappend dYl [expr {$vy & 255}]
        lappend dYh [expr {$vy >> 8}]
        lappend sg [expr {($c >= 0 ? 1 : 0) | ($s >= 0 ? 2 : 0)}]
        lappend mx [expr {int(round(2 * $c)) + 8}]
        lappend my [expr {int(round(2 * $s)) + 8}]
    }
    set prod {}
    for {set f 0} {$f <= 16} {incr f} {
        for {set v 0} {$v < 128} {incr v} {lappend prod [expr {$f * $v / 16}]}
    }
    set coff {}
    set band {}
    for {set c 0} {$c < 20} {incr c} {
        lappend coff [expr {int(round(($c - 9.5) * 43 / 20.0)) & 255}]
        lappend band [expr {($heights >> 8) + min(7, int(abs($c - 9.5) / 1.25))}]
    }
    set bands {}
    for {set b 0} {$b < 8} {incr b} {
        set k [expr {cos(($b * 1.25 + 0.6) * 43 / 20.0 * 2 * $pi / 256)}]
        for {set dist 0} {$dist < 256} {incr dist} {
            set p [expr {max(1.0, $dist * $k)}]
            lappend bands [expr {max(0, min(96, int(100 - min(200.0, 3200 / $p) / 2)))}]
        }
    }
    # The start: the spawn and its direction.
    set sx 1
    set sy 1
    set dir east
    foreach o [dict get $d objects] {
        if {[dict get $o kind] eq "spawn"} {
            set sx [dict get $o x]
            set sy [dict get $o y]
            if {[dict exists $o props dir]} {set dir [dict get $o props dir]}
        }
    }
    set pa [dict getdef {east 0 south 64 west 128 north 192} $dir 0]
    lassign [lmap n [dict get $ts palette] {gk::sprite::num $n}] bg mc1 mc2
    set wallColors {}
    foreach code [lsort -unique -integer $map] {
        if {$code >= 32} {lappend wallColors $code [lindex $colors [expr {$code - 32}]]}
    }
    lappend wallColors 30 13 31 10

    set out "# The first person level \"[string map {\n { } \r { }} [dict get $d name]]\" from gamekit for the C64: a raycaster\n"
    append out "# in character mode, 20 columns of 2 characters. Call level_${id}_play, or\n"
    append out "# level_${id}_show once and then level_${id}_step and level_${id}_frame in a loop.\n"
    if {$stored} {
        append out "# Its map is at [format {$%04X} [dict get $at map]], and level_${id}_show copies its characters to \$C800.\n"
    } else {
        append out "# It uses \$5000 to \$56FF, \$6000 to \$67FF, \$8000 to \$887F, and \$C000 to \$CFFF.\n"
    }
    append out "# The objects are sprites: level_${id}_key is 1 after the key, and\n"
    append out "# level_${id}_score has the points of the coins.\n"
    if {[dict get $things left]} {
        append out "# [dict get $things left] objects are left out: the VIC-II has 8 sprites.\n"
    }
    append out [dataLines [dict get $at map] $map]
    append out [dict get $things data]
    append out [dataLines $charsAt $chars]
    # The tables of the columns, 2 bytes for each column, so the column
    # 2C reads them at 2C with no shift: the angle, the address of its
    # table of heights, and the rows times 40 for each 8 pixels.
    set ctab {}
    set htab {}
    foreach a $coff b $band {
        lappend ctab $a 0
        lappend htab 0 $b
    }
    set rows40 {}
    for {set r 0} {$r < 13} {incr r} {lappend rows40 [expr {$r * 40 & 255}] [expr {$r * 40 >> 8}]}
    if {[dict get $at new]} {
        append out [dataLines $rays $sg]
        append out [dataLines [expr {$rays + 0x100}] [concat $mx $my]]
        append out [mazeAngles [expr {$rays + 0x300}]]
        append out [dataLines $columns [concat $ctab $htab]]
        append out [dataLines [expr {$columns + 0xA0}] $rows40]
        append out [dataLines [expr {$columns + 0x100}] [concat $dXl $dXh]]
        append out [dataLines [expr {$columns + 0x300}] [concat $dYl $dYh]]
        append out [dataLines $heights $bands]
        append out [dataLines [dict get $at products] $prod]
    }
    set copy ""
    if {$stored} {
        append copy "    ztcl::board::copy 0xC800 [format 0x%04X $charsAt] [llength $chars]\n"
        append copy "    ztcl::board::copy 0xCA00 [format 0x%04X $columns] 1280\n"
        append copy "    ztcl::board::poke 0xD010 0\n    ztcl::board::poke 0xD017 0\n    ztcl::board::poke 0xD01D 0\n"
    }
    set body {
set l_ID_px PX
set l_ID_py PY
set l_ID_pa PA
set l_ID_fx 0
set l_ID_fy 0
set l_ID_gx 0
set l_ID_gy 0
set l_ID_f 0
set l_ID_g 0
set l_ID_pc 0
set l_ID_wallcolors {WALLCOLORS 0 0}
set l_ID_n COUNT
set l_ID_objs {OBJS}
set l_ID_key 0
set l_ID_score 0
set l_ID_tick 0
ztcl::board::array l_ID_kind SIZE
ztcl::board::array l_ID_ox SIZE
ztcl::board::array l_ID_oy SIZE
ztcl::board::array l_ID_bx SIZE
ztcl::board::array l_ID_by SIZE
ztcl::board::array l_ID_moves SIZE
ztcl::board::array l_ID_speed SIZE
ztcl::board::array l_ID_range SIZE
ztcl::board::array l_ID_points SIZE
ztcl::board::array l_ID_off SIZE
ztcl::board::array l_ID_v SIZE
ztcl::board::array l_ID_odirty SIZE
ztcl::board::array l_ID_oth SIZE
ztcl::board::array l_ID_ot SIZE
proc level_ID_color {w} {
    global l_ID_wallcolors
    for {set i 0} {$i < [llength $l_ID_wallcolors]} {incr i 2} {
        if {[lindex $l_ID_wallcolors $i] == $w} {return [lindex $l_ID_wallcolors [expr {$i + 1}]]}
    }
    return 9
}
proc level_ID_column {c} {
    global l_ID_pa l_ID_fx l_ID_fy l_ID_gx l_ID_gy l_ID_pc l_ID_f l_ID_g
    set a [expr {($l_ID_pa + [ztcl::board::peek [expr {-13824 + $c}]]) & 255}]
    set s [ztcl::board::peek [expr {RAYS + $a}]]
    set dx [ztcl::board::peek [expr {-13568 + $a}]]
    set hi [ztcl::board::peek [expr {-13312 + $a}]]
    if {$hi} {set dx [expr {$dx + $hi * 256}]}
    set dy [ztcl::board::peek [expr {-13056 + $a}]]
    set hi [ztcl::board::peek [expr {-12800 + $a}]]
    if {$hi} {set dy [expr {$dy + $hi * 256}]}
    if {$s & 1} {
        set stx 1
        if {$dx < 128} {set sx [ztcl::board::peek [expr {$l_ID_gx + $dx}]]} else {set sx [expr {((16 - $l_ID_f) * $dx) >> 4}]}
    } else {
        set stx -1
        if {$dx < 128} {set sx [ztcl::board::peek [expr {$l_ID_fx + $dx}]]} else {set sx [expr {($l_ID_f * $dx) >> 4}]}
    }
    if {$s & 2} {
        set sty 16
        if {$dy < 128} {set sy [ztcl::board::peek [expr {$l_ID_gy + $dy}]]} else {set sy [expr {((16 - $l_ID_g) * $dy) >> 4}]}
    } else {
        set sty -16
        if {$dy < 128} {set sy [ztcl::board::peek [expr {$l_ID_fy + $dy}]]} else {set sy [expr {($l_ID_g * $dy) >> 4}]}
    }
    set cell $l_ID_pc
    while {1} {
        if {$sx < $sy} {
            incr cell $stx
            set w [ztcl::board::peek $cell]
            if {$w} {set d $sx; break}
            if {$sx > 2000} {set d 255; set w 32; break}
            incr sx $dx
        } else {
            incr cell $sty
            set w [ztcl::board::peek $cell]
            if {$w} {set d $sy; break}
            if {$sy > 2000} {set d 255; set w 32; break}
            incr sy $dy
        }
    }
    if {$d > 255} {set d 255}
    set t [ztcl::board::peek [expr {[ztcl::board::peekw [expr {-13784 + $c}]] + $d}]]
    set o [ztcl::board::peek [expr {-13744 + $c}]]
    set top [expr {-15360 + $c}]
    if {$w != [ztcl::board::peek [expr {-13704 + $c}]]} {
        # A new wall: its color in the whole column, and each row.
        ztcl::board::poke [expr {-13704 + $c}] $w
        set k [level_ID_color $w]
        set p [expr {-10240 + $c}]
        for {set r 0} {$r < 25} {incr r} {
            ztcl::board::poke $p $k
            ztcl::board::poke [expr {$p + 1}] $k
            incr p 40
        }
        set y 0
        set y1 88
    } else {
        if {$t == $o} return
        if {$t < $o} {set y [expr {$t & 248}]; set y1 [expr {$o & 248}]} else {set y [expr {$o & 248}]; set y1 [expr {$t & 248}]}
        if {$y1 > 88} {set y1 88}
    }
    ztcl::board::poke [expr {-13744 + $c}] $t
    set k [ztcl::board::peekw [expr {-13664 + ($y >> 2)}]]
    set bot [expr {$top + 960 - $k}]
    set top [expr {$top + $k}]
    if {$y == 0} {
        ztcl::board::poke [expr {$top + 480}] $w
        ztcl::board::poke [expr {$top + 481}] $w
    }
    while {$y <= $y1} {
        if {$y + 8 <= $t} {
            set k 0
            set m 1
        } elseif {$y >= $t} {
            set k $w
            set m $w
        } else {
            set k [expr {1 + $y + 8 - $t}]
            set m [expr {$k + 8}]
        }
        ztcl::board::poke $top $k
        ztcl::board::poke [expr {$top + 1}] $k
        ztcl::board::poke $bot $m
        ztcl::board::poke [expr {$bot + 1}] $m
        incr y 8
        incr top 40
        incr bot -40
    }
}
proc level_ID_frame {} {
    global l_ID_px l_ID_py l_ID_fx l_ID_fy l_ID_gx l_ID_gy l_ID_pc l_ID_f l_ID_g
    set f [expr {$l_ID_px & 15}]
    set g [expr {$l_ID_py & 15}]
    set l_ID_f $f
    set l_ID_g $g
    set l_ID_gx [expr {PRODUCTS + (16 - $f) * 128}]
    set l_ID_gy [expr {PRODUCTS + (16 - $g) * 128}]
    set l_ID_fx [expr {PRODUCTS + $f * 128}]
    set l_ID_fy [expr {PRODUCTS + $g * 128}]
    set l_ID_pc [expr {MAP + ($l_ID_py >> 4) * 16 + ($l_ID_px >> 4)}]
    for {set c 0} {$c < 40} {incr c 2} {level_ID_column $c}
    level_ID_sprites
}
proc level_ID_show {} {
    global l_ID_n l_ID_objs l_ID_kind l_ID_ox l_ID_oy l_ID_bx l_ID_by l_ID_moves l_ID_speed
    global l_ID_range l_ID_points l_ID_off l_ID_v l_ID_odirty l_ID_tick
    ztcl::board::poke 0xDD00 [expr {[ztcl::board::peek 0xDD00] & 252}]
    ztcl::board::poke 0xD018 18
    ztcl::board::poke 0xD016 [expr {[ztcl::board::peek 0xD016] | 16}]
    ztcl::board::poke 0xD020 BG
    ztcl::board::poke 0xD021 BG
    ztcl::board::poke 0xD022 MC1
    ztcl::board::poke 0xD023 MC2
COPY    ztcl::board::fill 0xCA50 80 0
    ztcl::board::poke 0xD015 0
SETUP    for {set i 0} {$i < $l_ID_n} {incr i} {
        set b [expr {$i * 7}]
        set l_ID_kind($i) [lindex $l_ID_objs $b]
        set l_ID_ox($i) [lindex $l_ID_objs [expr {$b + 1}]]
        set l_ID_oy($i) [lindex $l_ID_objs [expr {$b + 2}]]
        set l_ID_bx($i) $l_ID_ox($i)
        set l_ID_by($i) $l_ID_oy($i)
        set l_ID_moves($i) [lindex $l_ID_objs [expr {$b + 3}]]
        set l_ID_speed($i) [lindex $l_ID_objs [expr {$b + 4}]]
        set l_ID_v($i) $l_ID_speed($i)
        set l_ID_range($i) [lindex $l_ID_objs [expr {$b + 5}]]
        set l_ID_points($i) [lindex $l_ID_objs [expr {$b + 6}]]
        set l_ID_off($i) 0
        set l_ID_odirty($i) 1
    }
    set l_ID_tick [ztcl::board::peek 0xA2]
    level_ID_frame
}
# Is the cell under X Y (in 1/16 cells) free? A door opens and becomes
# free, a locked door only after the key.
proc level_ID_free {x y} {
    global l_ID_key
    if {$x < 0 || $y < 0 || $x > 255 || $y > 255} {return 0}
    set a [expr {MAP + ($y >> 4) * 16 + ($x >> 4)}]
    set w [ztcl::board::peek $a]
    if {$w == 0} {return 1}
    if {$w == 30 || ($w == 31 && $l_ID_key)} {
        ztcl::board::poke $a 0
        return 1
    }
    return 0
}
# Moves by the joystick of port 2: left and right turn, up and down walk.
# Gives 1 when the view changed.
proc level_ID_step {} {
    global l_ID_px l_ID_py l_ID_pa
    set j [ztcl::board::peek 0xDC00]
    set moved 0
    if {!($j & 4)} {set l_ID_pa [expr {($l_ID_pa - 4) & 255}]; set moved 1}
    if {!($j & 8)} {set l_ID_pa [expr {($l_ID_pa + 4) & 255}]; set moved 1}
    set dir 0
    if {!($j & 1)} {set dir 1}
    if {!($j & 2)} {set dir -1}
    if {$dir != 0} {
        set ddx [expr {([ztcl::board::peek [expr {STEPX + $l_ID_pa}]] - 8) * $dir}]
        set ddy [expr {([ztcl::board::peek [expr {STEPY + $l_ID_pa}]] - 8) * $dir}]
        set walked 0
        if {[level_ID_free [expr {$l_ID_px + $ddx * 3}] $l_ID_py]} {incr l_ID_px $ddx; set walked 1}
        if {[level_ID_free $l_ID_px [expr {$l_ID_py + $ddy * 3}]]} {incr l_ID_py $ddy; set walked 1}
        if {$walked} {
            level_ID_dirty
            set moved 1
        }
    }
    return $moved
}
# The game: the view and the sprites change only when the player or an
# object moves.
proc level_ID_play {} {
    level_ID_show
    while {1} {
        set v [level_ID_step]
        set s [level_ID_things]
        if {$v || $s > 1} {
            level_ID_frame
        } elseif {$s} {
            level_ID_sprites
        }
    }
}
}
    append body [mazeThingsProcs]
    set n [dict get $things count]
    append out [string map [list MAP [memInt [dict get $at map]] RAYS [memInt $rays] PRODUCTS [memInt [dict get $at products]] \
        STEPX [memInt [expr {$rays + 0x100}]] STEPY [memInt [expr {$rays + 0x200}]] ATAN [memInt [expr {$rays + 0x300}]] \
        PLACES [memInt [expr {$rays + 0x500}]] HEIGHTS [memInt $heights] COPY $copy ID $id PX [expr {$sx * 16 + 8}] PY [expr {$sy * 16 + 8}] \
        SX [expr {$sx * 16 + 8}] SY [expr {$sy * 16 + 8}] PA $pa \
        BG $bg MC1 $mc1 MC2 $mc2 WALLCOLORS $wallColors COUNT $n SIZE [expr {max(1, $n)}] \
        OBJS [expr {$n ? [dict get $things list] : {0 0 0 0 0 0 0}}] SETUP [dict get $things setup]] $body]
    return $out
}
