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

namespace eval gk::avatar::edit {
    variable fields {name colors paint state frame rows shape anchor}
    # The mouth shapes of docs/avatars.md.
    variable shapes {rest open A E O U MBP FV L}
}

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

# Checks the form of the fields A of a change: an error with the reason
# in plain words for text that is no dict or list, a name that is no
# field, and a field with a part missing.
proc gk::avatar::edit::checkFields {a} {
    variable fields
    variable shapes
    if {[catch {dict size $a} n] || !$n} {error "fields is a dict like: name Bit colors {A #ff8800}"}
    foreach k [dict keys $a] {
        if {$k ni $fields} {error "I don't know the field \"$k\" of my look: the fields are [join $fields {, }]"}
    }
    if {[dict exists $a name] && [string trim [dict get $a name]] eq ""} {error "I need a name"}
    if {[dict exists $a colors] && ([catch {dict size [dict get $a colors]} n] || !$n)} {
        error "colors is a dict of a letter and a color, like: A #ff8800"
    }
    if {[dict exists $a rows]} {
        if {[catch {llength [dict get $a rows]}]} {error "rows is a list of rows of color letters"}
        if {![dict exists $a state] && ![dict exists $a shape]} {error "rows needs a state and a frame, or a shape"}
    }
    if {[dict exists $a paint]} {
        set paint [dict get $a paint]
        if {[catch {llength $paint} n] || $n != 3 || ![whole [lrange $paint 0 1]]
            || [catch {llength [lindex $paint 2]} n] || !$n} {
            error "paint is x, y, and a list of rows, like: 5 0 {AAAA AAAA}"
        }
    }
    if {[dict exists $a anchor]} {
        set anchor [dict get $a anchor]
        if {[catch {llength $anchor} n] || $n != 2 || ![whole $anchor]} {error "the anchor is x and y of my mouth, like: 6 10"}
    }
    if {[dict exists $a shape]} {
        # A pack may have more shapes than the list.
        if {[dict get $a shape] ni $shapes && ![dict exists [gk::bit::pack] mouth shapes [dict get $a shape]]} {error "there is no mouth shape \"[dict get $a shape]\": the shapes are [join $shapes {, }]"}
        if {![dict exists $a rows]} {error "say the rows of the mouth shape [dict get $a shape]"}
    }
}

# Whether each item of LIST is a whole number.
proc gk::avatar::edit::whole {list} {
    foreach v $list {if {![string is integer -strict $v]} {return 0}}
    return 1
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
    checkFields $a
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
        set wide [tcl::mathfunc::max {*}[lmap row $rows {string length $row}]]
        if {$x < 0 || $y < 0 || $x + $wide > $w || $y + [llength $rows] > $h} {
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
    if {[dict exists $a colors]} {set p [makeRoom $p [dict keys [dict get $a colors]]]}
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

# Pack P with 16 colors at most, when that is possible: the first colors
# that no cell uses go away. The colors of KEEP stay.
proc gk::avatar::edit::makeRoom {p keep} {
    set extra [expr {[dict size [dict get $p colors]] - 16}]
    if {$extra <= 0} {return $p}
    set cells [join [dict get $p mouth shapes] ""]
    dict for {s v} [dict get $p states] {append cells [join [dict get $v frames] ""]}
    if {[dict exists $p blink]} {append cells [join [dict get $p blink frames] ""]}
    foreach k [dict keys [dict get $p colors]] {
        if {$extra > 0 && $k ni $keep && [string first $k $cells] < 0} {
            dict unset p colors $k
            incr extra -1
        }
    }
    return $p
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
