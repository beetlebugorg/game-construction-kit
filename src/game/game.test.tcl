# Tests of the machine of the Game tab: the fake machine, the NES
# machine with the preview ROM of the NES demo, and the keys of the pad.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

test machine-fake {
    gamekit::machine open fake
    gamekit::machine load [binary format c 100]
    gamekit::machine pad 1 {right}
    gamekit::machine run 5
    set x [gamekit::machine peek 0]
    gamekit::machine close
    set x
} 110

test machine-no-open {
    gamekit::machine close
    catch {gamekit::machine run 1} m
    set m
} {no machine: use gamekit::machine open}

test machine-bad-button {
    gamekit::machine open fake
    catch {gamekit::machine pad 1 {jump}} m
    gamekit::machine close
    set m
} {bad button "jump": must be a, b, select, start, up, down, left, or right}

test machine-show-photo {
    gamekit::machine open fake
    gamekit::machine run 1
    image create photo gk_test_screen
    gamekit::machine show gk_test_screen 2
    set r [list [image width gk_test_screen] [image height gk_test_screen]]
    image delete gk_test_screen
    gamekit::machine close
    set r
} {512 480}

# The NES demo: the preview ROM shows the level, and the right key moves
# the knight: x is at $10 of the RAM of the program.
test machine-nes-preview {
    if {"nes" ni [gamekit::machine kinds]} {
        set r skipped
    } else {
        gk::test::in $::gk::test::nesdir {
            set text [gk::nes::export]
            set rel [lindex [split $text :] 0]
            gk::play::start nes [gk::files::readBytes $rel]
            gk::play::pause
            gk::play::step 10
            set x0 [gamekit::machine peek 0x10]
            set c0 [dict get [gamekit::machine info] checksum]
            gk::play::key Right 1
            gk::play::step 20
            gk::play::key Right 0
            set x1 [gamekit::machine peek 0x10]
            set c1 [dict get [gamekit::machine info] checksum]
            gk::play::stop
            set r [list [expr {$x1 - $x0 >= 18}] [expr {$c0 != $c1}]]
        }
    }
    set r
} [expr {"nes" in [gamekit::machine kinds] ? {1 1} : "skipped"}]

# The MCP tool `game` in the window: press and peek on the fake machine.
test tool-game-press {
    gk::play::start fake [binary format c 50]
    gk::play::pause
    set parts [gk::tools::game {action press buttons {right} frames 10}]
    set peek [gk::tools::game {action peek address 0}]
    gk::play::stop
    list [lindex $parts 0 1] [lindex $parts 1 0] [lindex $peek 0 1]
} {{held {right} for 10 frames} image {$0000 = 70}}
