# The first run with Bit, for a young child.
#
# At the first launch in a new project, a card over the tabs has big
# buttons, and Bit says each line. Bit says hi and asks what game to
# make: a side scroller (the C64 demo Comet Garden) or a game of rooms
# (the NES demo Lantern Keep). The choice makes the starter: the files
# of that demo in place of the first one. Then Bit teaches one thing at
# a time, and each step ends when the child does the thing:
#
#   point   click a thing of the level (a selection)
#   talk    hold the space bar and ask for a change (a request)
#   oops    press Oops! (an undo)
#   play    press Play in the Game tab
#
# The child can also say "side" or "rooms" at the first step. Next goes
# to the next step, and Skip ends the tour. The end, or Skip, keeps
# `firstrun done` in the settings, so the tour comes only once. The
# editors and the talk call `event NAME`; it does nothing when the tour
# is not on.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::firstrun {
    variable step ""
    variable steps {choose point talk oops play end}
    variable lines {
        choose "Hi! I'm Bit. Let's make a game together! What kind of game? A side scroller, where you run and jump? Or a game of rooms, where you walk from room to room?"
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
    ttk::button .first.choices.side -text "Side scroller" -style Big.TButton -command {gk::firstrun::choose side}
    ttk::button .first.choices.rooms -text "Rooms" -style Big.TButton -command {gk::firstrun::choose rooms}
    pack .first.choices.side .first.choices.rooms -side left -padx 12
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
    switch $s {
        point {catch {gk::app::show levels}}
        play {catch {gk::app::show game}}
    }
    gk::talk::speak $text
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
}

# Makes the starter for the choice: the demo of a side scroller (C64)
# or of rooms (NES), in place of the files of the first demo.
proc gk::firstrun::choose {kind} {
    set target [expr {$kind eq "rooms" ? "nes" : "c64"}]
    if {[dict get [gk::files::project] target] ne $target} {
        set old [gk::files::asset games/[dict get $::gk::sample::demos [dict get [gk::files::project] target]]]
        if {$old ne ""} {
            foreach rel [gk::sample::files $old] {file delete [gk::files::abs $rel]}
        }
        gk::sample::make $target
        gk::files::snapshot
        gk::undo::checkpoint
        catch {gk::app::reopen}
    }
    go point
}

# A thing that the child did: select, request, undo, or play. It moves
# the tour on when it is the thing of the step.
proc gk::firstrun::event {name} {
    variable step
    set want [dict get {choose - point select talk request oops undo play play end -} [expr {$step eq "" ? "end" : $step}]]
    if {$name ne $want} return
    if {$name eq "request"} {
        # The next words wait for the answer of the agent.
        after 300 gk::firstrun::afterAnswer
        return
    }
    after 600 gk::firstrun::next
}

proc gk::firstrun::afterAnswer {} {
    variable step
    if {$step ne "talk"} return
    if {[gk::agent::busy] || [gk::bit::state] eq "speaking"} {
        after 300 gk::firstrun::afterAnswer
        return
    }
    after 1500 gk::firstrun::next
}

# The words of the child at the first step: "side" or "rooms". Gives 1
# when the tour took the words.
proc gk::firstrun::heard {text} {
    variable step
    if {$step ne "choose"} {return 0}
    set t [string tolower $text]
    if {[regexp {side|run|jump|scroll} $t]} {
        choose side
    } elseif {[regexp {room|castle|maze|walk|keep} $t]} {
        choose rooms
    } elseif {[regexp {skip|no thanks|stop} $t]} {
        skip
    } else {
        gk::talk::speak "Say \"side scroller\" or \"rooms\", or press a big button."
    }
    return 1
}
