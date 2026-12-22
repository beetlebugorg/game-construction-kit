# The dev tool of gamekit (`./dev`). It runs in the headless app of
# `gamekit --script`, with the files and `exec` of the host. Each
# command is a proc `dev::cmd::NAME` in a file of tools/dev/.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval dev {
    variable root [file normalize [file join [file dirname [info script]] ../..]]
    variable help {
        check   "check list | check run ?-changed REF? ?NAME ...?: the checks of tools/dev/check.tcl"
        eval    "eval prompts ?-real? ?-agent CMD? ?-j N? ?-keep? ?NAME ...?: the eval set of the prompt of Bit's agent"
        land    "land ?-dry? BRANCH | land -watch: rebase on origin/main, run the checks, push to main"
        run     "run ?-debug? ?ARGS ...?: build gamekit in ReleaseSafe (zig-out/release) and run it with ARGS"
        raycast "raycast ?way1 way2 way3?: the cycles of a frame of the 3 ways of docs/dev/research/c64-raycast.md (GAMEKIT_ZTCL)"
        release "release VERSION ?-build TARGETS?: the changelog, the version, the tag, and the programs"
        stall   "stall ?-budget MS? ?-minutes N? ?-log FILE? ?-close 1?: drive the window and list each stall of its event loop (tests/stall.tcl)"
        shots   "shots ?FOLDER?: the screenshots of the docs, light and dark, in docs/images/"
        voice   "voice ?-noise? ?-hold? ?-set held-out? ?-out FILE? ?NAME ...?: the speed and the accuracy of the voice of Bit on the made-up voices of tests/voice/ (macOS)"
        help    "help: this list"
    }
}

cd $::dev::root
set ::gk::project $::dev::root
foreach f {check.tcl eval.tcl land.tcl release.tcl voice.tcl} {source [file join $::dev::root tools/dev $f]}

proc dev::sh {args} {
    exec {*}$args 2>@1
}

proc dev::say {text} {
    # The lines of a land go to its log too (dev::land::watchOnce).
    if {[info exists ::dev::sayLog]} {append ::dev::sayLog $text\n}
    puts $text
    flush stdout
}

proc dev::cmd::help {args} {
    foreach {name text} $::dev::help {dev::say [format "  %-8s %s" $name $text]}
    return 0
}

proc dev::cmd::raycast {args} {
    uplevel #0 [list source [file join $::dev::root tools/research/raycast.tcl]]
    return [::research::run {*}$args]
}

# Builds and runs the window. ReleaseSafe is fast and keeps the safety
# checks; a Debug build is several times slower in the editors and the
# machines. -debug runs the Debug build of zig-out/.
proc dev::cmd::run {args} {
    set prefix zig-out/release
    set opt {-Doptimize=ReleaseSafe}
    if {[lindex $args 0] eq "-debug"} {
        set args [lrange $args 1 end]
        set prefix zig-out
        set opt {}
    }
    dev::say "zig build $opt -p $prefix"
    exec zig build {*}$opt -p $prefix >@stdout 2>@stderr
    exec [file join $::dev::root $prefix bin gamekit] {*}$args >@stdout 2>@stderr <@stdin
    return 0
}

# Runs tests/stall.tcl in its own gamekit, so its `exit` ends only that
# program.
proc dev::cmd::stall {args} {
    set exe [file join $::dev::root zig-out bin gamekit]
    if {[catch {exec $exe --script [file join $::dev::root tests stall.tcl] {*}$args >@stdout 2>@stderr}]} {return 1}
    return 0
}

proc dev::cmd::shots {args} {
    uplevel #0 [list source [file join $::dev::root tools/docs/shots.tcl]]
    return [::docs::shots {*}$args]
}

set cmd [lindex $argv 0]
if {$cmd eq "" } {set cmd help}
if {[llength [info commands ::dev::cmd::$cmd]] == 0} {
    puts stderr "dev: unknown command \"$cmd\""
    dev::cmd::help
    exit 2
}
if {[catch {dev::cmd::$cmd {*}[lrange $argv 1 end]} status]} {
    puts stderr "dev $cmd: $status"
    exit 1
}
exit [expr {[string is integer -strict $status] ? $status : 0}]
