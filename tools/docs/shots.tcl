# The screenshots of the docs (`./dev shots ?FOLDER?`). Each picture is
# a run of `gamekit --headless` on a demo project in a new temp folder,
# with a click of the editor made by a script, and a snapshot of the
# window by `ztk::snapshot`. No window shows on the screen. Each window
# is 1280 x 800 at a zoom of 2, so a picture has 2 device pixels for
# each pixel of the window: crisp on a screen of 2x. A script can set
# `docs::crop` to a widget, for a picture of that part only, or to ""
# when it writes its own file: the picture of the states of Bit, the
# social preview, and the short film of "make this longer" (a GIF of
# frames of the window, `gamekit::gif`). The demo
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
            docs::say "OK, making it longer!"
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
        bit c64 {
            docs::bitStates
        }
        social c64 {
            docs::social
        }
        longer c64 {
            docs::longer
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

# The pictures of one scheme only: the light one.
namespace eval docs {variable lightOnly {social longer}}

# Bit in each state, side by side with a word under each, in a new
# toplevel at the zoom of the window.
proc docs::bitStates {} {
    set ::docs::crop .states
    toplevel .states -background [gk::theme::color bg]
    wm attributes .states -zoom 2
    ttk::frame .states.f -padding 20
    pack .states.f -fill both -expand 1
    set i 0
    foreach {state word} {idle Waiting listening Listening thinking Thinking speaking Talking sorry Sorry} {
        gk::bit::mood $state
        if {$state eq "speaking"} {gk::bit::mouth A}
        if {$state eq "listening"} {gk::bit::bars}
        update
        set img [image create photo -data [ztk::snapshot .bar.bit] -format png]
        ttk::label .states.f.s$i -image $img -text $word -compound top -font [gk::theme::font title] -anchor center
        grid .states.f.s$i -row 0 -column $i -padx 16
        incr i
    }
}

# The social preview of the repository: 1280 x 640, Bit and the name
# at the left, the level editor at the right.
proc docs::social {} {
    set ::docs::crop .social
    toplevel .social
    wm attributes .social -zoom 1
    wm geometry .social 1280x640
    set bg [gk::theme::color bg]
    canvas .social.c -width 1280 -height 640 -highlightthickness 0 -background $bg
    pack .social.c -fill both -expand 1
    set hero [image create photo -file [file join $::docs::out levels-light.png] -format png]
    set small [image create photo]
    $small copy $hero -subsample 3
    .social.c create rectangle 408 60 1266 598 -fill #000000 -outline ""
    .social.c create image 400 52 -image $small -anchor nw
    gk::bit::mood idle
    update
    set bit [image create photo -data [ztk::snapshot .bar.bit] -format png]
    .social.c create image 40 52 -image $bit -anchor nw
    .social.c create text 40 330 -text "Game\nConstruction\nKit" -anchor nw -font {{Press Start 2P} 20} -fill [gk::theme::color text]
    .social.c create text 40 500 -text "Make C64 and NES\ngames by talking\nto Bit." -anchor nw -font {{Press Start 2P} 11} -fill [gk::theme::color text]
}

# The short film: a click on the platform, "make this longer", and the
# platform grows. Frames of the whole window at a zoom of 1.
proc docs::longer {} {
    set ::docs::crop ""
    wm attributes . -zoom 1
    wm geometry . 1280x800
    gk::app::openFile levels/garden-1.level
    update
    set frames {}
    set shot {{n} {upvar 1 frames frames; update; after 50; update; set png [binary decode base64 [ztk::snapshot .]]; for {set i 0} {$i < $n} {incr i} {lappend frames $png}}}
    apply $shot 3
    gk::leveled::selectCell 19 8
    apply $shot 3
    docs::say "make this longer" heard
    apply $shot 3
    gk::bit::mood thinking
    gk::bit::say "OK, making it longer!"
    apply $shot 2
    set d [gk::level::load levels/garden-1.level]
    foreach w {4 5 6} {
        set objs [lmap o [dict get $d objects] {if {[dict get $o id] == 3} {dict set o w $w}; set o}]
        dict set d objects $objs
        gk::level::save levels/garden-1.level $d
        gk::leveled::open levels/garden-1.level
        gk::leveled::selectCell 19 8
        apply $shot 1
    }
    docs::say "Done! Now the platform goes over the gap."
    apply $shot 6
    set f [open [file join $::docs::out longer.gif] wb]
    puts -nonewline $f [gamekit::gif 50 $frames]
    close $f
}

proc docs::shots {{out docs/images}} {
    variable shots
    file mkdir $out
    set out [file normalize $out]
    set base [file join [pwd] .gamekit shots]
    variable lightOnly
    foreach scheme {light dark} {
        foreach {name demo script} $shots {
            if {$scheme eq "dark" && $name in $lightOnly} continue
            set dir [file join $base $name-$scheme]
            file delete -force $dir
            file mkdir $dir
            set png [file join $out $name-$scheme.png]
            set procs "namespace eval docs {}\n"
            foreach p {say bitStates social longer} {
                set params [expr {$p eq "say" ? {text {kind say}} : {}}]
                append procs [list proc docs::$p $params [info body ::docs::$p]] \n
            }
            set start "wm attributes . -zoom 2\nwm geometry . 1280x800\n.status.bridge configure -text {}\nupdate\nset ::docs::crop .\nset ::docs::out [list $out]\n"
            set eval "$procs$start$script\nafter 300\nupdate\nif {\$::docs::crop ne {}} {gk::app::shot \$::docs::crop [list $png]}\nexit 0"
            set cmd [list $::gk::exe --headless --demo $demo]
            if {$scheme eq "dark"} {lappend cmd --dark}
            lappend cmd --agent - --eval $eval $dir
            if {[catch {exec {*}$cmd 2>@1} msg]} {error "the shot $name-$scheme failed: $msg"}
            dev::say "wrote $name-$scheme"
        }
    }
    file delete -force $base
    # The social preview has a fixed name, for the settings of the repository.
    if {[file exists [file join $out social-light.png]]} {file rename -force [file join $out social-light.png] [file join $out social.png]}
    return 0
}
