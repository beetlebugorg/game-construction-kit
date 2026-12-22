# The script tests of gamekit. `zig build test` runs this file with
# `gamekit --script tests/run.tcl` in the folder of the repository; the
# headless app has the commands of gamekit and the window scripts. The
# tests of each area are next to its code: src/AREA/AREA.test.tcl, and
# src/target/TARGET/TARGET.test.tcl.
#
# The harness makes a demo C64 project in a new temp folder, starts the
# window in it, and sources each src/*/*.test.tcl. `test NAME BODY
# EXPECTED` compares the result of BODY with EXPECTED; `testMatch` uses
# string match. An argument limits the run to the files whose name has
# it. The exit status is 1 when a test fails.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::test {
    variable pass 0
    variable fail 0
    variable dirs {}
}

proc gk::test::tempdir {} {
    variable dirs
    set base [expr {[info exists ::env(TMPDIR)] ? $::env(TMPDIR) : "/tmp"}]
    set n 0
    while {[file exists [set d [file join $base gamekit-test-[pid]-$n]]]} {incr n}
    file mkdir $d
    lappend dirs $d
    return [file normalize $d]
}

# A new project folder with the demo of `target`; gives the folder.
proc gk::test::project {target} {
    set d [tempdir]
    set old $::gk::project
    set ::gk::project $d
    gk::sample::make $target
    set ::gk::project $old
    return $d
}

# Runs BODY with ::gk::project set to DIR.
proc gk::test::in {dir body} {
    set old $::gk::project
    set ::gk::project $dir
    try {uplevel 1 $body} finally {set ::gk::project $old}
}

# Runs the event loop until COND is true at the global level, or MS
# passed. Gives 1 when COND came true.
proc gk::test::until {cond {ms 5000}} {
    set end [expr {[clock milliseconds] + $ms}]
    while {![uplevel #0 [list expr $cond]]} {
        if {[clock milliseconds] > $end} {return 0}
        after 5 {set ::gk::test::tick 1}
        vwait ::gk::test::tick
    }
    return 1
}

# A fake STT backend in place of ztcl::speech for one body.
proc gk::test::fakeStt {body} {
    rename ::gk::voice::stt::speech::available ::gk::test::sttAvail
    rename ::gk::voice::stt::speech::start ::gk::test::sttStart
    rename ::gk::voice::stt::speech::stop ::gk::test::sttStop
    proc ::gk::voice::stt::speech::available {} {return ""}
    proc ::gk::voice::stt::speech::start {cmd} {set ::gk::test::sttCmd $cmd}
    proc ::gk::voice::stt::speech::stop {} {
        if {$::gk::test::sttCmd ne ""} {
            set c $::gk::test::sttCmd
            set ::gk::test::sttCmd ""
            {*}$c final $::gk::test::sttText
        }
    }
    try {uplevel 1 $body} finally {
        foreach p {available start stop} {
            rename ::gk::voice::stt::speech::$p {}
        }
        rename ::gk::test::sttAvail ::gk::voice::stt::speech::available
        rename ::gk::test::sttStart ::gk::voice::stt::speech::start
        rename ::gk::test::sttStop ::gk::voice::stt::speech::stop
    }
}
set ::gk::test::sttCmd ""
set ::gk::test::sttText ""

proc test {name body expected} {
    if {[catch {uplevel 1 $body} result opts]} {
        set result "ERROR: $result\n$::errorInfo"
    }
    if {$result eq $expected} {
        incr gk::test::pass
    } else {
        incr gk::test::fail
        puts stderr "FAIL $name\n  expected: $expected\n  got:      $result"
    }
}

proc testMatch {name body pattern} {
    if {[catch {uplevel 1 $body} result opts]} {
        set result "ERROR: $result\n$::errorInfo"
    }
    if {[string match $pattern $result]} {
        incr gk::test::pass
    } else {
        incr gk::test::fail
        puts stderr "FAIL $name\n  pattern: $pattern\n  got:     $result"
    }
}

set gk::test::root [file normalize [file dirname [info script]]]
set ::gk::project [gk::test::tempdir]
set ::gk::exe [expr {$::gk::exe eq "" ? "gamekit" : $::gk::exe}]
gk::app::start c64
# A second project with the NES demo, for the tests of the models.
set gk::test::nesdir [gk::test::project nes]

foreach f [concat [lsort [glob -directory [file dirname $gk::test::root] src/*/*.test.tcl src/target/*/*.test.tcl]] [lsort [glob -directory $gk::test::root dev/*.test.tcl]]] {
    if {[llength $argv] && ![string match *[lindex $argv 0]* [file tail $f]]} continue
    if {[catch {source $f} err]} {
        incr gk::test::fail
        puts stderr "FAIL [file tail $f]: $err\n$::errorInfo"
    }
}

foreach d $gk::test::dirs {catch {file delete -force $d}}
puts "$gk::test::pass passed, $gk::test::fail failed"
exit [expr {$gk::test::fail ? 1 : 0}]
