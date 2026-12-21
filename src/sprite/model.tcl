# The model of the sprites and the tile sets, with no UI.
#
# A sprite file (`sprites/NAME.sprite`) is a dict:
#
#   format   c64multi, c64hires, or nes
#   colors   C64: {bg N mc1 N sprite N mc2 N}, each a color 0 to 15
#   palette  NES: four color numbers $00 to $3F; index 0 is transparent
#   fps      the frames per second of the animation
#   frames   a list of frames; a frame is a list of rows of 0 to 3
#
# A tile set (`tilesets/NAME.tiles`) is a dict with `target` (c64 or
# nes), `palette` (four colors of the target: C64 0 to 15, NES $00 to
# $3F), and `tiles`: a list of dicts, each with `key` (one character
# for the rows of a level), `name`, `solid` (0 or 1), and `rows` (8
# rows of 8 indexes).
#
# A C64 character set is a tile set with `mode chars`: each tile is a
# multicolor character of the VIC-II, 4 wide pixels by 8 rows. Its
# `palette` has 3 colors that each character shares: the background
# ($D021), mc1 ($D022), and mc2 ($D023). Each tile has its own `color`,
# 0 to 7: the color RAM of the cells that show it, for the index 3. The
# hardware allows only 0 to 7 there, because bit 3 of the color RAM
# turns on the multicolor mode of the cell.
#
# The editor works on an "image set": the frames of a sprite, or the
# tiles of a tile set as frames. `frames` and `withFrames` give and set
# them for each kind. The checks of the sizes and the indexes are in Zig
# (`gamekit::sprite check`); this file checks the colors.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::sprite {}

proc gk::sprite::blankFrame {format {w 16} {h 16}} {
    switch $format {
        c64hires {set w 24; set h 21}
        c64multi {set w 12; set h 21}
    }
    return [lrepeat $h [string repeat 0 $w]]
}

proc gk::sprite::new {format} {
    switch $format {
        c64multi {return [dict create format c64multi colors {bg 0 mc1 2 sprite 7 mc2 1} fps 8 frames [list [blankFrame c64multi]]]}
        c64hires {return [dict create format c64hires colors {bg 0 sprite 1} fps 8 frames [list [blankFrame c64hires]]]}
        nes {return [dict create format nes palette {0x0f 0x16 0x27 0x30} fps 8 frames [list [blankFrame nes]]]}
    }
    error "bad format \"$format\": must be c64hires, c64multi, or nes"
}

proc gk::sprite::load {rel} {
    set d [gk::files::readDict $rel]
    if {[gk::files::kindOf $rel] eq "tiles"} {
        set d [dict merge {target nes palette {0x0f 0x1a 0x29 0x30} tiles {}} $d]
    } else {
        set fmt [expr {[dict exists $d format] ? [dict get $d format] : "c64multi"}]
        set d [dict merge [new $fmt] $d]
    }
    return $d
}

proc gk::sprite::text {d} {
    if {[dict exists $d tiles]} {
        set out {}
        dict for {k v} $d {
            if {$k ne "tiles"} {append out "[list $k] [list $v]\n"}
        }
        append out "tiles \{\n"
        foreach t [dict get $d tiles] {
            append out "    \{"
            set first 1
            dict for {k v} $t {
                if {$k eq "rows"} continue
                append out [expr {$first ? "" : " "}] [list $k] " " [list $v]
                set first 0
            }
            append out " rows \{\n"
            foreach row [dict get $t rows] {append out "        $row\n"}
            append out "    \}\}\n"
        }
        append out "\}\n"
        return $out
    }
    set out {}
    dict for {k v} $d {
        if {$k ne "frames"} {append out "[list $k] [list $v]\n"}
    }
    append out "frames \{\n"
    foreach f [dict get $d frames] {
        append out "    \{\n"
        foreach row $f {append out "        $row\n"}
        append out "    \}\n"
    }
    append out "\}\n"
    return $out
}

proc gk::sprite::save {rel d} {
    gk::files::write $rel [text $d]
}

# The format of the Zig codec for the frames of an image set.
# 1 for a C64 character set.
proc gk::sprite::chars {d} {
    expr {[dict exists $d tiles] && [dict exists $d mode] && [dict get $d mode] eq "chars"}
}

# How many screen pixels wide a pixel of the file is: 2 for C64
# multicolor.
proc gk::sprite::wide {d} {
    expr {[chars $d] || ([dict exists $d format] && [dict get $d format] eq "c64multi") ? 2 : 1}
}

proc gk::sprite::codecFormat {d} {
    if {[chars $d]} {return c64char}
    if {[dict exists $d tiles]} {return nes}
    return [dict get $d format]
}

proc gk::sprite::target {d} {
    if {[dict exists $d tiles]} {return [dict get $d target]}
    return [expr {[dict get $d format] eq "nes" ? "nes" : "c64"}]
}

proc gk::sprite::frames {d} {
    if {[dict exists $d tiles]} {
        set out {}
        foreach t [dict get $d tiles] {lappend out [dict get $t rows]}
        return $out
    }
    return [dict get $d frames]
}

proc gk::sprite::withFrames {d frames} {
    if {[dict exists $d tiles]} {
        set tiles {}
        set i 0
        set old [dict get $d tiles]
        foreach f $frames {
            if {$i < [llength $old]} {
                set t [lindex $old $i]
            } else {
                set t [dict create key [nextKey $tiles] name [nextName [concat $old $tiles]] solid 0]
                if {[chars $d]} {dict set t color 1}
            }
            dict set t rows $f
            lappend tiles $t
            incr i
        }
        dict set d tiles $tiles
        return $d
    }
    dict set d frames $frames
    return $d
}

# A key for a new tile: the first letter or digit that no tile has.
proc gk::sprite::nextKey {tiles} {
    set used {}
    foreach t $tiles {lappend used [dict get $t key]}
    foreach c [split ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 ""] {
        if {$c ni $used} {return $c}
    }
    error "no free tile key"
}

# A name for a new tile: the first tileN that no tile of the list has.
proc gk::sprite::nextName {tiles} {
    set used {}
    foreach t $tiles {lappend used [dict get $t name]}
    for {set n 1} {1} {incr n} {
        if {"tile$n" ni $used} {return tile$n}
    }
}

# A color number of a file: decimal, $NN, or 0xNN.
proc gk::sprite::num {v} {
    if {[string match {$*} $v]} {set v 0x[string range $v 1 end]}
    if {![string is integer -strict $v]} {error "bad color \"$v\""}
    return [expr {$v}]
}

# The four colors (#rrggbb) of the indexes 0 to 3. In a C64 character
# set, index 3 is the color of the tile FRAME.
proc gk::sprite::colors {d {frame 0}} {
    set target [target $d]
    if {[chars $d]} {
        set pal [gamekit::palette c64]
        set out {}
        foreach n [lrange [dict get $d palette] 0 2] {lappend out [lindex $pal [expr {[num $n] & 15}]]}
        while {[llength $out] < 3} {lappend out #000000}
        set t [lindex [dict get $d tiles] $frame]
        set c [expr {[dict exists $t color] ? [num [dict get $t color]] & 7 : 1}]
        lappend out [lindex $pal $c]
        return $out
    }
    if {$target eq "nes"} {
        set pal [gamekit::palette nes]
        set out {}
        foreach n [lrange [dict get $d palette] 0 3] {lappend out [lindex $pal [expr {[num $n] & 63}]]}
        while {[llength $out] < 4} {lappend out #000000}
        return $out
    }
    set pal [gamekit::palette c64]
    if {[dict exists $d tiles]} {
        set out {}
        foreach n [lrange [dict get $d palette] 0 3] {lappend out [lindex $pal [expr {[num $n] & 15}]]}
        while {[llength $out] < 4} {lappend out #000000}
        return $out
    }
    set c [dict get $d colors]
    set get {{k} {upvar c c; expr {[dict exists $c $k] ? [dict get $c $k] : 0}}}
    if {[dict get $d format] eq "c64hires"} {
        return [list [lindex $pal [apply $get bg]] [lindex $pal [apply $get sprite]] #000000 #000000]
    }
    # The index is the value of the bit pair: 1 is $D025, 2 the sprite
    # color, 3 is $D026.
    return [list [lindex $pal [apply $get bg]] [lindex $pal [apply $get mc1]] [lindex $pal [apply $get sprite]] [lindex $pal [apply $get mc2]]]
}

# The names of the four indexes for the editor and the selection.
proc gk::sprite::indexNames {d} {
    if {[chars $d]} {return {bg mc1 mc2 {color RAM}}}
    if {[dict exists $d tiles] || [dict get $d format] eq "nes"} {
        return {{0 (transparent)} 1 2 3}
    }
    if {[dict get $d format] eq "c64hires"} {return {bg sprite}}
    return {bg mc1 sprite mc2}
}

# The problems of an image set: the faults of the codec for each frame,
# and the colors out of the range of the target. Each is a line of text.
proc gk::sprite::check {d} {
    set out {}
    set fmt [codecFormat $d]
    set i 0
    foreach f [frames $d] {
        foreach fault [gamekit::sprite check $fmt $f] {
            lassign $fault r c msg
            lappend out "frame $i row $r col $c: $msg"
        }
        if {[dict exists $d tiles] && ![chars $d] && ([llength $f] != 8 || [string length [lindex $f 0]] != 8)} {
            lappend out "tile $i: a tile is 8 x 8"
        }
        incr i
    }
    if {[chars $d]} {
        if {[dict get $d target] ne "c64"} {lappend out "a character set is for the C64: target must be c64"}
        set pal [dict get $d palette]
        if {[llength $pal] != 3} {lappend out "the palette of a character set has [llength $pal] colors: it must have 3 (bg, mc1, mc2)"}
        foreach n $pal {
            if {[catch {num $n} v] || $v < 0 || $v > 15} {lappend out "color $n is not 0 to 15"}
        }
        set i 0
        foreach t [dict get $d tiles] {
            if {[dict exists $t color] && ([catch {num [dict get $t color]} v] || $v < 0 || $v > 7)} {
                lappend out "tile $i: the color RAM of a multicolor character is 0 to 7, because bit 3 turns on multicolor"
            }
            incr i
        }
        if {[llength [dict get $d tiles]] > 256} {lappend out "a character set has at most 256 characters"}
    } elseif {[target $d] eq "nes" || [dict exists $d tiles]} {
        set pal [dict get $d palette]
        if {[llength $pal] != 4} {lappend out "the palette has [llength $pal] colors: it must have 4"}
        set max [expr {[target $d] eq "nes" ? 63 : 15}]
        foreach n $pal {
            if {[catch {num $n} v] || $v < 0 || $v > $max} {lappend out "color $n is not 0 to $max"}
        }
    } else {
        dict for {k v} [dict get $d colors] {
            if {$k ni {bg mc1 mc2 sprite}} {lappend out "unknown color key $k"}
            if {![string is integer -strict $v] || $v < 0 || $v > 15} {lappend out "color $k $v is not 0 to 15"}
        }
    }
    if {[dict exists $d tiles]} {
        set keys {}
        foreach t [dict get $d tiles] {
            set k [dict get $t key]
            if {[string length $k] != 1 || $k eq "."} {lappend out "tile key \"$k\" must be one character other than ."}
            if {$k in $keys} {lappend out "tile key \"$k\" is used twice"}
            lappend keys $k
        }
    }
    return $out
}

proc gk::sprite::pixel {frame x y} {
    string index [lindex $frame $y] $x
}

proc gk::sprite::setPixel {frame x y idx} {
    set row [lindex $frame $y]
    if {$x < 0 || $x >= [string length $row] || $y < 0 || $y >= [llength $frame]} {return $frame}
    lset frame $y [string replace $row $x $x $idx]
    return $frame
}

# The rows of a rectangle of a frame, corners included.
proc gk::sprite::region {frame x0 y0 x1 y1} {
    set out {}
    for {set y $y0} {$y <= $y1} {incr y} {
        lappend out [string range [lindex $frame $y] $x0 $x1]
    }
    return $out
}

# The bytes of each frame, for the export of the targets.
proc gk::sprite::bytes {d} {
    set fmt [codecFormat $d]
    set out {}
    foreach f [frames $d] {append out [gamekit::sprite encode $fmt $f]}
    return $out
}

# A one-line text of a selection of the sprite editor.
proc gk::sprite::describeSel {sel} {
    lassign [dict get $sel rect] x0 y0 x1 y1
    set n [expr {($x1 - $x0 + 1) * ($y1 - $y0 + 1)}]
    set what [expr {[dict exists $sel tile] ? "tile [dict get $sel frame] '[dict get $sel tile]'" : "frame [dict get $sel frame]"}]
    if {$n == 1} {
        return "$what, pixel ($x0,$y0) = index [dict get $sel index]"
    }
    return "$what, pixels ($x0,$y0) to ($x1,$y1), $n pixels"
}
