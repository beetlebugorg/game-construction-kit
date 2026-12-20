# The screenshots of the docs (`./dev shots ?FOLDER?`). Each picture is
# a run of `gamekit --headless` on a demo project in a new temp folder,
# with a click of the editor made by a script, and a snapshot of the
# window by `ztk::snapshot`. No window shows on the screen. The demo
# projects have made-up names, and the terminal pane shows a short
# made-up exchange, so a picture has no real name, user name, or path.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval docs {
    # name demo the script after the start
    variable shots {
        sprites c64 {
            gk::app::openFile sprites/moth.sprite
            gk::sprited::selectRect 0 6 5 10
            docs::say "> the left wing in this box needs one more row" \
                "The selection: sprites/moth.sprite, frame 0," \
                "pixels (0,6) to (5,10)." \
                "Added a row of mc1 pixels under the wing," \
                "in both frames. The check finds no problems."
        }
        levels c64 {
            gk::app::openFile levels/garden-1.level
            gk::leveled::selectCell 19 8
            docs::say "> make this platform two tiles longer" \
                "The selection: platform #3 at (18,8), 3x1," \
                "moves up-down." \
                "Changed w 3 to w 5 in levels/garden-1.level." \
                "The screenshot shows it over the gap."
        }
        sound c64 {
            gk::app::openFile sounds/zap.sound
            gk::sounded::selectParam cutoff
            docs::say "> a laser zap that falls fast" \
                "Wrote sounds/zap.sound: a saw wave from" \
                "2200 Hz to 120 Hz in 180 ms, through a low" \
                "pass filter at 1400 with resonance 9."
        }
        rooms nes {
            gk::app::openFile levels/keep.level
            set lv [gk::level::load levels/keep.level]
            foreach o [dict get $lv objects] {
                if {[dict get $o kind] eq "item"} {gk::leveled::selectCell [dict get $o x] [dict get $o y]; break}
            }
            docs::say "> move this key to the room below" \
                "The selection: item #3, the key at (20,3)," \
                "in room 1,0." \
                "Moved it to (20,15) in room 1,1."
        }
        game nes {
            gk::app::show game
            gk::game::action play
            gk::play::pause
            gk::play::step 30
            gk::play::key Right 1
            gk::play::key Down 1
            gk::play::step 24
            docs::say "> let me walk around the keep" \
                "Press Play in the Game tab: the NES machine" \
                "runs the preview of build/lantern-keep.nes."
        }
        tiles nes {
            gk::app::openFile sprites/knight.sprite
            gk::sprited::selectRect 4 0 11 4
            docs::say "> the helmet should shine" \
                "The selection: sprites/knight.sprite, frame 0," \
                "pixels (4,0) to (11,4)."
        }
    }
}

proc docs::say {args} {
    if {![winfo exists .pw.left.term]} return
    foreach line $args {.pw.left.term write "$line\r\n"}
    .pw.left.term write "\r\n"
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
            set eval "namespace eval docs {}\n[list proc docs::say args [info body ::docs::say]]\n$script\nafter 300\nupdate\ngk::app::shot . [list $png]\nexit 0"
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
