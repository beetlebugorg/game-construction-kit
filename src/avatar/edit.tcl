# The changes of Bit's look and voice that Bit makes itself, through the
# MCP tools `avatar`, `voice`, and `preview` (src/mcp/bridge.tcl), when a
# child asks ("Bit, give yourself a hat", "Bit, talk like a robot").
#
# A change of the look goes to a copy of the pack, then the check of
# gk::avatar::check: a change that breaks a rule is refused with the
# reason in plain words, and Bit stays as it was. A good change is saved
# in .gamekit/avatar/ of the project and shown at once. Each change is
# one step of the undo (gk::undo::register); `reset` goes back to the Bit
# that ships with gamekit.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::avatar::edit {}

proc gk::avatar::edit::own {} {
    return [gk::files::abs .gamekit/avatar]
}

# The look as text: the name, the size, the colors, the frames of each
# state, the mouth, and the blink. Grids have one letter a cell, "." for
# no color.
proc gk::avatar::edit::describe {} {
    set p [gk::bit::pack]
    set out "name: [dict get $p name]\nsize: [dict get $p size]\ncolors: [dict get $p colors]\n"
    dict for {s v} [dict get $p states] {
        append out "\nstate $s (fps [dict get $v fps]):\n"
        set i 0
        foreach g [dict get $v frames] {
            append out "frame $i:\n[join $g \n]\n"
            incr i
        }
    }
    append out "\nmouth: anchor [dict get $p mouth anchor], drawn in [dict get $p mouth on]\n"
    dict for {k g} [dict get $p mouth shapes] {append out "shape $k:\n[join $g \n]\n"}
    if {[dict exists $p blink]} {
        append out "\nblink: anchor [dict get $p blink anchor]\n[join [lindex [dict get $p blink frames] 0] \n]\n"
    }
    return $out
}

# Changes the look with the fields of dict A:
#
#   name     a new name
#   colors   {LETTER #rrggbb ...}: new or changed colors
#   paint    {x y ROWS}: ROWS over each frame of each state at x y
#            ("." keeps the cell), for a hat or a scarf
#   state, frame, rows   one frame of a state (frame "new" adds one)
#   shape, rows          one mouth shape
#   anchor   {x y}: the place of the mouth
#
# Gives the text of the result, or an error with the reason.
proc gk::avatar::edit::change {a} {
    set p [gk::bit::pack]
    if {[dict exists $a name]} {dict set p name [dict get $a name]}
    if {[dict exists $a colors]} {
        dict for {k v} [dict get $a colors] {
            if {[string length $k] != 1 || $k eq "." || ![regexp {^#[0-9a-fA-F]{6}$} $v]} {
                error "a color is one letter and a color like #ff8800"
            }
            set new [string tolower $v]
            if {[dict exists $p colors $k]} {
                set p [renameScheme $p [dict get $p colors $k] $new]
            }
            dict set p colors $k $new
        }
    }
    if {[dict exists $a paint]} {
        lassign [dict get $a paint] x y rows
        lassign [dict get $p size] w h
        if {$x < 0 || $y < 0 || $x + [string length [lindex $rows 0]] > $w || $y + [llength $rows] > $h} {
            error "the paint goes off the picture"
        }
        dict for {s v} [dict get $p states] {
            dict set p states $s frames [lmap g [dict get $v frames] {gk::bit::over $g $rows $x $y}]
        }
    }
    if {[dict exists $a state]} {
        set s [dict get $a state]
        if {![dict exists $p states $s]} {error "there is no state $s"}
        if {![dict exists $a frame] || ![dict exists $a rows]} {error "say which frame and the picture for it"}
        set frames [dict get $p states $s frames]
        set i [dict get $a frame]
        if {$i eq "new"} {
            lappend frames [dict get $a rows]
        } elseif {[string is integer -strict $i] && $i >= 0 && $i < [llength $frames]} {
            lset frames $i [dict get $a rows]
        } else {
            error "there is no frame $i of $s"
        }
        dict set p states $s frames $frames
    }
    if {[dict exists $a shape]} {dict set p mouth shapes [dict get $a shape] [dict get $a rows]}
    if {[dict exists $a anchor]} {dict set p mouth anchor [dict get $a anchor]}
    set problems [gk::avatar::check $p]
    if {[llength $problems]} {
        error "I can't do that: [join $problems {; }]. I kept my look."
    }
    gk::undo::checkpoint
    gk::avatar::save $p [own]
    gk::bit::reload
    gk::undo::checkpoint
    return "Bit's look: [dict get $p name]"
}

# The scheme keys are the hex colors of the grids (bit.tcl draw), so a
# change of color FROM to TO moves each key FROM of the schemes to TO.
proc gk::avatar::edit::renameScheme {p from to} {
    if {![dict exists $p schemes]} {return $p}
    dict for {name m} [dict get $p schemes] {
        set out {}
        dict for {key val} $m {
            if {[string tolower $key] eq $from} {set key $to}
            dict set out $key $val
        }
        dict set p schemes $name $out
    }
    return $p
}

# Removes the look of folder own: avatar.json and its PNG files. Other
# files stay, and the folder goes only when it is empty.
proc gk::avatar::edit::clear {} {
    set dir [own]
    if {![file isdirectory $dir]} return
    file delete [file join $dir avatar.json]
    foreach f [glob -nocomplain -directory $dir *.png] {file delete $f}
    catch {file delete $dir}
}

# Back to the Bit that ships with gamekit.
proc gk::avatar::edit::reset {} {
    gk::undo::checkpoint
    clear
    gk::bit::reload
    gk::undo::checkpoint
    return "Bit's look: back to normal"
}

# The look for the undo: the pack as a dict, or "" for the Bit that
# ships with gamekit.
proc gk::avatar::edit::text {} {
    if {![file exists [file join [own] avatar.json]]} {return ""}
    return [gk::bit::pack]
}

proc gk::avatar::edit::restore {p} {
    if {$p eq ""} {
        clear
    } else {
        gk::avatar::save $p [own]
    }
    gk::bit::reload
}

gk::undo::register avatar gk::avatar::edit::text gk::avatar::edit::restore
gk::undo::register voice gk::voice::bit::text gk::voice::bit::restore
