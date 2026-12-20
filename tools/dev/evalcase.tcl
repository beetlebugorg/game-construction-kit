# One case of `./dev eval prompts`, in a headless gamekit window with
# the agent: it sets up the case (the tab, the selection, the detail
# level), gives the words to Bit as the voice does, waits for the end of
# the turn, and writes the tools that the agent called and the answer
# of Bit to a file, as a Tcl dict. `::evalcase::files` names the file of
# the case and the file of the result.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval evalcase {
    variable tools {}
    variable answer ""
    variable old $::gk::agent::listener
}

proc evalcase::listen {kind text} {
    variable tools
    variable answer
    variable old
    if {$old ne ""} {uplevel #0 [list {*}$old $kind $text]}
    switch $kind {
        tool {lappend tools [string map {mcp__gamekit__ ""} $text]}
        done - error {
            set answer $text
            finish $kind
        }
    }
}

# Writes the result and ends the program. The --eval script runs before
# the event loop of the window, so the case waits for the agent with
# events, not with vwait.
proc evalcase::finish {state} {
    variable tools
    variable answer
    variable t0
    after cancel $::evalcase::timeout
    set out [dict create state $state tools $tools answer $answer ms [expr {[clock milliseconds] - $t0}]]
    set ch [open [lindex $::evalcase::files 1] w]
    puts $ch $out
    close $ch
    gk::agent::stop
    exit 0
}

proc evalcase::run {} {
    variable t0
    lassign $::evalcase::files in
    set ch [open $in r]
    set c [read $ch]
    close $ch
    # No sound from the speakers: the caption is enough.
    gk::voice::setting mute 1
    if {[dict exists $c detail]} {gk::voice::setting detail [dict get $c detail]}
    if {[dict exists $c select]} {
        set s [dict get $c select]
        switch [lindex $s 0] {
            level {gk::tools::select [list path [lindex $s 1] x [lindex $s 2] y [lindex $s 3]]}
            objects {
                gk::app::openFile [lindex $s 1]
                gk::tools::level [list path [lindex $s 1] action select args [list which [lrange $s 2 end]]]
            }
        }
    }
    if {[dict exists $c tab]} {gk::app::show [dict get $c tab]}
    set ::gk::agent::listener evalcase::listen
    set ::gk::agent::changed {}
    set t0 [clock milliseconds]
    set ::evalcase::timeout [after 240000 {evalcase::finish timeout}]
    gk::talk::request [dict get $c say]
}

set ::evalcase::timeout ""
if {[catch evalcase::run m]} {
    set ::evalcase::answer "the case failed: $m"
    set ::evalcase::t0 [clock milliseconds]
    evalcase::finish error
}
