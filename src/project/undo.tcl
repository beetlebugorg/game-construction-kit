# Undo for the big "oops" button and the word "undo": a stack of the
# text of each file of the project (the assets, game.tcl, project.gk).
#
# A checkpoint keeps the folder of the project and the text of each
# file, and `oops` skips the steps of another folder. The voice takes
# one before each request to the agent, and gk::files::write takes one
# before a write when the last one is more than a second old, so a
# stroke of the pen is one step. `oops` writes back the newest
# checkpoint that differs from the files now (and removes the files that
# it did not have), then drops it. The editors reload from the watch of the files.
#
# Parts that are not text files of the project (Bit's look and voice)
# join with `register NAME GET SET`: the state keeps the result of GET as
# the key @NAME, and `oops` calls SET with it.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::undo {
    variable stack {}
    variable last 0
    variable restoring 0
    variable max 50
    variable extras {}
}

proc gk::undo::register {name get set} {
    variable extras
    dict set extras $name [list $get $set]
}

proc gk::undo::state {} {
    set d {}
    foreach rel [gk::files::all] {
        catch {dict set d $rel [gk::files::read $rel]}
    }
    variable extras
    dict for {name gs} $extras {
        catch {dict set d @$name [uplevel #0 [lindex $gs 0]]}
    }
    return $d
}

proc gk::undo::checkpoint {} {
    variable stack
    variable last
    variable max
    set last [clock milliseconds]
    # Each step names its project folder: an undo never writes the files
    # of one project into another.
    set s [list $::gk::project [state]]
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
        lassign [lindex $stack end] dir s
        set stack [lrange $stack 0 end-1]
        if {$dir ne $::gk::project || $s eq $now} continue
        set n 0
        set restoring 1
        try {
            dict for {rel text} $s {
                if {![dict exists $now $rel] || [dict get $now $rel] ne $text} {
                    if {[string index $rel 0] eq "@"} {
                        variable extras
                        uplevel #0 [list {*}[lindex [dict get $extras [string range $rel 1 end]] 1] $text]
                        incr n
                        continue
                    }
                    gk::files::write $rel $text
                    # The next poll reports the file, also when its size
                    # and second of change are the same as before ("nes"
                    # back to "c64").
                    catch {dict unset ::gk::files::stamps $rel}
                    incr n
                }
            }
            foreach rel [dict keys $now] {
                if {![dict exists $s $rel] && [string index $rel 0] ne "@"} {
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
