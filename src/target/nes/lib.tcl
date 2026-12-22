# The NES library of a game: the text of `build/nes-lib.tcl`, which the
# build of the NES game puts before game.tcl (src/target/nes/build.tcl).
# It is a script of the 6502 subset of ztcl::c64 for the board `nes` of
# ztcl::nes, with the art, the levels, and the tunes of the project as
# data, and the procs that show them.
#
# The CHR ROM: pattern table 0 ($0000) has the background: tile 0 is
# empty, then the tiles of each NES tile set in the order of the files.
# Pattern table 1 ($1000) has the sprites: the frames of each NES sprite,
# 8 x 8 tiles from left to right and top to bottom. Each table holds 256
# tiles. The CHR numbers go to `build/chr-map.txt`.
#
# The data goes in the PRG ROM with `ztcl::board::data`, from the top
# ($FFD1) down, so the code of the compiler has the bottom. A block is
# named in the code as @NAME@ and gets its address at the end, as a
# negative int: the ints of the 6502 subset have 16 bits, so $C000 is
# -16384.
#
# The procs (each NAME is the file name, with _ for other characters):
#
#   nes_wait            waits for the next frame (the NMI counts the
#                       frames at $00), and marks the work of the frame
#                       for the simulator (port $401D)
#   nes_pad             the buttons of pad 1: A 128, B 64, Select 32,
#                       Start 16, Up 8, Down 4, Left 2, Right 1
#   nes_off, nes_on     the picture off for big writes to the PPU, and on:
#                       the frames between them are no work of the game
#                       for the simulator
#   level_NAME_show     topdown: shows screen S (32 x 30 tiles at most:
#                       the rooms that fit); side: shows the level from
#                       pixel PX and sets the scroll
#   level_NAME_scroll   side: scrolls to pixel PX, and writes one column
#                       of the tiles that come into view in each frame
#                       through the update list of the NMI (at most 8
#                       pixels a frame). Gives the scroll it set.
#   level_NAME_tile, level_NAME_solid   the CHR number and the solid flag
#                       of the tile at a pixel of the level
#                       (the doors, the keys, and the goals of a level:
#                       src/target/nes/things.tcl)
#   sprite_NAME_show    SLOT FRAME X Y FLIP: the tiles of a frame from
#                       hardware sprite SLOT, at X Y of the screen
#   sprite_hide         SLOT COUNT
#   tune_NAME_start, tune_NAME_tick, tune_NAME_stop   an APU tune: tick
#                       once in each frame plays the steps, in a loop
#   sound_NAME_play     an APU sound: one write of the 4 registers of its
#                       channel
#
# A side level shows at most 30 rows, from an even row of the screen near
# the bottom (`level_NAME_top`, in pixels), so its areas of 2 x 2 tiles
# meet the attribute table. A topdown screen holds the rooms that fit in
# 32 x 30 tiles; its 960 names and 64 attribute bytes are data.
#
# The rules of the PPU and the APU come from the NESdev wiki: the PPU
# registers, the nametables, the attribute tables, the palettes
# ($3F10 mirrors $3F00), OAM (Y is the line minus 1), and the APU
# registers and its length counter table (docs/references/).
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::nes {
    # The length counter table of the APU: the value of each index.
    variable lengths {10 254 20 2 40 4 80 6 160 8 60 10 14 12 26 14 12 16 24 18 48 20 96 22 192 24 72 26 16 28 32 30}
    # The data blocks of the text being made: name bytes ...
    variable blocks {}
    # The assets of the last lib that are not in it, in plain words.
    variable notes {}
}

# A name of the 6502 subset from a file name.
proc gk::nes::ident {rel} {
    set id [string map {- _} [file rootname [file tail $rel]]]
    regsub -all {[^A-Za-z0-9_]} $id _ id
    return $id
}

# The CHR of the game: a dict with `bg` and `spr` (the bytes of the 2
# pattern tables), `tiles` (tile set file -> its first CHR number),
# `sprites` (sprite file -> {first tiles-a-frame cols rows palette}),
# `solid` (256 flags, by CHR number), and `map` (the lines of
# chr-map.txt).
proc gk::nes::gameChr {} {
    set bg [string repeat \0 16]
    set spr ""
    set solid [lrepeat 256 0]
    set tiles {}
    set sprites {}
    set map {}
    foreach rel [gk::files::assets tiles] {
        set d [gk::sprite::load $rel]
        if {[gk::sprite::target $d] ne "nes"} continue
        set first [expr {[string length $bg] / 16}]
        dict set tiles $rel $first
        set i 0
        foreach t [dict get $d tiles] {
            set n [expr {[string length $bg] / 16}]
            if {$n < 256} {lset solid $n [expr {[dict exists $t solid] && [dict get $t solid] ? 1 : 0}]}
            append bg [gamekit::sprite encode nes [dict get $t rows]]
            lappend map "bg  [format %3d $n] $rel tile [dict get $t key] ([dict get $t name])"
            incr i
        }
    }
    set p 0
    foreach rel [gk::files::assets sprite] {
        set d [gk::sprite::load $rel]
        if {[gk::sprite::target $d] ne "nes"} continue
        set f0 [lindex [gk::sprite::frames $d] 0]
        set cols [expr {[string length [lindex $f0 0]] / 8}]
        set rows [expr {[llength $f0] / 8}]
        set first [expr {[string length $spr] / 16}]
        dict set sprites $rel [list $first [expr {$cols * $rows}] $cols $rows [expr {$p % 4}]]
        set i 0
        foreach f [gk::sprite::frames $d] {
            lappend map "spr [format %3d [expr {[string length $spr] / 16}]] $rel frame $i ($cols x $rows tiles, color set [expr {$p % 4 + 1}])"
            append spr [gamekit::sprite encode nes $f]
            incr i
        }
        incr p
    }
    if {[string length $bg] > 4096} {error "the NES tile sets have [expr {[string length $bg] / 16 - 1}] tiles: the background of the NES holds 255"}
    if {[string length $spr] > 4096} {error "the NES sprites have [expr {[string length $spr] / 16}] tiles of 8 x 8: the NES holds 256"}
    dict create bg $bg spr $spr tiles $tiles sprites $sprites solid $solid map $map
}

# Adds a data block NAME of BYTES (a list of ints).
proc gk::nes::block {name bytes} {
    variable blocks
    lappend blocks $name $bytes
}

# The palette of 32 colors: the 4 color sets of level D (or of the
# first NES tile set), then the 4 sets of the sprites. Each color 0 of
# the sprites is the background color: $3F10 mirrors $3F00.
proc gk::nes::palette {d chr} {
    set pal [lrepeat 32 15]
    if {[dict size $d]} {
        set p 0
        foreach set [gk::level::palettes $d] {
            foreach n [lrange $set 0 3] j {0 1 2 3} {if {$n ne ""} {lset pal [expr {$p * 4 + $j}] [expr {[gk::sprite::num $n] & 63}]}}
            incr p
        }
    }
    dict for {rel s} [dict get $chr sprites] {
        set q [lindex $s 4]
        set d2 [gk::sprite::load $rel]
        foreach n [lrange [dict get $d2 palette] 1 3] j {1 2 3} {lset pal [expr {16 + $q * 4 + $j}] [expr {[gk::sprite::num $n] & 63}]}
    }
    foreach j {16 20 24 28} {lset pal $j [lindex $pal 0]}
    return $pal
}

# The CHR number of each tile key of level D.
proc gk::nes::keys {d chr} {
    set ts [gk::level::tileset $d]
    set rel tilesets/[dict get $d tileset].tiles
    set first [expr {[dict exists $chr tiles $rel] ? [dict get $chr tiles $rel] : 1}]
    set index {}
    set i 0
    foreach t [dict get $ts tiles] {dict set index [dict get $t key] [expr {($first + $i) & 255}]; incr i}
    return $index
}

# The CHR number of the cell X Y of level D: the top layer with a tile.
proc gk::nes::cell {d index layers x y} {
    if {$x < 0 || $y < 0 || $x >= [dict get $d width] || $y >= [dict get $d height]} {return 0}
    set n 0
    foreach layer $layers {
        set k [gk::level::tileAt $d $layer $x $y]
        if {$k ne "." && [dict exists $index $k]} {set n [dict get $index $k]}
    }
    return $n
}

# The attribute byte of an area of 4 x 4 tiles whose top left tile is
# the cell X Y of level D: the color set of each 2 x 2 tiles.
proc gk::nes::attr {d x y} {
    set b 0
    foreach {dx dy shift} {0 0 0 2 0 2 0 2 4 2 2 6} {
        set cx [expr {$x + $dx}]
        set cy [expr {$y + $dy}]
        if {$cx >= 0 && $cy >= 0 && $cx < [dict get $d width] && $cy < [dict get $d height]} {
            set b [expr {$b | ([gk::level::areaAt $d $cx $cy] << $shift)}]
        }
    }
    return $b
}

# The globals and the procs of the objects and the spawn of level D.
proc gk::nes::things {d id} {
    set x 16
    set y 16
    foreach o [dict get $d objects] {
        if {[dict get $o kind] eq "spawn"} {
            set x [expr {[dict get $o x] * 8}]
            set y [expr {[dict get $o y] * 8}]
            break
        }
    }
    set out "set level_${id}_spawnx $x\nset level_${id}_spawny $y\n"
    append out [gk::c64::exportThings $d $id]
    append out [places $d $id key] [places $d $id goal]
    return $out
}

# The tile and solid procs of a level: the map MAP has H cells a column.
# With DOORS 1 (a level with locked doors) an open door has the tile
# OPEN, and a shut one is solid.
proc gk::nes::tileProcs {id w h {doors 0} {open 0}} {
    set pw [expr {$w * 8}]
    set ph [expr {$h * 8}]
    set tile ""
    set solid ""
    if {$doors} {
        set tile "    global level_${id}_opened
    if {\$level_${id}_opened != 0} {
        set n \[level_${id}_doorCell \$px \$py\]
        if {\$n >= 0 && ((\$level_${id}_opened >> \$n) & 1)} {return $open}
    }
"
        set solid "    if {\[level_${id}_doorAt \$px \$py\] >= 0} {return 1}\n"
    }
    return "proc level_${id}_tile {px py} {
    if {\$px < 0 || \$py < 0 || \$px >= $pw || \$py >= $ph} {return -1}
$tile    return \[ztcl::board::peek \[expr {@level_${id}_map@ + (\$px / 8) * $h + \$py / 8}\]\]
}
proc level_${id}_solid {px py} {
    set t \[level_${id}_tile \$px \$py\]
    if {\$t < 0} {return \[expr {\$py < $ph}\]}
$solid    return \[ztcl::board::peek \[expr {@nes_solid@ + \$t}\]\]
}
"
}

# The data and the procs of a topdown level D.
proc gk::nes::topdown {d id chr} {
    set index [keys $d $chr]
    set layers [gk::level::layerNames $d]
    set w [dict get $d width]
    set h [dict get $d height]
    set rw [expr {[dict exists $d room w] ? [dict get $d room w] : 32}]
    set rh [expr {[dict exists $d room h] ? [dict get $d room h] : 30}]
    set ww [expr {min(32, max(1, 32 / $rw) * $rw)}]
    set wh [expr {min(30, max(1, 30 / $rh) * $rh)}]
    set sw [expr {($w + $ww - 1) / $ww}]
    set sh [expr {($h + $wh - 1) / $wh}]
    set map {}
    for {set x 0} {$x < $w} {incr x} {
        for {set y 0} {$y < $h} {incr y} {lappend map [cell $d $index $layers $x $y]}
    }
    block level_${id}_map $map
    set screens {}
    for {set sy 0} {$sy < $sh} {incr sy} {
        for {set sx 0} {$sx < $sw} {incr sx} {
            set ox [expr {$sx * $ww}]
            set oy [expr {$sy * $wh}]
            for {set y 0} {$y < 30} {incr y} {
                for {set x 0} {$x < 32} {incr x} {
                    lappend screens [expr {$x < $ww && $y < $wh ? [cell $d $index $layers [expr {$ox + $x}] [expr {$oy + $y}]] : 0}]
                }
            }
            for {set by 0} {$by < 8} {incr by} {
                for {set bx 0} {$bx < 8} {incr bx} {
                    lappend screens [attr $d [expr {$ox + $bx * 4}] [expr {$oy + $by * 4}]]
                }
            }
        }
    }
    block level_${id}_screens $screens
    block level_${id}_pal [palette $d $chr]
    set doors [lockedDoors $d]
    set open [openTile $map [dict get $chr solid]]
    set out "# The level \"[string map {\n { } \r { }} [dict get $d name]]\": topdown, $w x $h tiles, $sw x $sh screens of $ww x $wh tiles.\n"
    append out "set level_${id}_ox 0\nset level_${id}_oy 0\n"
    append out "proc level_${id}_show {s} {
    global level_${id}_ox level_${id}_oy
    nes_off
    nes_vram 0x3F 0 @level_${id}_pal@ 32
    nes_vram 0x20 0 \[expr {@level_${id}_screens@ + \$s * 1024}\] 1024
    set level_${id}_ox \[expr {\$s % $sw * [expr {$ww * 8}]}\]
    set level_${id}_oy \[expr {\$s / $sw * [expr {$wh * 8}]}\]
    ztcl::board::poke 6 0
[doorShow $id $doors]    ztcl::board::poke 7 0
    ztcl::board::poke 4 \[expr {\[ztcl::board::peek 4\] & 254}\]
    nes_on
}
proc level_${id}_screenAt {px py} {
    return \[expr {\$py / [expr {$wh * 8}] * $sw + \$px / [expr {$ww * 8}]}\]
}
"
    append out [doorProcs $id $doors $ww $wh $open]
    append out [tileProcs $id $w $h [expr {[llength $doors] > 0}] $open]
    append out [things $d $id]
    return $out
}

# The data and the procs of a side level D.
proc gk::nes::side {d id chr} {
    set index [keys $d $chr]
    set layers [gk::level::layerNames $d]
    set w [dict get $d width]
    set h [expr {min(30, [dict get $d height])}]
    set off [expr {(30 - $h) / 2 * 2}]
    if {$off + $h == 30 && $off >= 2} {incr off -2}
    set map {}
    for {set x 0} {$x < $w} {incr x} {
        for {set y 0} {$y < $h} {incr y} {lappend map [cell $d $index $layers $x $y]}
    }
    block level_${id}_map $map
    set attrs {}
    for {set g 0} {$g < ($w + 3) / 4} {incr g} {
        for {set r 0} {$r < 8} {incr r} {lappend attrs [attr $d [expr {$g * 4}] [expr {$r * 4 - $off}]]}
    }
    block level_${id}_attrs $attrs
    block level_${id}_pal [palette $d $chr]
    set lomax [expr {max(0, $w - 64)}]
    set pxmax [expr {max(0, $w * 8 - 256)}]
    set top [expr {$off * 32}]
    set out "# The level \"[string map {\n { } \r { }} [dict get $d name]]\": side, $w x $h tiles, from row $off of the screen.\n"
    append out "set level_${id}_top [expr {$off * 8}]\nset level_${id}_lo 0\n"
    append out "proc level_${id}_camera {px} {
    ztcl::board::poke 6 \[expr {\$px & 255}\]
    ztcl::board::poke 4 \[expr {(\[ztcl::board::peek 4\] & 254) | ((\$px >> 8) & 1)}\]
}
proc level_${id}_show {px} {
    global level_${id}_lo
    if {\$px < 0} {set px 0}
    if {\$px > $pxmax} {set px $pxmax}
    nes_off
    nes_vram 0x3F 0 @level_${id}_pal@ 32
    ztcl::board::poke 0x2006 0x20
    ztcl::board::poke 0x2006 0
    for {set i 0} {\$i < 2048} {incr i} {ztcl::board::poke 0x2007 0}
    set lo \[expr {\$px / 8 - 15}\]
    if {\$lo < 0} {set lo 0}
    if {\$lo > $lomax} {set lo $lomax}
    set e \[expr {\$lo + 64}\]
    if {\$e > $w} {set e $w}
    ztcl::board::poke 0x2000 4
    for {set c \$lo} {\$c < \$e} {incr c} {
        set s \[expr {\$c & 63}\]
        set a \[expr {((\$s & 32) ? 0x2400 : 0x2000) + $top + (\$s & 31)}\]
        ztcl::board::poke 0x2006 \[expr {\$a >> 8}\]
        ztcl::board::poke 0x2006 \[expr {\$a & 255}\]
        set src \[expr {@level_${id}_map@ + \$c * $h}\]
        for {set j 0} {\$j < $h} {incr j} {ztcl::board::poke 0x2007 \[ztcl::board::peek \[expr {\$src + \$j}\]\]}
    }
    ztcl::board::poke 0x2000 0
    for {set g \[expr {\$lo / 4}\]} {\$g < (\$e + 3) / 4} {incr g} {
        set b \[expr {((\$g & 8) ? 0x27C0 : 0x23C0) + (\$g & 7)}\]
        for {set r 0} {\$r < 8} {incr r} {
            ztcl::board::poke 0x2006 \[expr {(\$b + \$r * 8) >> 8}\]
            ztcl::board::poke 0x2006 \[expr {(\$b + \$r * 8) & 255}\]
            ztcl::board::poke 0x2007 \[ztcl::board::peek \[expr {@level_${id}_attrs@ + \$g * 8 + \$r}\]\]
        }
    }
    set level_${id}_lo \$lo
    ztcl::board::poke 7 0
    level_${id}_camera \$px
    nes_on
}
proc level_${id}_column {c} {
    set s \[expr {\$c & 63}\]
    set a \[expr {((\$s & 32) ? 0x2400 : 0x2000) + $top + (\$s & 31)}\]
    ztcl::board::poke 0x300 \[expr {\$a >> 8}\]
    ztcl::board::poke 0x301 \[expr {\$a & 255}\]
    ztcl::board::poke 0x302 [expr {$h | 128}]
    ztcl::board::copy 0x303 \[expr {@level_${id}_map@ + \$c * $h}\] $h
    set g \[expr {\$c / 4}\]
    set b \[expr {((\$g & 8) ? 0x27C0 : 0x23C0) + (\$g & 7)}\]
    set src \[expr {@level_${id}_attrs@ + \$g * 8}\]
    set q [expr {0x303 + $h}]
    for {set r 0} {\$r < 8} {incr r} {
        ztcl::board::poke \$q \[expr {\$b >> 8}\]
        ztcl::board::poke \[expr {\$q + 1}\] \[expr {(\$b + \$r * 8) & 255}\]
        ztcl::board::poke \[expr {\$q + 2}\] 1
        ztcl::board::poke \[expr {\$q + 3}\] \[ztcl::board::peek \[expr {\$src + \$r}\]\]
        incr q 4
    }
    ztcl::board::poke \$q 255
    ztcl::board::poke 1 1
}
proc level_${id}_scroll {px} {
    global level_${id}_lo
    if {\$px < 0} {set px 0}
    if {\$px > $pxmax} {set px $pxmax}
    level_${id}_camera \$px
    set t \[expr {\$px / 8 - 15}\]
    if {\$t < 0} {set t 0}
    if {\$t > $lomax} {set t $lomax}
    if {\[ztcl::board::peek 1\] == 0} {
        if {\$level_${id}_lo < \$t} {
            level_${id}_column \[expr {\$level_${id}_lo + 64}\]
            incr level_${id}_lo
        } elseif {\$level_${id}_lo > \$t} {
            incr level_${id}_lo -1
            level_${id}_column \$level_${id}_lo
        }
    }
    return \$px
}
"
    append out [tileProcs $id $w $h]
    append out [things $d $id]
    return $out
}

# The proc that shows sprite REL: its frames are tiles FIRST on of
# pattern table 1, N tiles a frame, COLS x ROWS, with color set PAL.
proc gk::nes::spriteProc {rel first n cols rows pal} {
    set id [ident $rel]
    set out "proc sprite_${id}_show {slot frame x y flip} {
    set a \[expr {512 + \$slot * 4}\]
    set t \[expr {$first + \$frame * $n}\]
    set at \[expr {\$flip ? [expr {$pal | 64}] : $pal}\]
    for {set j 0} {\$j < $rows} {incr j} {
        for {set i 0} {\$i < $cols} {incr i} {
            set sx \[expr {\$flip ? \$x + ([expr {$cols - 1}] - \$i) * 8 : \$x + \$i * 8}\]
            set sy \[expr {\$y + \$j * 8 - 1}\]
            if {\$sx < 0 || \$sx > 255 || \$sy < 0 || \$sy > 238} {
                ztcl::board::poke \$a 255
            } else {
                ztcl::board::poke \$a \$sy
            }
            ztcl::board::poke \[expr {\$a + 1}\] \[expr {\$t + \$j * $cols + \$i}\]
            ztcl::board::poke \[expr {\$a + 2}\] \$at
            ztcl::board::poke \[expr {\$a + 3}\] \$sx
            incr a 4
        }
    }
}
set sprite_${id}_tiles $n
"
    return $out
}

# The APU registers of the start of a note of the sound S on CH:
# {reg0 reg1 reg2-or-empty}. reg2 is the period of the noise.
proc gk::nes::regs {ch s} {
    set get {{k def} {upvar 1 s s; expr {[dict exists $s $k] ? [dict get $s $k] : $def}}}
    set c [apply $get constant 0]
    set v [expr {$c ? [apply $get volume 15] : [apply $get envelope 6]}]
    set r0 [expr {([apply $get loop 0] << 5) | ($c << 4) | ($v & 15)}]
    switch $ch {
        triangle {return [list 255 0 ""]}
        noise {return [list $r0 0 [expr {([apply $get noise_short 0] << 7) | ([apply $get noise_period 6] & 15)}]]}
    }
    set r0 [expr {(([apply $get duty 2] & 3) << 6) | $r0}]
    set r1 [expr {[apply $get sweep 0] ? 128 | (([apply $get sweep_period 0] & 7) << 4) | ([apply $get sweep_negate 0] << 3) | ([apply $get sweep_shift 0] & 7) : 8}]
    return [list $r0 $r1 ""]
}

# The base register of a channel.
proc gk::nes::chanBase {ch} {
    dict get {pulse1 0x4000 pulse2 0x4004 triangle 0x4008 noise 0x400C} $ch
}

# The data and the procs of an APU tune D: 3 bytes for each step and
# channel (pulse1, pulse2, triangle, noise): 1 for a new note, 2 for a
# release, 0 to hold, then the timer, low byte first, with the length
# index 1 (254 half frames) in the high byte. Each step lasts a whole
# number of frames at 60.1 frames a second.
proc gk::nes::tune {rel} {
    set d [gk::tune::load $rel]
    if {[dict get $d chip] ne "apu"} {return ""}
    set id [ident $rel]
    set steps [dict get $d steps]
    set table [lrepeat [expr {$steps * 12}] 0]
    set used {}
    foreach t [dict get $d tracks] {
        set ch [expr {[dict exists $t sound channel] ? [dict get $t sound channel] : "pulse1"}]
        set c [lsearch {pulse1 pulse2 triangle noise} $ch]
        if {$c < 0} continue
        dict set used $ch [dict get $t sound]
        set div [expr {$ch eq "triangle" ? 32 : 16}]
        foreach {s n l} [dict get $t notes] {
            if {$s < 0 || $s >= $steps} continue
            set timer [expr {max(8, min(2047, int(round(1789773.0 / ($div * [gk::tune::hz $n])) - 1)))}]
            set i [expr {$s * 12 + $c * 3}]
            lset table $i 1
            lset table [expr {$i + 1}] [expr {$timer & 255}]
            lset table [expr {$i + 2}] [expr {($timer >> 8) | 8}]
            set e [expr {$s + $l}]
            if {$e < $steps && [lindex $table [expr {$e * 12 + $c * 3}]] == 0} {lset table [expr {$e * 12 + $c * 3}] 2}
        }
    }
    block tune_${id} $table
    set fps [expr {max(1, int(round([gk::tune::stepMs $d] * 60.0988 / 1000)))}]
    set out "# The tune \"[string map {\n { } \r { }} [dict get $d name]]\": $steps steps of $fps frames.\n"
    append out "set tune_${id}_on 0\nset tune_${id}_step 0\nset tune_${id}_wait 0\n"
    append out "proc tune_${id}_start {} {\n    global tune_${id}_on tune_${id}_step tune_${id}_wait\n"
    append out "    set tune_${id}_step 0\n    set tune_${id}_wait 0\n    set tune_${id}_on 1\n}\n"
    append out "proc tune_${id}_stop {} {\n    global tune_${id}_on\n    set tune_${id}_on 0\n"
    append out "    ztcl::board::poke 0x4000 48\n    ztcl::board::poke 0x4004 48\n    ztcl::board::poke 0x4008 128\n    ztcl::board::poke 0x400B 8\n    ztcl::board::poke 0x400C 48\n}\n"
    append out "proc tune_${id}_tick {} {\n    global tune_${id}_on tune_${id}_step tune_${id}_wait\n"
    append out "    if {\$tune_${id}_on == 0} {return 0}\n"
    append out "    if {\$tune_${id}_wait > 0} {\n        incr tune_${id}_wait -1\n        return 0\n    }\n"
    append out "    set tune_${id}_wait [expr {$fps - 1}]\n"
    append out "    set p \[expr {@tune_${id}@ + \$tune_${id}_step * 12}\]\n"
    set c 0
    foreach ch {pulse1 pulse2 triangle noise} {
        if {[dict exists $used $ch]} {
            set base [chanBase $ch]
            lassign [regs $ch [dict get $used $ch]] r0 r1 r2
            set q "\[expr {\$p + [expr {$c * 3}]}\]"
            append out "    set c \[ztcl::board::peek $q\]\n"
            append out "    if {\$c == 1} {\n"
            append out "        ztcl::board::poke [format 0x%04X $base] $r0\n"
            if {$ch ne "triangle"} {
                if {$ch eq "noise"} {
                    append out "        ztcl::board::poke 0x400E $r2\n        ztcl::board::poke 0x400F 8\n"
                } else {
                    append out "        ztcl::board::poke [format 0x%04X [expr {$base + 1}]] $r1\n"
                }
            }
            if {$ch ne "noise"} {
                append out "        ztcl::board::poke [format 0x%04X [expr {$base + 2}]] \[ztcl::board::peek \[expr {\$p + [expr {$c * 3 + 1}]}\]\]\n"
                append out "        ztcl::board::poke [format 0x%04X [expr {$base + 3}]] \[ztcl::board::peek \[expr {\$p + [expr {$c * 3 + 2}]}\]\]\n"
            }
            append out "    } elseif {\$c == 2} {\n"
            if {$ch eq "triangle"} {
                append out "        ztcl::board::poke 0x4008 128\n        ztcl::board::poke 0x400B 8\n"
            } else {
                append out "        ztcl::board::poke [format 0x%04X $base] [expr {($r0 & 0xC0) | 48}]\n"
            }
            append out "    }\n"
        }
        incr c
    }
    append out "    incr tune_${id}_step\n    if {\$tune_${id}_step >= $steps} {set tune_${id}_step 0}\n    return 0\n}\n"
    return $out
}

# The proc that plays an APU sound REL: the 4 registers of its channel,
# with the length counter nearest to its time.
proc gk::nes::sound {rel} {
    variable lengths
    set d [gk::sound::load $rel]
    if {[dict get $d chip] ne "apu"} {return ""}
    set id [ident $rel]
    set ch [gk::sound::value $d channel]
    set s {}
    foreach k {duty volume constant envelope loop sweep sweep_period sweep_negate sweep_shift noise_period noise_short} {
        dict set s $k [gk::sound::value $d $k]
    }
    lassign [regs $ch $s] r0 r1 r2
    set ms [gk::sound::value $d length_ms]
    if {$ms <= 0} {set ms [gk::sound::value $d duration_ms]}
    set want [expr {$ms * 120.0 / 1000}]
    set best 1
    set i 0
    foreach v $lengths {
        if {abs($v - $want) < abs([lindex $lengths $best] - $want)} {set best $i}
        incr i
    }
    set div [expr {$ch eq "triangle" ? 32 : 16}]
    set timer [expr {max(8, min(2047, int(round(1789773.0 / ($div * [gk::sound::value $d freq])) - 1)))}]
    set base [chanBase $ch]
    set out "proc sound_${id}_play {} {\n"
    if {$ch eq "triangle"} {set r0 [expr {min(127, int($ms * 240 / 1000))}]}
    append out "    ztcl::board::poke [format 0x%04X $base] $r0\n"
    if {$ch eq "noise"} {
        append out "    ztcl::board::poke 0x400E $r2\n"
    } else {
        if {$ch ne "triangle"} {append out "    ztcl::board::poke [format 0x%04X [expr {$base + 1}]] $r1\n"}
        append out "    ztcl::board::poke [format 0x%04X [expr {$base + 2}]] [expr {$timer & 255}]\n"
    }
    append out "    ztcl::board::poke [format 0x%04X [expr {$base + 3}]] [expr {($best << 3) | ($ch eq "noise" ? 0 : $timer >> 8)}]\n}\n"
    return $out
}

# The procs that every game gets.
proc gk::nes::runtime {} {
    return {proc nes_wait {} {
    ztcl::board::poke 0x401D 0
    set f [ztcl::board::peek 0]
    while {[ztcl::board::peek 0] == $f} {}
    ztcl::board::poke 0x401D 1
}
proc nes_pad {} {
    return [ztcl::board::peek 2]
}
proc nes_off {} {
    if {[ztcl::board::peek 4] & 128} {
        nes_wait
    } else {
        while {([ztcl::board::peek 0x2002] & 128) == 0} {}
    }
    ztcl::board::poke 0x2000 0
    ztcl::board::poke 0x2001 0
    ztcl::board::poke 0x401D 0
    set x [ztcl::board::peek 0x2002]
}
proc nes_on {} {
    ztcl::board::poke 4 [expr {[ztcl::board::peek 4] | 136}]
    ztcl::board::poke 0x2000 [ztcl::board::peek 4]
    ztcl::board::poke 5 30
    nes_wait
}
proc nes_vram {hi lo src n} {
    ztcl::board::poke 0x2006 $hi
    ztcl::board::poke 0x2006 $lo
    for {set i 0} {$i < $n} {incr i} {ztcl::board::poke 0x2007 [ztcl::board::peek [expr {$src + $i}]]}
}
proc sprite_hide {slot count} {
    ztcl::board::fill [expr {512 + $slot * 4}] [expr {$count * 4}] 255
}
}
}

# The text of build/nes-lib.tcl, and the CHR map. Gives {text map}.
proc gk::nes::lib {} {
    variable blocks
    variable notes {}
    set blocks {}
    set chr [gameChr]
    set out "# The NES library of the project, from gamekit. The build puts it before game.tcl.\n"
    append out "# CHR: [expr {[string length [dict get $chr bg]] / 16}] background tiles at \$0000, [expr {[string length [dict get $chr spr]] / 16}] sprite tiles at \$1000.\n"
    set bytes [dict get $chr bg]
    for {set i 0} {$i < [string length $bytes]} {incr i 256} {
        binary scan [string range $bytes $i [expr {$i + 255}]] cu* b
        append out "ztcl::board::chr $i {$b}\n"
    }
    set bytes [dict get $chr spr]
    for {set i 0} {$i < [string length $bytes]} {incr i 256} {
        binary scan [string range $bytes $i [expr {$i + 255}]] cu* b
        append out "ztcl::board::chr [expr {4096 + $i}] {$b}\n"
    }
    block nes_solid [dict get $chr solid]
    append out [runtime]
    foreach rel [gk::files::assets level] {
        set lname [file rootname [file tail $rel]]
        if {[catch {gk::level::load $rel} d]} {
            lappend notes "The level $lname did not load: $d"
            continue
        }
        if {[catch {gk::sprite::target [gk::level::tileset $d]} t] || $t ne "nes"} {
            lappend notes "The level $lname is not in the NES game: its tile set is not an NES tile set."
            continue
        }
        if {[dict get $d kind] eq "firstperson"} {
            lappend notes "The level $lname is not in the NES game: first person levels play on the C64 only for now."
            continue
        }
        set id [gk::files::exportName levels $rel]
        if {[dict get $d kind] eq "side"} {
            append out [side $d $id $chr]
        } else {
            append out [topdown $d $id $chr]
        }
    }
    dict for {rel s} [dict get $chr sprites] {
        gk::files::exportName sprites $rel
        append out [spriteProc $rel {*}$s]
    }
    foreach rel [gk::files::assets tune] {
        set t [tune $rel]
        if {$t eq ""} {
            lappend notes "The tune [file rootname [file tail $rel]] is not in the NES game: it is a SID tune of the C64."
            continue
        }
        gk::files::exportName tunes $rel
        append out $t
    }
    foreach rel [gk::files::assets sound] {
        set t [sound $rel]
        if {$t eq ""} {
            lappend notes "The sound [file rootname [file tail $rel]] is not in the NES game: it is a SID sound of the C64."
            continue
        }
        gk::files::exportName sounds $rel
        append out $t
    }
    foreach rel [gk::files::assets sprite] {
        if {[gk::sprite::target [gk::sprite::load $rel]] ne "nes"} {lappend notes "The sprite [file rootname [file tail $rel]] is not in the NES game: it is a C64 sprite."}
    }
    # The data from the top of the PRG ROM down.
    set top 0xFFD2
    set data ""
    set addrs {}
    foreach {name b} $blocks {
        set top [expr {$top - [llength $b]}]
        lappend addrs @$name@ [expr {$top - 65536}]
        append data "ztcl::board::data [format 0x%04X $top] {$b}\n"
    }
    if {$top < 0x8400} {error "the data of the NES game has [expr {0xFFD2 - $top}] bytes: the PRG ROM of 32 KB has no room for the code"}
    set out [string map $addrs $out]
    append out "# The data: [expr {0xFFD2 - $top}] bytes from [format \$%04X $top].\n$data"
    return [list $out [dict get $chr map]]
}
