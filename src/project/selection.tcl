# The selection: the part of an asset that the person pointed at last.
#
# Each editor calls `gk::sel::put` with a dict that names the editor,
# the file, and the part: for a level the dict of `gk::level::hit`, for
# a sprite the frame and the rectangle with its pixels, for a sound the
# plot, the phase, and the parameter. `put` adds a number that counts
# up, a line of text from the model of the editor, and writes both to
# `.gamekit/selection.txt`, so the agent program can read it as a file
# too. `clear` writes "nothing is selected" there, and so does the start
# of the window. The MCP tool `selection` gives the same text and dict.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::sel {
    variable current {}
    variable count 0
    variable listeners {}
}

proc gk::sel::describe {d} {
    if {![dict size $d]} {return "nothing is selected"}
    set file [expr {[dict exists $d file] ? [dict get $d file] : ""}]
    switch [dict get $d editor] {
        level {set text [gk::level::describe $d]}
        sprite {set text [gk::sprite::describeSel $d]}
        sound {set text [gk::sound::describe $d]}
        tune {set text [gk::tune::describe $d]}
        default {set text [dict get $d editor]}
    }
    return "$file: $text"
}

proc gk::sel::put {d} {
    variable current
    variable count
    variable listeners
    incr count
    dict set d n $count
    ::set current $d
    ::set text [describe $d]
    save
    foreach cmd $listeners {catch {{*}$cmd $d $text}}
    return $text
}

# Writes the selection to .gamekit/selection.txt.
proc gk::sel::save {} {
    variable current
    if {[catch {gk::files::write .gamekit/selection.txt "[describe $current]\n\n[dictText $current]"} err]} {
        gk::log "cannot write .gamekit/selection.txt: $err"
    }
}

proc gk::sel::clear {} {
    variable current
    ::set current {}
    save
    variable listeners
    foreach cmd $listeners {catch {{*}$cmd {} [describe {}]}}
}

proc gk::sel::get {} {
    variable current
    return $current
}

proc gk::sel::onchange {cmd} {
    variable listeners
    lappend listeners $cmd
}

# The dict as text, one key on each line.
proc gk::sel::dictText {d} {
    ::set out {}
    dict for {k v} $d {append out "[list $k] [list $v]\n"}
    return $out
}
