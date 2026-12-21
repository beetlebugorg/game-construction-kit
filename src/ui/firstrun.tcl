# The first run with Bit, for a young child.
#
# At the first launch in a new project, a card over the tabs has big
# buttons, and Bit says each line. Bit says hi and asks which of the 3
# game types to make, each a big button with a picture: a side scroller
# (the C64 demo Comet Garden), a game of rooms (the NES demo Lantern
# Keep), or a first person maze (the C64 demo Star Maze). The choice
# makes the starter: the files of that demo in place of the first one.
# Then the card of the machine (src/ui/machine.tcl) asks for the C64 or
# the NES, with the machine of the demo first. Then Bit teaches one
# thing at a time, and each step ends when the child does the thing:
#
#   point   click a thing of the level (a selection)
#   talk    hold the space bar and ask for a change (a request)
#   oops    press Oops! (an undo)
#   play    press Play in the Game tab
#
# The child can also say "side", "rooms", or "maze" at the first step,
# and "the NES" or "the C64" at the card of the machine. Next goes to
# the next step, and Skip ends the tour. The end, or Skip, keeps
# `firstrun done` in the settings, so the tour comes only once. The
# editors and the talk call `event NAME`; it does nothing when the tour
# is not on.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::firstrun {
    variable step ""
    # The after event that moves the tour to the next step.
    variable pending ""
    variable steps {choose machine point talk oops play end}
    variable lines {
        choose "Hi! I'm Bit. Let's make a game together! What kind of game? A side scroller, where you run and jump? A game of rooms, seen from above? Or a maze that you walk in, in 3D?"
        machine "Which machine is your game for? The C64 or the NES? Press its picture."
        point "Here is your game! First, click a thing on the map: a block, a coin, or a monster."
        talk "Great! Now hold the space bar and tell me what to change, like \"make this longer\". Let go when you are done."
        oops "If you don't like a change, press the big Oops! button, and I put it back. Try it now!"
        play "Now let's play! Press Play."
        end "You did it! Now you know how. Click things and tell me what you want. Have fun!"
    }
}

# 1 when the tour should start: a new project, and no tour before.
proc gk::firstrun::due {} {
    expr {$::gk::template::fresh && [gk::voice::setting firstrun] ne "done"}
}

proc gk::firstrun::active {} {
    variable step
    expr {$step ne ""}
}

proc gk::firstrun::start {} {
    if {[winfo exists .first]} {destroy .first}
    ttk::frame .first -padding 24 -relief solid -borderwidth 4
    ttk::label .first.text -text "" -font [gk::theme::font title] -wraplength 760 -justify left
    ttk::frame .first.choices
    foreach {kind label} {side "Side scroller" rooms "Rooms" firstperson "3D maze"} {
        ttk::button .first.choices.$kind -text $label -style Big.TButton -compound top \
            -image [picture $kind] -command [list gk::firstrun::choose $kind]
        pack .first.choices.$kind -side left -padx 12
    }
    ttk::frame .first.nav
    ttk::button .first.nav.next -text "Next" -style Big.TButton -command gk::firstrun::next
    ttk::button .first.nav.skip -text "Skip" -style Big.TButton -command gk::firstrun::skip
    pack .first.nav.skip -side right -padx 8
    pack .first.nav.next -side right -padx 8
    pack .first.text -side top -anchor w -pady {0 16}
    pack .first.nav -side bottom -fill x
    place .first -in .main -relx 0.5 -y 72 -anchor n
    raise .first
    go choose
}

# Shows step S: its words on the card and from Bit.
proc gk::firstrun::go {s} {
    variable step $s
    variable lines
    set text [dict get $lines $s]
    .first.text configure -text $text
    if {$s eq "choose"} {
        pack .first.choices -side top -pady 8 -before .first.nav
        pack forget .first.nav.next
    } else {
        pack forget .first.choices
        pack .first.nav.next -side right -padx 8 -before .first.nav.skip
        .first.nav.next configure -text [expr {$s eq "end" ? "Let's go!" : "Next"}]
    }
    if {$s eq "machine"} {
        # The card of the machine is the step; its choice goes on.
        place forget .first
        gk::machine::ask [dict get [gk::files::project] target] {gk::firstrun::machineDone}
        return
    } elseif {[winfo exists .first] && [winfo manager .first] eq ""} {
        place .first -in .main -relx 0.5 -y 72 -anchor n
        raise .first
    }
    # With no ears, the talk step asks to type.
    if {$s eq "talk" && [catch {gk::voice::pick stt} ears] == 0 && $ears eq ""} {
        set text "Great! Now type what to change in the box, like \"make this longer\", then press Return."
        .first.text configure -text $text
        catch gk::talk::type
    }
    switch $s {
        point {catch {gk::app::show levels}}
        play {catch {gk::app::show game}}
    }
    gk::talk::speak $text
}

proc gk::firstrun::machineDone {} {
    variable step
    if {$step eq "machine"} {go point}
}

proc gk::firstrun::next {} {
    variable step
    variable steps
    if {$step eq ""} return
    if {$step eq "end"} {
        finish
        return
    }
    set i [lsearch -exact $steps $step]
    go [lindex $steps [expr {$i + 1}]]
}

proc gk::firstrun::skip {} {
    finish
    gk::talk::speak "OK! Click a thing and tell me what to make."
}

proc gk::firstrun::finish {} {
    variable step ""
    gk::voice::setting firstrun done
    if {[winfo exists .first]} {destroy .first}
    if {[winfo exists .machine]} {destroy .machine}
}

# The picture of a game type for its button, 200 x 120: a side
# scroller and the rooms in blocks of color, and the maze from the
# raycaster of the Levels tab.
proc gk::firstrun::picture {kind} {
    set img gk_first_$kind
    if {$img in [image names]} {return $img}
    image create photo $img -width 200 -height 120
    switch $kind {
        side {
            $img put #6c5eb5 -to 0 0 200 120
            $img put #588d43 -to 0 96 200 120
            $img put #8b5429 -to 120 64 176 72
            $img put #f0e86c -to 40 72 56 96
            $img put #f0e86c -to 140 40 150 50
            $img put #ffffff -to 20 16 60 26
        }
        rooms {
            $img put #1d2238 -to 0 0 200 120
            foreach {x y} {10 10 74 10 138 10 10 66 74 66 138 66} {
                $img put #8a6a00 -to $x $y [expr {$x + 56}] [expr {$y + 48}]
                $img put #352879 -to [expr {$x + 4}] [expr {$y + 4}] [expr {$x + 52}] [expr {$y + 44}]
            }
            foreach {x y} {62 30 126 30 62 86 126 86} {$img put #352879 -to $x $y [expr {$x + 16}] [expr {$y + 10}]}
            $img put #f0e86c -to 30 26 40 36
        }
        firstperson {
            set rows {RRRRRR R....R R.RR.R R....R RRRRRR}
            set brick [gk::fp::rgba {3331 1111 3133 1111} {#000000 #444444 #883932 #c46c71} 2]
            gamekit::ray show $img 1 200 120 $rows R [list $brick] {1.5 1.5 0 0x352879 0x444444}
        }
    }
    return $img
}

# Makes the starter for the choice: the demo of a side scroller (C64),
# of rooms (NES), or of a first person maze (C64), in place of the
# files of the first demo.
proc gk::firstrun::choose {kind} {
    set demo [dict get {side c64 rooms nes firstperson maze} $kind]
    if {$demo ne $::gk::template::demo} {
        if {$::gk::template::demo ne ""} {
            set old [gk::files::asset games/[dict get $::gk::sample::demos $::gk::template::demo]]
            if {$old ne ""} {
                foreach rel [gk::sample::files $old] {file delete [gk::files::abs $rel]}
            }
        }
        gk::sample::make $demo
        set ::gk::template::demo $demo
        gk::files::snapshot
        gk::undo::checkpoint
        if {[catch gk::app::reopen m]} {gk::log "first run: the starter did not open: $m"}
    }
    go machine
}

# A thing that the child did: select, request, undo, or play. It moves
# the tour on when it is the thing of the step.
proc gk::firstrun::event {name} {
    variable step
    variable pending
    set want [dict get {choose - machine - point select talk request oops undo play play end -} [expr {$step eq "" ? "end" : $step}]]
    if {$name ne $want} return
    if {$name eq "request"} {
        # The next words wait for the answer of the agent.
        after cancel $pending
        set pending [after 300 gk::firstrun::afterAnswer]
        return
    }
    # A second click of the same step moves the tour on once.
    after cancel $pending
    set pending [after 600 [list gk::firstrun::nextFrom $step]]
}

# Goes to the next step when the tour is still at step S.
proc gk::firstrun::nextFrom {s} {
    variable step
    if {$step eq $s} next
}

proc gk::firstrun::afterAnswer {} {
    variable step
    variable pending
    if {$step ne "talk"} return
    if {[gk::agent::busy] || [gk::bit::state] eq "speaking"} {
        set pending [after 300 gk::firstrun::afterAnswer]
        return
    }
    set pending [after 1500 [list gk::firstrun::nextFrom talk]]
}

# The words of the child at the first step: "side", "rooms", or "maze".
# Gives 1 when the tour took the words. Other words go on to Bit, so the
# first request of the child is not lost. The words match whole: "inside"
# is no "side".
proc gk::firstrun::heard {text} {
    variable step
    if {$step eq "machine"} {
        set m [gk::machine::heard $text]
        if {$m eq ""} {return 0}
        gk::machine::choose $m
        return 1
    }
    if {$step ne "choose"} {return 0}
    set t [string tolower $text]
    if {[regexp {\m(maze|3d|three d|first person|inside)\M} $t]} {
        choose firstperson
    } elseif {[regexp {\m(side|run|runs|jump|jumps|scroll|scroller)\M} $t]} {
        choose side
    } elseif {[regexp {\m(room|rooms|castle|walk|keep|above)\M} $t]} {
        choose rooms
    } elseif {[regexp {\m(skip|no thanks)\M} $t]} {
        skip
    } else {
        return 0
    }
    return 1
}
