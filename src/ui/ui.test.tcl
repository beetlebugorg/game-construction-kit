# Tests of the window parts: the first run with Bit.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

# The tour: the child says "rooms", and the starter is the NES demo;
# then each step ends when the child does its thing.
test firstrun-tour {
    set dir [file join [file dirname $::gk::project] firstrun-[pid]]
    file mkdir $dir
    set r {}
    gk::test::in $dir {
        set ::gk::template::fresh 0
        gk::template::setup c64
        lappend r $::gk::template::fresh [gk::firstrun::due]
        gk::firstrun::start
        lappend r $gk::firstrun::step [winfo exists .first.choices.side]
        gk::talk::request "a castle with lots of rooms"
        lappend r $gk::firstrun::step [dict get [gk::files::project] target] \
            [file exists [gk::files::abs levels/garden-1.level]] [file exists [gk::files::abs levels/keep.level]] [gk::app::currentTab]
        gk::firstrun::event select
        lappend r [gk::test::until {$gk::firstrun::step eq "talk"} 3000]
        # A request before its step does nothing; the step waits for it.
        gk::firstrun::event undo
        gk::firstrun::event request
        lappend r [gk::test::until {$gk::firstrun::step eq "oops"} 30000]
        gk::firstrun::event undo
        lappend r [gk::test::until {$gk::firstrun::step eq "play"} 3000] [gk::app::currentTab]
        gk::firstrun::event play
        lappend r [gk::test::until {$gk::firstrun::step eq "end"} 3000]
        gk::firstrun::next
        lappend r [gk::firstrun::active] [winfo exists .first] [gk::voice::setting firstrun] [gk::firstrun::due]
    }
    gk::voice::setting firstrun {}
    gk::app::reopen
    file delete -force $dir
    set r
} {1 1 choose 1 point nes 0 1 levels 1 1 1 game 1 0 0 done 0}

test firstrun-skip {
    gk::firstrun::start
    set a [gk::firstrun::heard "side scroller please"]
    set s $gk::firstrun::step
    gk::firstrun::skip
    set r [list $a $s [gk::firstrun::active] [winfo exists .first] [gk::firstrun::heard "rooms"] [gk::voice::setting firstrun]]
    gk::voice::setting firstrun {}
    set r
} {1 point 0 0 0 done}

# Words with quotes are no Tcl list: the bubble counts the words.
test bit-say-quotes {
    gk::bit::say {Say "make this longer". Then let go.}
    gk::bit::text
} {Say "make this longer". Then let go.}

# The 3 game types: the third button makes the first person demo.
test firstrun-maze {
    set dir [file join [file dirname $::gk::project] firstrun-maze-[pid]]
    file mkdir $dir
    set r {}
    gk::test::in $dir {
        set ::gk::template::fresh 0
        gk::template::setup c64
        gk::firstrun::start
        lappend r [lsort [winfo children .first.choices]] [image width [.first.choices.firstperson cget -image]]
        gk::talk::request "a maze in 3d"
        lappend r $gk::firstrun::step $::gk::template::demo [file exists [gk::files::abs levels/maze.level]] \
            [file exists [gk::files::abs levels/garden-1.level]] [dict get [gk::files::project] name]
        gk::firstrun::skip
    }
    gk::voice::setting firstrun {}
    gk::app::reopen
    file delete -force $dir
    set r
} {{.first.choices.firstperson .first.choices.rooms .first.choices.side} 200 point maze 1 0 {Star Maze}}
