# The avatar pack of Bit (docs/avatars.md): a folder with avatar.json
# and PNG files, one for each frame, mouth shape, and blink frame, at
# one pixel a cell.
#
# In memory a pack is a dict:
#
#   name     the name of the look
#   size     {w h} in cells
#   colors   {LETTER #rrggbb ...}: the colors of the grids
#   states   {STATE {fps N frames {GRID ...}} ...}
#   mouth    {anchor {x y} on {STATE ...} shapes {SHAPE GRID ...}}
#   blink    {anchor {x y} frames {GRID ...}} (or no key)
#   schemes  {light {#from #to ...} dark {...}}: the colors that change
#            on a scheme
#   lights   {STATE #rrggbb ...}: optional, the color of the light of
#            each state, for the check of the contrast
#
# A GRID is a list of rows, one letter a cell, with "." for no color, as
# the sprite format has. `load` reads the PNGs with photo images, and
# `save` writes them, so this file needs Tk; `check` and the grids need
# none.
#
# The rules of `check`, which a change keeps: the six states, each with
# a frame; the shapes rest and open of the mouth, with the anchor inside
# the face; a size from 16 to 32; 16 colors at most; only the files that
# avatar.json names, PNG or JSON, 1 MB in all.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

package require ztcl::json

namespace eval gk::avatar {
    variable states {idle listening thinking speaking sorry download}
    variable shapes {rest open A E O U MBP FV L}
    variable letters abcdefghijklmnop
    variable maxBytes 1048576
}

# The shape to draw for SHAPE in pack P: the shape itself, else the
# nearest one (docs/avatars.md).
proc gk::avatar::mouth {p shape} {
    set have [dict get $p mouth shapes]
    if {[dict exists $have $shape]} {return [dict get $have $shape]}
    if {$shape in {A E O U L} && [dict exists $have open]} {return [dict get $have open]}
    return [dict get $have rest]
}

# The problems of pack P, in plain words; an empty list for a good pack.
proc gk::avatar::check {p} {
    variable states
    set out {}
    foreach k {name size colors states mouth} {
        if {![dict exists $p $k]} {lappend out "the look has no $k"}
    }
    if {[llength $out]} {return $out}
    lassign [dict get $p size] w h
    if {![string is integer -strict $w] || ![string is integer -strict $h] || $w < 16 || $h < 16 || $w > 32 || $h > 32} {
        lappend out "the size must be from 16 to 32 cells"
        return $out
    }
    if {[dict size [dict get $p colors]] > 16} {lappend out "a look has 16 colors at most"}
    foreach s $states {
        if {![dict exists $p states $s frames] || ![llength [dict get $p states $s frames]]} {
            lappend out "I need a picture for $s"
            continue
        }
        foreach g [dict get $p states $s frames] {
            lappend out {*}[checkGrid $p $g $w $h "a picture of $s"]
        }
    }
    foreach shape {rest open} {
        if {![dict exists $p mouth shapes $shape]} {lappend out "I need my mouth to talk: the shape $shape is missing"}
    }
    if {![dict exists $p mouth anchor]} {
        lappend out "I need my mouth to talk: it has no place on the face"
    } else {
        lassign [dict get $p mouth anchor] ax ay
        dict for {shape g} [dict get $p mouth shapes] {
            if {![regexp {^[a-zA-Z0-9_-]+$} $shape]} {
                lappend out "the mouth shape \"$shape\" has a name that is not a plain file name"
            }
            set mw [string length [lindex $g 0]]
            set mh [llength $g]
            if {!$mw || !$mh} {
                lappend out "I need my mouth to talk: the shape $shape is empty"
                continue
            }
            if {$ax < 0 || $ay < 0 || $ax + $mw > $w || $ay + $mh > $h} {
                lappend out "I need my mouth to talk: the shape $shape goes off the face"
            }
            lappend out {*}[checkGrid $p $g $mw $mh "the mouth $shape"]
        }
    }
    return $out
}

proc gk::avatar::checkGrid {p g w h what} {
    if {![llength $g] || [string length [lindex $g 0]] == 0} {return [list "$what is empty"]}
    if {[llength $g] != $h} {return [list "$what has [llength $g] rows, not $h"]}
    set colors [dict get $p colors]
    foreach row $g {
        if {[string length $row] != $w} {return [list "$what has a row of [string length $row] cells, not $w"]}
        foreach ch [split $row ""] {
            if {$ch ne "." && ![dict exists $colors $ch]} {return [list "$what has a color \"$ch\" that the look does not have"]}
        }
    }
    return {}
}

# A grid of a photo image: a letter for each color (a new color gets the
# first free letter of COLORS, a dict that the caller keeps), "." for an
# empty pixel.
proc gk::avatar::fromPhoto {img colorsVar} {
    variable letters
    upvar 1 $colorsVar colors
    set rows {}
    for {set y 0} {$y < [image height $img]} {incr y} {
        set row ""
        for {set x 0} {$x < [image width $img]} {incr x} {
            if {[$img transparency get $x $y]} {
                append row .
                continue
            }
            set hex [format #%02x%02x%02x {*}[$img get $x $y]]
            set ch ""
            dict for {k v} $colors {if {$v eq $hex} {set ch $k; break}}
            if {$ch eq ""} {
                if {[dict size $colors] >= 16} {error "a look has 16 colors at most"}
                foreach ch [split $letters ""] {if {![dict exists $colors $ch]} break}
                dict set colors $ch $hex
            }
            append row $ch
        }
        lappend rows $row
    }
    return $rows
}

# Writes GRID as a PNG file at PATH.
proc gk::avatar::toPng {p g path} {
    set h [llength $g]
    set w [string length [lindex $g 0]]
    set img [image create photo -width $w -height $h]
    try {
        set colors [dict get $p colors]
        for {set y 0} {$y < $h} {incr y} {
            set row [lindex $g $y]
            for {set x 0} {$x < $w} {incr x} {
                set ch [string index $row $x]
                if {$ch eq "."} {
                    $img transparency set $x $y 1
                } else {
                    $img put [dict get $colors $ch] -to $x $y
                }
            }
        }
        $img write $path -format png
    } finally {
        image delete $img
    }
}

# The names of the files that avatar.json D names.
proc gk::avatar::files {d} {
    set out {}
    dict for {s v} [dict get $d states] {lappend out {*}[dict get $v frames]}
    dict for {k v} [dict get $d mouth shapes] {lappend out $v}
    if {[dict exists $d blink frames]} {lappend out {*}[dict get $d blink frames]}
    return $out
}

# Reads the pack of folder DIR. An error in plain words for a bad pack.
proc gk::avatar::load {dir} {
    variable maxBytes
    set jf [file join $dir avatar.json]
    if {![file exists $jf]} {error "the look has no avatar.json"}
    set f [open $jf r]
    set d [ztcl::json parse [read $f]]
    close $f
    set total [file size $jf]
    foreach name [files $d] {
        if {![regexp {^[a-zA-Z0-9_-]+\.png$} $name]} {error "the file name \"$name\" is not a plain PNG name"}
        set path [file join $dir $name]
        if {![file exists $path]} {error "the look has no file $name"}
        incr total [file size $path]
    }
    if {$total > $maxBytes} {error "the look is bigger than 1 MB"}
    # The colors of avatar.json keep their letters. When they leave no
    # room for the colors of PNGs that another program changed, the PNGs
    # alone give the colors.
    set named [namedColors $d]
    if {![dict size $named] || [catch {grids $dir $d $named} p]} {set p [grids $dir $d {}]}
    set problems [check $p]
    if {[llength $problems]} {error [join $problems "; "]}
    return $p
}

# The colors of avatar.json D: {LETTER #rrggbb ...}, with no bad entry.
proc gk::avatar::namedColors {d} {
    set out {}
    if {![dict exists $d colors]} {return $out}
    dict for {k v} [dict get $d colors] {
        if {[string length $k] == 1 && $k ne "." && [regexp {^#[0-9a-fA-F]{6}$} $v]} {
            dict set out $k [string tolower $v]
        }
    }
    return $out
}

# The pack of avatar.json D in folder DIR, with the grids of its PNGs.
# COLORS are the colors that have a letter before the first PNG.
proc gk::avatar::grids {dir d colors} {
    set p [dict create name [dict get $d name] size [dict get $d size] schemes {}]
    if {[dict exists $d schemes]} {dict set p schemes [dict get $d schemes]}
    if {[dict exists $d lights]} {dict set p lights [dict get $d lights]}
    set read {{name} {
        upvar 1 dir dir colors colors
        set img [image create photo -file [file join $dir $name] -format png]
        try {return [gk::avatar::fromPhoto $img colors]} finally {image delete $img}
    }}
    dict for {s v} [dict get $d states] {
        dict set p states $s fps [dict get $v fps]
        dict set p states $s frames [lmap n [dict get $v frames] {apply $read $n}]
    }
    dict set p mouth anchor [dict get $d mouth anchor]
    dict set p mouth on [expr {[dict exists $d mouth on] ? [dict get $d mouth on] : {idle listening thinking speaking download}}]
    dict for {k v} [dict get $d mouth shapes] {dict set p mouth shapes $k [apply $read $v]}
    if {[dict exists $d blink]} {
        dict set p blink anchor [dict get $d blink anchor]
        dict set p blink frames [lmap n [dict get $d blink frames] {apply $read $n}]
    }
    dict set p colors $colors
    return $p
}

# Writes pack P to folder DIR, after the check: avatar.json and the PNGs.
# The old PNGs of DIR go away; other files (a license note) stay.
proc gk::avatar::save {p dir} {
    set problems [check $p]
    if {[llength $problems]} {error [join $problems "; "]}
    file mkdir $dir
    foreach f [glob -nocomplain -directory $dir *.png] {file delete $f}
    set J ztcl::json
    set states {}
    dict for {s v} [dict get $p states] {
        set names {}
        set i 0
        foreach g [dict get $v frames] {
            set name $s-$i.png
            toPng $p $g [file join $dir $name]
            lappend names [$J string $name]
            incr i
        }
        lappend states $s [$J object fps [$J number [dict get $v fps]] frames [$J array {*}$names]]
    }
    set shapes {}
    dict for {k g} [dict get $p mouth shapes] {
        toPng $p $g [file join $dir mouth-$k.png]
        lappend shapes $k [$J string mouth-$k.png]
    }
    lassign [dict get $p mouth anchor] ax ay
    set mouth [$J object anchor [$J array [$J number $ax] [$J number $ay]] \
        on [$J array {*}[lmap s [dict get $p mouth on] {$J string $s}]] shapes [$J object {*}$shapes]]
    set fields [list name [$J string [dict get $p name]] \
        size [$J array {*}[lmap n [dict get $p size] {$J number $n}]] \
        colors [$J object {*}[concat {*}[lmap {k v} [dict get $p colors] {list $k [$J string $v]}]]] states [$J object {*}$states] mouth $mouth]
    if {[dict exists $p blink]} {
        set names {}
        set i 0
        foreach g [dict get $p blink frames] {
            toPng $p $g [file join $dir blink-$i.png]
            lappend names [$J string blink-$i.png]
            incr i
        }
        lassign [dict get $p blink anchor] bx by
        lappend fields blink [$J object anchor [$J array [$J number $bx] [$J number $by]] frames [$J array {*}$names]]
    }
    set schemes {}
    dict for {k m} [dict get $p schemes] {
        lappend schemes $k [$J object {*}[concat {*}[lmap {a b} $m {list $a [$J string $b]}]]]
    }
    lappend fields schemes [$J object {*}$schemes]
    if {[dict exists $p lights]} {
        lappend fields lights [$J object {*}[concat {*}[lmap {a b} [dict get $p lights] {list $a [$J string $b]}]]]
    }
    set f [open [file join $dir avatar.json] w]
    puts $f [$J pretty [$J object {*}$fields]]
    close $f
}

# The folder of Bit's look: the look of the project (.gamekit/avatar/)
# when it has one, else the look that ships with gamekit.
proc gk::avatar::dir {} {
    set own [gk::files::abs .gamekit/avatar]
    if {[file exists [file join $own avatar.json]]} {return $own}
    return [gk::files::asset bit]
}
