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
# `gk_screen`, at 1 to 3 pixels for each pixel of the machine, as the
# room of the tab permits (`fit`).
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
    # The room of the picture in the Game tab: width and height.
    variable room {512 480}
    variable keys {
        Up up Down down Left left Right right
        x a X a z b Z b Return start Tab select Shift_R select
    }
}

# Sets the scale of the picture so it fits W by H pixels: from 1 to 3,
# in steps of a quarter. A small screen gets a small picture.
proc gk::play::fit {w h} {
    variable scale
    variable room [list $w $h]
    lassign {256 240} pw ph
    if {$::gk::play::kind ne ""} {
        set info [gamekit::machine info]
        if {[dict get $info width] > 0} {
            set pw [dict get $info width]
            set ph [dict get $info height]
        }
    }
    set s [expr {min(3.0, max(1.0, floor(4.0 * min($w / double($pw), $h / double($ph))) / 4.0))}]
    if {$s == $scale} return
    set scale $s
    gk_screen configure -width [expr {int($pw * $s)}] -height [expr {int($ph * $s)}]
    if {$::gk::play::kind ne ""} {gamekit::machine show gk_screen $scale}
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
    # A key held while the focus leaves never gets its release: let go of
    # each button.
    bind $f.screen <FocusOut> gk::play::release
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

# Lets go of each button of pad 1.
proc gk::play::release {} {
    variable bits 0
    if {$::gk::play::kind ne ""} {gamekit::machine pad 1 0}
}

# Pauses a running machine, or goes on with a paused one. Gives 1 when
# the machine runs after the call.
proc gk::play::toggle {} {
    variable running
    if {$::gk::play::kind eq ""} {return 0}
    if {$running} {pause} else {resume}
    return $running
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
    # The picture of this machine may have another size.
    set ::gk::play::scale 0
    fit {*}$::gk::play::room
    resume
}

# Goes on with a paused machine. A machine that runs already has its tick
# chain, so a second call changes nothing: each call starts one chain.
proc gk::play::resume {} {
    variable running
    variable start
    variable done
    variable sound
    if {$::gk::play::kind eq ""} return
    if {$running} return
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

# One turn of the loop (frames), then the next turn at the next frame. A
# machine that fails stops the loop, and the Game tab says so.
proc gk::play::tick {} {
    variable running
    variable timer
    if {!$running} return
    if {[catch frames err]} {
        set running 0
        catch {gamekit::machine sound off}
        catch {gk::game::show "The machine stopped: $err"}
        gk::log "play: $err"
        return
    }
    if {![string is integer -strict $err]} {set err 4}
    set timer [after $err gk::play::tick]
}

proc gk::play::frames {} {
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
    if {$n > 4 || $n < 0} {
        # A long stop, or a clock that went back: count again from now.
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
    # The next turn is due at the next frame, so the turns leave the rest
    # of each frame to the window. A turn every 4 ms kept the loop busy
    # when a frame took longer than that, and an `update` then never
    # ended. Gives the milliseconds to the next frame.
    set due [expr {$start + ($done + 1) * 1000.0 / [dict get $info fps]}]
    return [expr {max(2, int(ceil($due - [clock milliseconds])))}]
}

# Runs N frames with no clock, for the tests and for a screenshot.
proc gk::play::step {n} {
    variable scale
    gamekit::machine run $n
    gamekit::machine show gk_screen $scale
}
