# The host programs of the Game tab: the compile of a game, and its run
# in a simulator of ztcl. The program runs in a pipe with its error
# output sent to the same pipe (2>@1). The pipe is non-blocking, and a
# readable event reads its output as it comes. gk::job::run waits for
# the end of the program in vwait, so the event loop of the window runs
# meanwhile: the window redraws and takes clicks while the compile goes.
#
# The output of the program is its standard output and its error output
# together. A program that ends with a code other than 0 is an error whose
# message is that output, as `exec` gives it. One job runs at a time: a
# second call while a job runs is an error.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::job {
    variable busy 0
    variable out ""
    variable done 0
    variable status ""
}

# Runs the program WORDS (the program and its arguments) and gives its
# output. Errors when the program fails, with the output as the message.
proc gk::job::run {words} {
    variable busy
    variable out
    variable done
    variable status
    if {$busy} {error "another build or run of the game is still going: wait for it to end"}
    set busy 1
    set out ""
    set status ""
    set done 0
    try {
        set ch [open [list | {*}$words 2>@1] r]
        fconfigure $ch -blocking 0
        fileevent $ch readable [list gk::job::readable $ch]
        while {!$done} {vwait ::gk::job::done}
    } finally {
        set busy 0
    }
    set text [string trimright $out \n]
    if {$status ne ""} {
        error [expr {$text ne "" ? $text : $status}]
    }
    return $text
}

# The readable event of the pipe CH: reads what the program wrote. At the
# end it waits for the program (the pipe is blocking for the close, so the
# close gives the exit code) and sets the end of the job.
proc gk::job::readable {ch} {
    variable out
    variable done
    variable status
    append out [read $ch]
    if {![eof $ch]} return
    fileevent $ch readable {}
    fconfigure $ch -blocking 1
    set status ""
    if {[catch {close $ch} err]} {set status $err}
    set done 1
}
