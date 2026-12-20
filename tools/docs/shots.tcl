# The screenshots of the docs (`./dev shots ?FOLDER?`). Each picture is
# a run of `gamekit --headless` on a demo project in a new temp folder,
# with a click of the editor made by a script, and a snapshot of the
# window by `ztk::snapshot`. No window shows on the screen. The demo
# projects have made-up names, and the bubble of Bit shows a short
# made-up answer, so a picture has no real name, user name, or path.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval docs {
    # name demo the script after the start
    variable shots {
        firstrun c64 {
            gk::firstrun::start
            set gk::firstrun::step choose
        }
        sprites c64 {
            gk::app::openFile sprites/moth.sprite
            gk::sprited::selectRect 0 6 5 10
            docs::say "I made the left wing one row bigger, in both pictures of the moth."
        }
        levels c64 {
            gk::app::openFile levels/garden-1.level
            gk::leveled::selectCell 19 8
            docs::say "OK, making it longer! Now the platform goes over the gap."
        }
        things c64 {
            gk::app::openFile levels/garden-1.level
            gk::leveled::selectCell 9 10
            gk::thingsui::change speed more
            docs::say "OK, the beetle is faster now!"
        }
        group c64 {
            gk::app::openFile levels/garden-1.level
            gk::leveled::pick {2 4}
            docs::say "I picked the beetle and the moth. Faster?"
        }
        maze maze {
            gk::app::openFile levels/maze.level
            gk::view3d::walk 0.5
            gk::view3d::click 320 200
            docs::say "That's a stone wall. Want red bricks?"
        }
        sound c64 {
            gk::app::openFile sounds/zap.sound
            gk::sounded::selectParam cutoff
            docs::say "Here is a laser zap that falls fast. Press Play to hear it!"
        }
        music c64 {
            gk::tune::save music/happy.tune [gk::tune::make sid happy]
            gk::app::openFile music/happy.tune
            docs::say "Here is a happy song. Press Play to hear it!"
        }
        colors nes {
            gk::app::openFile levels/keep.level
            set lv [gk::level::load levels/keep.level]
            for {set x 0} {$x < 16} {incr x} {for {set y 0} {$y < 4} {incr y} {set lv [gk::level::setArea $lv $x $y 2]}}
            gk::level::save levels/keep.level $lv
            gk::leveled::open levels/keep.level
            gk::leveled::setClick 178 30
            docs::say "I made the top of the room green. Each square of 2 by 2 tiles has one color set."
        }
        rooms nes {
            gk::app::openFile levels/keep.level
            set lv [gk::level::load levels/keep.level]
            foreach o [dict get $lv objects] {
                if {[dict get $o kind] eq "item"} {gk::leveled::selectCell [dict get $o x] [dict get $o y]; break}
            }
            docs::say "I moved the key to the room below."
        }
        game nes {
            gk::app::show game
            gk::game::action play
            gk::play::pause
            gk::play::step 30
            gk::play::key Right 1
            gk::play::key Down 1
            gk::play::step 24
            docs::say "Your game is on! Use the arrow keys to walk."
        }
        tiles nes {
            gk::app::openFile sprites/knight.sprite
            gk::sprited::selectRect 4 0 11 4
            docs::say "I'm listening..." heard
        }
    }
}

# Bit says TEXT (kind say), or hears it (kind heard).
proc docs::say {text {kind say}} {
    if {![winfo exists .bar.bubble]} return
    after cancel $::gk::bit::fade
    gk::bit::say $text $kind
    after cancel $::gk::bit::fade
    gk::bit::mood [expr {$kind eq "heard" ? "listening" : "speaking"}]
}

proc docs::shots {{out docs/images}} {
    variable shots
    file mkdir $out
    set out [file normalize $out]
    set base [file join [pwd] .gamekit shots]
    foreach scheme {light dark} {
        foreach {name demo script} $shots {
            set dir [file join $base $name-$scheme]
            file delete -force $dir
            file mkdir $dir
            set png [file join $out $name-$scheme.png]
            set eval "namespace eval docs {}\n[list proc docs::say {text {kind say}} [info body ::docs::say]]\n$script\nafter 300\nupdate\ngk::app::shot . [list $png]\nexit 0"
            set cmd [list $::gk::exe --headless --demo $demo]
            if {$scheme eq "dark"} {lappend cmd --dark}
            lappend cmd --agent - --eval $eval $dir
            if {[catch {exec {*}$cmd 2>@1} msg]} {error "the shot $name-$scheme failed: $msg"}
            dev::say "wrote [file tail $png]"
        }
    }
    file delete -force $base
    return 0
}
