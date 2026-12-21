# The stall budget of the window: `gamekit --script tests/stall.tcl
# [-budget MS] [-minutes N] [-log FILE]` drives the main flows of the
# window in a demo project and finds each time that the event loop did
# not run for more than the budget (100 ms by default).
#
# Each callback of `after` and of `fileevent` runs in a wrapper that
# times it, and each step of the drive is timed too, so a stall names
# the command that blocked. A heartbeat of `after 10` measures the gaps
# of the loop itself. The flows: open each tab, paint a sprite, paint a
# level, play a sound, edit a tune, build the C64 game and play it (when
# the ROMs are there), play the NES demo, and send Bit a message with
# the fake agent of tests/fake-agent.tcl.
#
# With -minutes N the flows repeat for N minutes, and the tool writes the
# memory of the process (`ztcl::meter` or `ps`) after each round: the
# test fails when the memory keeps growing over the second half.
#
# The exit status is 1 when a stall is over the budget or the memory
# grows.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval stall {
    variable budget 100
    variable minutes 0
    variable log ""
    variable doing "start"
    variable stalls {}
    variable worst {}
    variable last 0
    variable beats 0
    variable close 0
}

foreach {k v} $argv {
    switch -- $k {
        -budget {set stall::budget $v}
        -minutes {set stall::minutes $v}
        -log {set stall::log $v}
        -close {set stall::close $v}
        default {puts stderr "usage: gamekit --script tests/stall.tcl ?-budget MS? ?-minutes N? ?-log FILE? ?-close 1?"; exit 2}
    }
}

proc stall::note {what ms} {
    variable budget
    variable stalls
    variable worst
    if {$ms > $budget} {lappend stalls [list $ms $what]}
    if {![dict exists $worst $what] || [dict get $worst $what] < $ms} {dict set worst $what $ms}
}

# The callbacks of after and fileevent run in `stall::timed`.
rename ::after stall::after0
rename ::fileevent stall::fileevent0
proc stall::timed {label script} {
    set t [clock microseconds]
    set code [catch {uplevel #0 $script} r opts]
    set ms [expr {([clock microseconds] - $t) / 1000}]
    # The name of the callback: its first two words.
    note "$label [string range [join [lrange $script 0 1]] 0 60]" $ms
    return -options $opts $r
}
proc ::after {args} {
    set a0 [lindex $args 0]
    if {[string is integer -strict $a0] && [llength $args] > 1} {
        return [stall::after0 $a0 [list stall::timed after [concat {*}[lrange $args 1 end]]]]
    }
    if {$a0 eq "idle" && [llength $args] > 1} {
        return [stall::after0 idle [list stall::timed idle [concat {*}[lrange $args 1 end]]]]
    }
    return [stall::after0 {*}$args]
}
proc ::fileevent {ch dir args} {
    if {[llength $args] == 1 && [lindex $args 0] ne ""} {
        return [stall::fileevent0 $ch $dir [list stall::timed fileevent [lindex $args 0]]]
    }
    return [stall::fileevent0 $ch $dir {*}$args]
}

# The heartbeat: a gap of the loop with no callback over the budget is a
# stall of the step that runs.
proc stall::beat {} {
    variable last
    variable doing
    variable beats
    set now [clock milliseconds]
    if {$last} {
        set gap [expr {$now - $last - 10}]
        if {$gap > 0} {note "loop during $doing" $gap}
    }
    set last $now
    incr beats
    stall::after0 10 stall::beat
}

# Runs one step of the drive and times it.
proc stall::step {name script} {
    variable doing $name
    variable last
    set t [clock microseconds]
    if {[catch {uplevel #0 $script} r]} {puts "  $name: error: [string range $r 0 160]"}
    note "step $name" [expr {([clock microseconds] - $t) / 1000}]
    set last [clock milliseconds]
}

# Runs the event loop for MS milliseconds.
proc stall::wait {ms} {
    variable last
    set last [clock milliseconds]
    stall::after0 $ms {set ::stall::waited 1}
    vwait ::stall::waited
}

proc stall::until {cond ms} {
    set end [expr {[clock milliseconds] + $ms}]
    while {![uplevel #0 [list expr $cond]]} {
        if {[clock milliseconds] > $end} {return 0}
        wait 20
    }
    return 1
}

# A click and a drag on canvas C from x0 y0 to x1 y1.
proc stall::drag {c x0 y0 x1 y1} {
    event generate $c <ButtonPress-1> -x $x0 -y $y0 -button 1
    for {set i 1} {$i <= 8} {incr i} {
        set x [expr {$x0 + ($x1 - $x0) * $i / 8}]
        set y [expr {$y0 + ($y1 - $y0) * $i / 8}]
        event generate $c <B1-Motion> -x $x -y $y -state 256
        update
    }
    event generate $c <ButtonRelease-1> -x $x1 -y $y1 -button 1
}

proc stall::memory {} {
    if {![catch {exec ps -o rss= -p [pid]} rss]} {return [expr {[string trim $rss] / 1024}]}
    return 0
}

proc stall::round {n} {
    step "tabs" {foreach t {sprites levels sound music game} {gk::app::show $t; update}}
    wait 200
    step "sprite paint" {
        gk::app::show sprites
        update
        stall::drag .main.tabs.sprites.main.body.c 40 40 120 90
    }
    wait 600
    step "level paint" {
        gk::app::show levels
        update
        set gk::leveled::tool paint
        stall::drag .main.tabs.levels.main.view.c 30 30 200 60
    }
    wait 600
    step "sound play" {gk::app::show sound; update; gk::sounded::play}
    wait 300
    step "music edit" {
        gk::app::show music
        update
        event generate .main.tabs.music.main.view.c <ButtonPress-1> -x 80 -y 40 -button 1
        event generate .main.tabs.music.main.view.c <ButtonRelease-1> -x 80 -y 40 -button 1
    }
    wait 300
    step "game build" {gk::app::show game; update; gk::game::action build}
    wait 300
    if {[gk::c64::romdir] ne ""} {
        step "game play c64" {gk::game::action play}
        wait 3000
        step "game stop" gk::play::stop
    }
    if {"nes" in [gamekit::machine kinds]} {
        step "game play nes" {
            set old $::gk::project
            set ::gk::project $::stall::nesdir
            try {
                set rel [lindex [split [gk::nes::export] :] 0]
                set bytes [gk::files::readBytes $rel]
            } finally {
                set ::gk::project $old
            }
            gk::play::start nes $bytes
        }
        wait 3000
        step "game stop" gk::play::stop
    }
    step "oops" gk::talk::oops
    wait 300
    step "tabs again" {foreach t {levels sprites game music sound sprites levels} {gk::app::show $t; update}}
    step "bit message" {gk::talk::request "make the cat jump higher"}
    stall::until {![gk::agent::busy]} 20000
    wait 300
}

# No sound on the speakers: the audio output gets the bytes and plays
# no sound.
if {[llength [info commands ::ztcl::audio]]} {rename ::ztcl::audio {}}
proc ::ztcl::audio {args} {return ""}

set base [expr {[info exists ::env(TMPDIR)] ? $::env(TMPDIR) : "/tmp"}]
set ::gk::project [file normalize [file join $base gamekit-stall-[pid]]]
file mkdir $::gk::project
set root [file dirname [file dirname [file normalize [info script]]]]
set ::gk::exe [expr {$::gk::exe eq "" ? "gamekit" : $::gk::exe}]
set ::gk::agent [list $::gk::exe --script [file join $root tests fake-agent.tcl]]
set stall::nesdir $::gk::project-nes
file mkdir $stall::nesdir
set ::gk::project $stall::nesdir
gk::sample::make nes
set ::gk::project [string range $stall::nesdir 0 end-4]
stall::step "start" {gk::app::start c64}
# GAMEKIT_C64_ROMS: the folder of the ROMs of the C64, for the play.
if {[info exists ::env(GAMEKIT_C64_ROMS)]} {
    dict set gk::voice::settings c64roms $::env(GAMEKIT_C64_ROMS)
}
# The window polls the files, as outside of the headless mode.
after 400 gk::files::watch
stall::beat
stall::wait 500

set rounds 0
set mem {}
set end [expr {[clock milliseconds] + int($stall::minutes * 60000)}]
while 1 {
    incr rounds
    stall::round $rounds
    lappend mem [stall::memory]
    if {$stall::log ne ""} {
        set ch [open $stall::log a]
        puts $ch "round $rounds [clock milliseconds] rss_mb [lindex $mem end]"
        close $ch
    }
    if {[clock milliseconds] >= $end} break
}
gk::agent::stop
catch {gk::play::stop}

set fail 0
puts "rounds $rounds, heartbeats $stall::beats, budget $stall::budget ms"
puts "worst times (ms):"
foreach {what ms} [lsort -stride 2 -index 1 -integer -decreasing $stall::worst] {
    if {$ms < 20} break
    puts [format "  %6d  %s" $ms $what]
}
foreach s [lsort -index 0 -integer -decreasing $stall::stalls] {
    lassign $s ms what
    # The start of the window is no stall of the loop.
    if {$what eq "step start"} continue
    puts [format "STALL %6d ms  %s" $ms $what]
    set fail 1
}
# The memory: the mean of the last quarter of the rounds may be at most
# 10% over the mean of the second quarter.
if {$rounds >= 8} {
    set q [expr {$rounds / 4}]
    set a [expr {[tcl::mathop::+ {*}[lrange $mem $q [expr {2 * $q - 1}]]] / double($q)}]
    set b [expr {[tcl::mathop::+ {*}[lrange $mem end-[expr {$q - 1}] end]] / double($q)}]
    puts [format "memory: %.0f MB then %.0f MB" $a $b]
    if {$b > $a * 1.1 + 8} {
        puts "MEMORY GROWS: $mem"
        set fail 1
    }
} else {
    puts "memory (MB): $mem"
}
file delete -force $::gk::project $stall::nesdir
# -close 1: close the window in place of `exit`, so the program frees
# its memory and a Debug build reports each leak.
if {$stall::close} {
    after 100 {destroy .}
    return
}
exit $fail
