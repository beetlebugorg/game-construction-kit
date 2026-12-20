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
        raycast "raycast ?way1 way2 way3?: the cycles of a frame of the 3 ways of docs/dev/research/c64-raycast.md (GAMEKIT_ZTCL)"
        release "release VERSION ?-build TARGETS?: the changelog, the version, the tag, and the programs"
        shots   "shots ?FOLDER?: the screenshots of the docs, light and dark, in docs/images/"
        help    "help: this list"
    }
}

cd $::dev::root
set ::gk::project $::dev::root
foreach f {check.tcl eval.tcl land.tcl release.tcl} {source [file join $::dev::root tools/dev $f]}

proc dev::sh {args} {
    exec {*}$args 2>@1
}

proc dev::say {text} {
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
