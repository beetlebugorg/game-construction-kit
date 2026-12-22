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
        lappend r $gk::firstrun::step [winfo exists .machine]
        gk::talk::request "make it for the NES"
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
} {1 1 choose 1 machine 1 point nes 0 1 levels 1 1 1 game 1 0 0 done 0}

test firstrun-skip {
    gk::firstrun::start
    set a [gk::firstrun::heard "side scroller please"]
    set s $gk::firstrun::step
    gk::firstrun::skip
    set r [list $a $s [gk::firstrun::active] [winfo exists .first] [gk::firstrun::heard "rooms"] [gk::voice::setting firstrun]]
    gk::voice::setting firstrun {}
    set r
} {1 machine 0 0 0 done}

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
        gk::machine::choose c64
        lappend r $gk::firstrun::step $::gk::template::demo [file exists [gk::files::abs levels/maze.level]] \
            [file exists [gk::files::abs levels/garden-1.level]] [dict get [gk::files::project] name]
        gk::firstrun::skip
    }
    gk::voice::setting firstrun {}
    gk::app::reopen
    file delete -force $dir
    set r
} {{.first.choices.firstperson .first.choices.rooms .first.choices.side} 200 point maze 1 0 {Star Maze}}

# The window fits a small screen, and each tab fits the window: no
# widget ends past its tab or gets less room than it asks for, except
# inside a scroll column whose scroll bar shows. The screens are the work
# area of a 1504 by 846 Mac (less the menu bar and the Dock) and of a
# 1280 by 720 screen with a task bar.
proc gk::test::cutOff {f} {
    set out {}
    set W [winfo width $f]
    set H [winfo height $f]
    set fx [winfo rootx $f]
    set fy [winfo rooty $f]
    set todo [winfo children $f]
    while {[llength $todo]} {
        set todo [lassign $todo c]
        if {![winfo ismapped $c]} continue
        # A scroll column: its content scrolls when the bar shows.
        if {[winfo exists $c.sb] && [winfo exists $c.c.f]} {
            if {[winfo reqheight $c.c.f] > [winfo height $c.c] + 1 && [winfo manager $c.sb] eq ""} {
                lappend out "$c has no scroll bar"
            }
            continue
        }
        set x1 [expr {[winfo rootx $c] - $fx + [winfo width $c]}]
        set y1 [expr {[winfo rooty $c] - $fy + [winfo height $c]}]
        if {$x1 > $W + 1 || $y1 > $H + 1 || [winfo width $c] < [winfo reqwidth $c] - 1 || [winfo height $c] < [winfo reqheight $c] - 1} {
            lappend out "$c [winfo width $c]x[winfo height $c] asks [winfo reqwidth $c]x[winfo reqheight $c]"
        }
        lappend todo {*}[winfo children $c]
    }
    return $out
}

test window-fits-screen {
    set r {}
    set old [.main.tabs select]
    foreach scr {{1504 739} {1280 672}} {
        set gk::app::screen $scr
        gk::app::fit
        update
        lassign [split [wm geometry .] x+] w h
        lappend r [expr {$w <= [lindex $scr 0] && $h <= [lindex $scr 1] - 32}]
        foreach key {sprites levels sound music game} {
            gk::app::show $key
            update
            lappend r $key [gk::test::cutOff .main.tabs.$key]
        }
    }
    set gk::app::screen {}
    .main.tabs select $old
    set r
} {1 sprites {} levels {} sound {} music {} game {} 1 sprites {} levels {} sound {} music {} game {}}

# A saved size that fits comes back; one that does not fit gives way to
# the size of the screen.
test window-saved-size {
    set old [gk::voice::setting window]
    set gk::app::screen {1280 672}
    dict set gk::voice::settings window 1000x600+10+20
    gk::app::fit
    set a [wm geometry .]
    dict set gk::voice::settings window 1000x600+-30-5
    gk::app::fit
    lappend a [wm geometry .]
    dict set gk::voice::settings window 2000x1200+0+0
    gk::app::fit
    set b [wm geometry .]
    dict set gk::voice::settings window $old
    set gk::app::screen {}
    gk::app::fit
    list $a $b
} {{1000x600+10+20 1000x600+0+0} 1177x588+51+42}

# The words of the first step match whole words, and other words go on
# to Bit.
test firstrun-words {
    gk::firstrun::start
    set r [list [gk::firstrun::heard "make me a game with a cat"] $gk::firstrun::step]
    lappend r [gk::firstrun::heard "stop talking"] $gk::firstrun::step
    gk::firstrun::skip
    gk::voice::setting firstrun {}
    set r
} {0 choose 0 choose}

# The machine bar: the button of the target is pressed, a switch writes
# project.gk and the Game tab, and Oops puts it back.
test machine-switch {
    set dir [gk::test::project c64]
    set r {}
    gk::test::in $dir {
        gk::app::reopen
        lappend r $gk::machine::target [winfo exists .top.c64] [winfo exists .top.nes]
        gk::machine::ask nes
        lappend r [winfo exists .machine.choices.nes.b]
        .machine.choices.nes.b invoke
        lappend r [winfo exists .machine] [dict get [gk::files::project] target] $gk::machine::target \
            [string match "*NES*" [.main.tabs.game.bar.target cget -text]]
        gk::undo::oops
        gk::files::poll
        lappend r [dict get [gk::files::project] target] $gk::machine::target
        lappend r [gk::machine::heard "make it for the nes please"] [gk::machine::heard "a commodore game"] [gk::machine::heard "a nest"]
    }
    gk::app::reopen
    set r
} {c64 1 1 1 0 nes nes 1 c64 c64 nes c64 {}}

# The settings have the colors, the voice settings hide the switch of the
# internet when no service there works, and the menu has the agent
# program.
test settings-colors {
    set w [gk::access::show]
    set r [list [winfo exists $w.colors.dark] [winfo exists $w.colors.light]]
    .access.colors.dark invoke
    lappend r [gk::voice::setting colors]
    gk::voice::setting colors {}
    destroy $w
    gk::grownups::settings
    lappend r [expr {[winfo manager .voice.cloud] ne ""}]
    destroy .voice
    lappend r [.grownups entrycget 9 -label]
} {1 1 dark 0 {Restart the agent program}}

# Each entry of the grown-ups' menu has a line in docs/voice.md.
test grownups-docs-list-each-entry {
    set f [open [file join [file dirname $::gk::test::root] docs voice.md]]
    set doc [read $f]
    close $f
    set missing {}
    for {set i 0} {$i <= [.grownups index end]} {incr i} {
        if {[.grownups type $i] ne "command"} continue
        set label [string trimright [.grownups entrycget $i -label] .]
        if {![string match "*$label*" $doc]} {lappend missing $label}
    }
    set missing
} {}

# The box to type: a second open keeps it open, and a close empties it.
test talk-type-twice {
    gk::talk::type
    .bar.type insert end "a red ball"
    set r [catch gk::talk::type m]
    lappend r [.bar.type get] [winfo manager .bar.type]
    gk::talk::untype
    lappend r [.bar.type get] [winfo manager .bar.type] [winfo manager .bar.bubble]
} {0 {a red ball} pack {} {} pack}

# The menu opens at the left edge of the corner button, as it reads
# "Grown-ups", and ends above it.
test grownups-popup-place {
    rename tk_popup gk::test::realPopup
    proc tk_popup {args} {set ::gk::test::popup $args}
    try {
        gk::grownups::press
        update
        .status.grownups configure -text "Hold 1"
        gk::grownups::open
    } finally {
        rename tk_popup ""
        rename gk::test::realPopup tk_popup
    }
    lassign $::gk::test::popup m x y
    list $m [expr {$x == [winfo rootx .status.grownups]}] \
        [expr {$y + [winfo reqheight .grownups] <= [winfo rooty .status.grownups]}]
} {.grownups 1 1}

# "Restart the agent program" stops the program and starts it again.
test grownups-restart {
    set old $::gk::agent
    set ::gk::agent [list $::gk::exe --script [file join [file dirname $::gk::test::root] tests fake-agent.tcl]]
    try {
        gk::agent::start
        set a [pid $::gk::agent::chan]
        .grownups invoke 9
        set b [expr {$::gk::agent::chan eq "" ? "" : [pid $::gk::agent::chan]}]
    } finally {
        gk::agent::stop
        set ::gk::agent $old
    }
    list [expr {$b ne ""}] [expr {$a ne $b}]
} {1 1}

# A bridge that does not start shows its error in the status bar and in
# the drawer.
test app-bridge-failure {
    rename gk::bridge::start gk::test::realBridge
    proc gk::bridge::start {} {error "port busy"}
    set old [.status.bridge cget -text]
    try {
        gk::app::bridge
        set r [list [.status.bridge cget -text] [lrange $::gk::drawer::lines end-1 end]]
    } finally {
        rename gk::bridge::start ""
        rename gk::test::realBridge gk::bridge::start
        .status.bridge configure -text $old
    }
    set r
} {{no MCP bridge: port busy} {error {no MCP bridge: port busy}}}

# A line of an unknown kind is an error, and the log does not keep it.
test drawer-bad-kind {
    set n [llength $::gk::drawer::lines]
    list [catch {gk::drawer::add undo x}] [expr {[llength $::gk::drawer::lines] - $n}]
} {1 0}
