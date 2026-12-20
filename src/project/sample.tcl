# The demo projects of a new folder: "Comet Garden" for the C64 and
# "Lantern Keep" for the NES. Each has a tile set, sprites, a side
# scroller or a grid of rooms, and sounds, so each editor has something
# to show. The art and the names are made up for gamekit.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::sample {}

# A row of `width` copies of `fill` with `parts` placed at their x.
proc gk::sample::row {width fill args} {
    set row [string repeat $fill $width]
    foreach {x text} $args {
        set row [string replace $row $x [expr {$x + [string length $text] - 1}] $text]
    }
    return [string range $row 0 [expr {$width - 1}]]
}

proc gk::sample::c64 {} {
    gk::files::write project.gk "name {Comet Garden}\ntarget c64\nmain game.tcl\n"
    gk::sprite::save sprites/moth.sprite [dict create format c64multi colors {bg 0 mc1 11 sprite 10 mc2 7} fps 6 frames {
        {
            000000000000 000000000000 300000000003 330000000033 233000000332 223300003322
            222330033222 122233332221 112223322211 011222222110 001122221100 000112211000
            000012210000 000122221000 001220022100 012200002210 122000000221 120000000021
            100000000001 000000000000 000000000000
        }
        {
            000000000000 000000000000 000000000000 000000000000 000000000000 000003300000
            000033330000 000123321000 001223322100 012222222210 122223322221 122233332221
            222330033222 223300003322 233000000332 330000000033 300000000003 000000000000
            000000000000 000000000000 000000000000
        }
    }]
    gk::sprite::save sprites/beetle.sprite [dict create format c64multi colors {bg 0 mc1 9 sprite 5 mc2 13} fps 4 frames {
        {
            000000000000 000000000000 000000000000 000000000000 000000000000 000000000000
            000000000000 000300003000 000030030000 000033330000 000333333000 003322223300
            033222222330 032222222230 322221122223 322211112223 322221122223 032222222230
            003222222300 010100001010 100010010001
        }
    }]
    gk::sprite::save tilesets/garden.tiles [dict create target c64 palette {6 5 9 13} tiles {
        {key G name grass solid 1 rows {33333333 33133313 13111311 11112111 12111121 11121111 21111211 11211111}}
        {key D name dirt solid 1 rows {11211111 11111211 21111111 11121112 11111111 12111121 11112111 21111111}}
        {key B name brick solid 1 rows {22222220 22222220 22222220 00000000 22202222 22202222 22202222 00000000}}
        {key L name leaves solid 0 rows {00333300 03313330 33133133 31333313 33313333 03331330 00333300 00020000}}
        {key S name stem solid 0 rows {00022000 00022000 00222000 00022000 00022200 00022000 00022000 00022000}}
        {key F name flower solid 0 rows {00000000 00300300 00033000 00300300 00020000 00020000 00222000 00020000}}
    }]
    set w 48
    set back {}
    set ground {}
    for {set y 0} {$y < 14} {incr y} {
        switch $y {
            3 {lappend back [row $w . 6 LLL 22 LL 38 LLLL]}
            4 {lappend back [row $w . 5 LLLLL 21 LLLL 37 LLLLLL]}
            5 {lappend back [row $w . 7 S 22 S 39 S]}
            6 {lappend back [row $w . 7 S 22 S 39 S]}
            7 {lappend back [row $w . 7 S 22 S 39 S]}
            8 {lappend back [row $w . 7 S 22 S 39 S]}
            default {lappend back [string repeat . $w]}
        }
        switch $y {
            6 {lappend ground [row $w . 14 BBBB 30 BBB]}
            9 {lappend ground [row $w . 26 BBBBB]}
            10 {lappend ground [row $w . 3 F 12 F 34 F]}
            11 {lappend ground [row $w . 0 GGGGGGGGGGGGGGGGGG 22 GGGGGGGGGGGGGGGGGGGGGGGGGG]}
            12 - 13 {lappend ground [row $w . 0 DDDDDDDDDDDDDDDDDD 22 DDDDDDDDDDDDDDDDDDDDDDDDDD]}
            default {lappend ground [string repeat . $w]}
        }
    }
    gk::level::save levels/garden-1.level [dict create name {Garden 1} kind side tileset garden width $w height 14 \
        layers [dict create back $back ground $ground] objects {
            {id 1 kind spawn x 1 y 10}
            {id 2 kind enemy type beetle x 9 y 10 props {walk 1 range {5 13}}}
            {id 3 kind platform x 18 y 8 w 3 h 1 props {moves up-down range 3 speed 1}}
            {id 4 kind enemy type moth x 28 y 4 props {fly circle radius 2}}
            {id 5 kind item type comet x 31 y 5}
            {id 6 kind door x 46 y 9 w 1 h 2 props {to garden-2}}
        }]
    gk::sound::save sounds/jump.sound {chip sid name Jump description {a short springy jump, rising} wave pulse freq 300 freq_end 900 sweep_ms 120 pw 1200 pw_end 3000 attack 0 decay 7 sustain 0 release 4 gate_ms 90}
    gk::sound::save sounds/zap.sound {chip sid name Zap description {a laser zap that falls fast} wave saw freq 2200 freq_end 120 sweep_ms 180 attack 0 decay 8 sustain 0 release 3 gate_ms 160 filter low cutoff 1400 resonance 9}
    gk::sound::save sounds/boom.sound {chip sid name Boom description {a deep explosion with a long tail} wave noise freq 900 freq_end 200 sweep_ms 600 attack 0 decay 11 sustain 0 release 10 gate_ms 60 filter low cutoff 350 resonance 12}
    gk::files::write game.tcl {# Comet Garden: the title tune. The 6502 subset of Tcl (ztcl::c64).
puts "comet garden"
ztcl::board::sid volume 15
ztcl::board::sid adsr 1 0 6 0 4
ztcl::board::sid wave 1 pulse
ztcl::board::sid pulse 1 1800
foreach n {262 330 392 523} {
    ztcl::board::sid freq 1 $n
    ztcl::board::sid gate 1 1
    after 120
    ztcl::board::sid gate 1 0
}
puts "press fire"
}
}

proc gk::sample::nes {} {
    gk::files::write project.gk "name {Lantern Keep}\ntarget nes\nmain game.tcl\n"
    gk::sprite::save sprites/knight.sprite [dict create format nes palette {0x0f 0x17 0x27 0x30} fps 6 frames {
        {
            0000011111100000 0000122222210000 0001223333221000 0001233113321000
            0001233113321000 0000122222210000 0000011331100000 0001122332211000
            0012222332222100 0122102332012210 0121002332001210 0000012112100000
            0000122002210000 0001220000221000 0011100000011100 0000000000000000
        }
        {
            0000011111100000 0000122222210000 0001223333221000 0001233113321000
            0001233113321000 0000122222210000 0000011331100000 0001122332211000
            0012222332222100 0122102332012210 0121002332001210 0000012112100000
            0000012222100000 0000122112210000 0000111001110000 0000000000000000
        }
    }]
    gk::sprite::save tilesets/keep.tiles [dict create target nes palette {0x0f 0x00 0x10 0x27} tiles {
        {key F name floor solid 0 rows {11111111 11111121 11111111 12111111 11111111 11112111 11111111 21111111}}
        {key W name wall solid 1 rows {22222220 22222220 22222220 00000000 22202222 22202222 22202222 00000000}}
        {key D name door solid 0 rows {00333300 03311330 03111130 03111130 03111130 03113130 03111130 03111130}}
        {key T name torch solid 1 rows {22222220 22232220 22333220 22333220 22232220 00020000 22202222 00000000}}
    }]
    set rw 16
    set rh 11
    set w [expr {$rw * 2}]
    set h [expr {$rh * 2}]
    set rows {}
    for {set y 0} {$y < $h} {incr y} {
        set ry [expr {$y % $rh}]
        set row {}
        for {set x 0} {$x < $w} {incr x} {
            set rx [expr {$x % $rw}]
            set edge [expr {$rx == 0 || $rx == $rw - 1 || $ry == 0 || $ry == $rh - 1}]
            set c F
            if {$edge} {set c W}
            if {$edge && $ry == 0 && ($rx == 4 || $rx == 11)} {set c T}
            # The doors between the rooms.
            if {$ry == 5 && ($x == $rw - 1 || $x == $rw)} {set c D}
            if {$rx == 7 && ($y == $rh - 1 || $y == $rh)} {set c D}
            append row $c
        }
        lappend rows $row
    }
    gk::level::save levels/keep.level [dict create name {The Keep} kind topdown tileset keep width $w height $h room [dict create w $rw h $rh] \
        layers [dict create floor $rows] objects {
            {id 1 kind spawn x 3 y 5}
            {id 2 kind enemy type slime x 10 y 7 props {hp 2 wander 1}}
            {id 3 kind item type key x 20 y 3}
            {id 4 kind enemy type bat x 6 y 15 props {hp 1 fly 1}}
            {id 5 kind trigger x 24 y 15 w 2 h 2 props {event boss}}
        } links {
            {from {0 0} side east to {1 0}}
            {from {1 0} side west to {0 0}}
            {from {0 0} side south to {0 1}}
            {from {0 1} side north to {0 0}}
        }]
    gk::sound::save sounds/coin.sound {chip apu name Coin description {a bright coin pickup} channel pulse1 duty 1 freq 988 volume 15 constant 0 envelope 3 duration_ms 300}
    gk::sound::save sounds/hit.sound {chip apu name Hit description {a short crunchy hit} channel noise noise_period 6 volume 15 constant 0 envelope 1 duration_ms 250}
    gk::sound::save sounds/swoop.sound {chip apu name Swoop description {a swoop that falls} channel pulse2 duty 2 freq 600 volume 12 constant 1 sweep 1 sweep_period 1 sweep_shift 3 length_ms 350 duration_ms 400}
    gk::files::write game.tcl "# Lantern Keep: the NES target has no game backend yet (docs/dev/plan.md).\n"
}

# Makes a demo project in an empty folder.
proc gk::sample::make {target} {
    switch $target {
        c64 {c64}
        nes {nes}
        default {error "bad target \"$target\": must be c64 or nes"}
    }
}
