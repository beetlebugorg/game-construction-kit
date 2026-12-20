# Undo for the big "oops" button and the word "undo": a stack of the
# text of each file of the project (the assets, game.tcl, project.gk).
#
# A checkpoint keeps the text of each file. The voice takes one before
# each request to the agent, and gk::files::write takes one before a
# write when the last one is more than a second old, so a stroke of the
# pen is one step. `oops` writes back the newest checkpoint that differs
# from the files now (and removes the files that it did not have), then
# drops it. The editors reload from the watch of the files.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::undo {
    variable stack {}
    variable last 0
    variable restoring 0
    variable max 50
}

proc gk::undo::state {} {
    set d {}
    foreach rel [gk::files::all] {
        catch {dict set d $rel [gk::files::read $rel]}
    }
    return $d
}

proc gk::undo::checkpoint {} {
    variable stack
    variable last
    variable max
    set last [clock milliseconds]
    set s [state]
    if {[llength $stack] && [lindex $stack end] eq $s} return
    lappend stack $s
    if {[llength $stack] > $max} {set stack [lrange $stack end-[expr {$max - 1}] end]}
}

# Before a write of an editor: one checkpoint for each second of edits.
proc gk::undo::before {} {
    variable last
    variable restoring
    if {$restoring} return
    if {[clock milliseconds] - $last > 1000} checkpoint
    set last [clock milliseconds]
}

# Goes back one step. Gives the count of the files that changed, 0 when
# there is nothing to undo.
proc gk::undo::oops {} {
    variable stack
    variable restoring
    set now [state]
    while {[llength $stack]} {
        set s [lindex $stack end]
        set stack [lrange $stack 0 end-1]
        if {$s eq $now} continue
        set n 0
        set restoring 1
        try {
            dict for {rel text} $s {
                if {![dict exists $now $rel] || [dict get $now $rel] ne $text} {
                    gk::files::write $rel $text
                    incr n
                }
            }
            foreach rel [dict keys $now] {
                if {![dict exists $s $rel]} {
                    file delete [gk::files::abs $rel]
                    incr n
                }
            }
        } finally {
            set restoring 0
        }
        return $n
    }
    return 0
}
