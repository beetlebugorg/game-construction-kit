# The live machine of the Game tab: the loop of the frames, the keys of
# the pad, and the sound (gamekit::machine, src/game/api.zig).
#
# The loop runs every 4 ms on `after`. It counts the frames that the
# clock says are due since the start (`fps` of the machine) and runs
# them, at most 4 at a time: after a longer stop it starts the count
# again, so the game does not run fast to catch up. With the sound on,
# the fill of the sound output steers the count: one frame more when
# the output has less than half of its target, one less when it has
# more than twice the target. Then the last picture goes into the photo
# `gk_screen`, at 2 pixels for each pixel of the machine.
#
# The keys (on the screen, which takes the focus on a click): the arrow
# keys, X for A, Z for B, Return for Start, and Tab or the right Shift
# for Select.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::play {
    variable kind ""
    variable running 0
    variable start 0
    variable done 0
    variable timer ""
    variable bits 0
    variable sound 1
    variable scale 2
    variable keys {
        Up up Down down Left left Right right
        x a X a z b Z b Return start Tab select Shift_R select
    }
}

# Makes the screen widget in frame F: a label with the photo.
proc gk::play::build {f} {
    variable scale
    image create photo gk_screen -width [expr {256 * $scale}] -height [expr {240 * $scale}]
    gk_screen blank
    ttk::label $f.screen -image gk_screen -takefocus 1
    bind $f.screen <ButtonPress-1> {focus %W}
    # A key of the pad does not move the focus (Tab) or reach the window.
    bind $f.screen <KeyPress> {if {[gk::play::key %K 1]} break}
    bind $f.screen <KeyRelease> {if {[gk::play::key %K 0]} break}
    return $f.screen
}

# Sets a button of pad 1 from a key. Gives 1 for a key of the pad.
proc gk::play::key {sym down} {
    variable keys
    variable bits
    if {![dict exists $keys $sym]} {return 0}
    set bit [dict get {a 1 b 2 select 4 start 8 up 16 down 32 left 64 right 128} [dict get $keys $sym]]
    set bits [expr {$down ? $bits | $bit : $bits & ~$bit}]
    if {$::gk::play::kind ne ""} {gamekit::machine pad 1 $bits}
    return 1
}

# Loads BYTES in a machine of KIND and runs it. KIND is the list of the
# arguments of `gamekit::machine open`: the kind, then the ROMs of a C64.
proc gk::play::start {kind bytes} {
    variable running
    variable bits 0
    stop
    gamekit::machine open {*}$kind
    gamekit::machine load $bytes
    set ::gk::play::kind [lindex $kind 0]
    resume
}

proc gk::play::resume {} {
    variable running
    variable start
    variable done
    variable sound
    if {$::gk::play::kind eq ""} return
    set running 1
    set start [clock milliseconds]
    set done 0
    if {$sound && !$::gk::headless} {gamekit::machine sound on}
    tick
}

proc gk::play::pause {} {
    variable running
    variable timer
    set running 0
    after cancel $timer
    catch {gamekit::machine sound off}
}

proc gk::play::stop {} {
    variable kind
    pause
    if {$kind ne ""} {gamekit::machine close}
    set kind ""
}

proc gk::play::reset {} {
    if {$::gk::play::kind eq ""} return
    gamekit::machine reset
}

proc gk::play::soundChanged {} {
    variable sound
    variable running
    if {!$running} return
    if {$sound} {gamekit::machine sound on} else {gamekit::machine sound off}
}

proc gk::play::tick {} {
    variable running
    variable start
    variable done
    variable timer
    variable scale
    if {!$running} return
    set info [gamekit::machine info]
    set due [expr {int(([clock milliseconds] - $start) * [dict get $info fps] / 1000.0)}]
    set n [expr {$due - $done}]
    if {[dict get $info sound]} {
        set fill [dict get $info fill]
        set target [dict get $info target]
        if {$fill < $target / 2} {incr n} elseif {$fill > $target * 2 && $n > 0} {incr n -1}
    }
    if {$n > 4} {
        # A long stop: count again from now.
        set start [clock milliseconds]
        set done 0
        set n 1
    } else {
        incr done $n
    }
    if {$n > 0} {
        gamekit::machine run $n
        gamekit::machine show gk_screen $scale
    }
    set timer [after 4 gk::play::tick]
}

# Runs N frames with no clock, for the tests and for a screenshot.
proc gk::play::step {n} {
    variable scale
    gamekit::machine run $n
    gamekit::machine show gk_screen $scale
}
