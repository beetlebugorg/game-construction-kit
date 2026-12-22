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

# The NES game of Lantern Keep (game.tcl after build/nes-lib.tcl, with
# ztcl::nes) in the NES machine: the right key walks the knight, whose x
# is byte 3 of sprite 0 in the shadow OAM ($0203), and the picture
# changes. The Game tab action play builds the file.
test machine-nes-game {
    if {"nes" ni [gamekit::machine kinds] || ![gk::nes::available]} {
        set r skipped
    } else {
        gk::test::in [gk::test::project nes] {
            set text [gk::game::run play]
            gk::play::pause
            gk::play::step 30
            set x0 [gamekit::machine peek 0x203]
            set c0 [dict get [gamekit::machine info] checksum]
            gk::play::key Right 1
            gk::play::step 20
            gk::play::key Right 0
            gk::play::step 2
            set x1 [gamekit::machine peek 0x203]
            set c1 [dict get [gamekit::machine info] checksum]
            gk::play::stop
            set r [list [string match "Playing build/lantern-keep.nes*" $text] $x0 [expr {$x1 - $x0 >= 15}] [expr {$c0 != $c1}]]
        }
    }
    set r
} [expr {"nes" in [gamekit::machine kinds] && [gk::nes::available] ? {1 24 1 1} : "skipped"}]

# The MCP tool `game` in the window: press and peek on the fake machine.
test tool-game-press {
    gk::play::start fake [binary format c 50]
    gk::play::pause
    set parts [gk::tools::game {action press buttons {right} frames 10}]
    set peek [gk::tools::game {action peek address 0}]
    gk::play::stop
    list [lindex $parts 0 1] [lindex $parts 1 0] [lindex $peek 0 1]
} {{held {right} for 10 frames} image {$0000 = 70}}

# The C64 machine (VICE x64sc) with the ROMs of an installed VICE (none
# ship with gamekit): without them the tests give "skipped".
# A BASIC program is a .prg file of tokenized lines (`c64prg`).
proc gk::test::c64prg {lines} {
    set body ""
    set addr 0x0801
    foreach {num text} $lines {
        set line [binary format s $num]$text[binary format c 0]
        set next [expr {$addr + 2 + [string length $line]}]
        append body [binary format s $next]$line
        set addr $next
    }
    return [binary format s 0x0801]$body[binary format s 0]
}

proc gk::test::c64open {} {
    gamekit::machine open c64 {*}[gk::c64::roms [gk::c64::romdir]]
}

set ::gk::test::c64 [expr {"c64" in [gamekit::machine kinds] && [gk::c64::romdir] ne ""}]

# The boot screen: "****" of the title on the second row of the screen
# RAM ($0400), and a picture of 384 x 272 pixels.
test machine-c64-boot {
    if {!$::gk::test::c64} {
        set r skipped
    } else {
        gk::test::c64open
        gamekit::machine run 150
        set r [list [gamekit::machine peek [expr {0x400 + 44}]] [dict get [gamekit::machine info] width] [dict get [gamekit::machine info] height]]
        gamekit::machine close
    }
    set r
} [expr {$::gk::test::c64 ? {42 384 272} : "skipped"}]

# A program loads and runs: 10 POKE 49152,42
test machine-c64-prg {
    if {!$::gk::test::c64} {
        set r skipped
    } else {
        gk::test::c64open
        gamekit::machine load [gk::test::c64prg [list 10 "\x9749152,42"]]
        gamekit::machine run 300
        set r [gamekit::machine peek 49152]
        gamekit::machine close
    }
    set r
} [expr {$::gk::test::c64 ? 42 : "skipped"}]

# The pad is the joystick of port 2 ($DC00): 10 POKE 49152,PEEK(56320):GOTO 10
test machine-c64-joystick {
    if {!$::gk::test::c64} {
        set r skipped
    } else {
        gk::test::c64open
        gamekit::machine load [gk::test::c64prg [list 10 "\x9749152,\xc2(56320):\x8910"]]
        gamekit::machine run 300
        set idle [gamekit::machine peek 49152]
        gamekit::machine pad 1 {right a}
        gamekit::machine run 5
        set pressed [gamekit::machine peek 49152]
        gamekit::machine close
        set r [list $idle $pressed]
    }
    set r
} [expr {$::gk::test::c64 ? {127 103} : "skipped"}]

# A machine that opens again after a game held right starts with the
# joystick at rest: the reset dropped the latch of the old value.
test machine-c64-joystick-reset {
    if {!$::gk::test::c64} {
        set r skipped
    } else {
        set prg [gk::test::c64prg [list 10 "\x9749152,\xc2(56320):\x8910"]]
        gk::test::c64open
        gamekit::machine load $prg
        gamekit::machine run 300
        gamekit::machine pad 1 right
        gamekit::machine run 5
        gamekit::machine close
        gamekit::machine pad 1 {}
        gk::test::c64open
        gamekit::machine load $prg
        gamekit::machine run 300
        set r [gamekit::machine peek 49152]
        gamekit::machine close
    }
    set r
} [expr {$::gk::test::c64 ? 127 : "skipped"}]

test machine-c64-bad-rom {
    if {"c64" ni [gamekit::machine kinds]} {
        set r skipped
    } else {
        set roms [gk::c64::roms [gk::c64::romdir]]
        catch {gamekit::machine open c64 [lindex $roms 2] [lindex $roms 1] [lindex $roms 2]} m
        set r $m
    }
    set r
} [expr {"c64" in [gamekit::machine kinds] ? {the ROMs of the C64 must be 8192, 8192, and 4096 bytes} : "skipped"}]

# The Pause button pauses the game, and its second press goes on with
# the same machine.
test play-pause-goes-on {
    gk::play::start fake [binary format c 10]
    set a [gk::game::pause]
    set la [$::gk::game::w.play.pause cget -text]
    gk::play::step 3
    set b [gk::game::pause]
    set lb [$::gk::game::w.play.pause cget -text]
    set k $::gk::play::kind
    gk::play::stop
    list $a $la $b $lb $k
} {0 {Go on} 1 Pause fake}

# A key held while the screen loses the focus lets go of its button.
test play-focus-out-release {
    gk::play::start fake [binary format c 10]
    gk::play::pause
    gk::play::key Right 1
    set held $::gk::play::bits
    set screen $::gk::game::w.body.screen
    set bound [bind $screen <FocusOut>]
    uplevel #0 $bound
    set r [list $held $::gk::play::bits $bound]
    gk::play::stop
    set r
} {128 0 gk::play::release}

# A machine that fails in the loop stops the loop and says so in the tab.
test play-tick-error {
    gk::play::start fake [binary format c 10]
    gk::play::pause
    gamekit::machine close
    set ::gk::play::running 1
    set ::gk::play::start [expr {[clock milliseconds] - 100}]
    set ::gk::play::done 0
    gk::play::tick
    set r [list $::gk::play::running [string match "The machine stopped*" $::gk::game::last]]
    set ::gk::play::kind ""
    set r
} {0 1}

# A project name with no letter or digit of a-z or 0-9 builds game.prg
# and game.nes, not a hidden file.
test build-file-stem {
    gk::test::in [gk::test::project nes] {
        set t [gk::files::read project.gk]
        gk::files::write project.gk [string map {"Lantern Keep" "\u6708\u306e\u57ce"} $t]
        list [gk::c64::prgName] [gk::nes::romName]
    }
} {build/game.prg build/game.nes}

test machine-open-bad-kind-keeps-machine {
    gamekit::machine open fake
    catch {gamekit::machine open bogus} m
    set r [catch {gamekit::machine run 1}]
    gamekit::machine close
    list $m $r
} {{bad machine "bogus": must be fake, nes, or c64} 0}

# A resume of a running machine starts no tick chain: 50 resumes leave
# the timers of the one loop.
test play-resume-once {
    gk::play::start fake [binary format c 10]
    set n0 [llength [after info]]
    for {set i 0} {$i < 50} {incr i} {gk::play::resume}
    set n1 [llength [after info]]
    gk::play::stop
    expr {$n1 - $n0}
} 0

# A host program runs in a job: its output and its error output come
# back together, and a program that fails is an error with its output.
test job-run-output {
    set ok [gk::job::run [list sh -c {echo one; echo two 1>&2}]]
    set bad [catch {gk::job::run [list sh -c {echo bad; exit 2}]} m]
    list $ok $bad $m
} {{one
two} 1 bad}

# The event loop runs while a job waits for its program.
test job-window-live {
    set ::gk::test::ticks 0
    after 10 {incr ::gk::test::ticks}
    gk::job::run [list sh -c {sleep 0.3; echo ok}]
    set ::gk::test::ticks
} 1

# A second job while one runs is an error, and the first one goes on.
test job-busy {
    set ::gk::job::busy 1
    set m [catch {gk::job::run [list true]} msg]
    set ::gk::job::busy 0
    list $m $msg
} {1 {another build or run of the game is still going: wait for it to end}}

# Build of a project with no game script says so in plain words.
test game-missing-script {
    gk::test::in [gk::test::project c64] {
        file delete [gk::files::abs game.tcl]
        gk::game::run build
    }
} {The project has no game.tcl. Put the game script in the project folder.}

# The output pane shows the text of the last action and is read-only.
test game-output-read-only {
    set out $::gk::game::w.out
    set r [$out cget -state]
    gk::game::show "first"
    gk::game::show "second"
    $out insert end typed
    lappend r [$out cget -state] [$out get 1.0 end-1c]
} {disabled disabled second}

# The help of the keys names each key of the pad.
test game-key-help-complete {
    set text [$::gk::game::w.body.keys cget -text]
    set missing {}
    foreach sym [dict keys $gk::play::keys] {
        set name [dict getdef {Up arrows Down arrows Left arrows Right arrows Shift_R {right Shift}} $sym $sym]
        if {![string match -nocase "*$name*" $text]} {lappend missing $sym}
    }
    set missing
} {}
