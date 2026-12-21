# The settings of the people who use gamekit, from a five-year-old to
# an older adult, in the grown-ups' menu: the detail level of the
# answers of Bit, bigger text, slower speech, the time that a caption
# stays, and captions with no speech (for a person who does not hear
# well, or a quiet room).
#
# Each setting is a key of the settings of gk::voice: detail (simple,
# more, or expert), big (0 or 1: the window at 1.5 times the size), slow
# (0 or 1: speech at 0.8 times the speed), captions (short, long, or
# stay), and mute (0 or 1). `apply` puts the settings on the window. The
# agent reads detail from the state line of each request, and the MCP
# tool `detail` changes it when the person asks for more or less.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::access {
    variable detail simple
    variable big 0
    variable slow 0
    variable captions short
    variable mute 0
    variable levels {simple "Simple" more "More detail" expert "Expert"}
}

proc gk::access::apply {} {
    catch {wm attributes . -zoom [expr {[gk::voice::setting big] ? 1.5 : 1}]}
}

# Sets the detail level LEVEL: simple, more, or expert. Gives LEVEL.
proc gk::access::detail {level} {
    variable levels
    if {![dict exists $levels $level]} {
        error "There is no detail level \"$level\". The levels are simple (Simple), more (More detail), and expert (Expert)."
    }
    gk::voice::setting detail $level
    set ::gk::access::detail $level
    return $level
}

# The window of the settings, opened from the grown-ups' menu.
proc gk::access::show {} {
    variable levels
    foreach k {detail big slow captions mute} {set ::gk::access::$k [gk::voice::setting $k]}
    set w .access
    if {[winfo exists $w]} {destroy $w}
    toplevel $w
    wm title $w "Settings"
    ttk::labelframe $w.detail -text "How much Bit explains"
    foreach {v text} $levels {
        ttk::radiobutton $w.detail.$v -text $text -value $v -variable gk::access::detail \
            -command {gk::access::detail $::gk::access::detail}
        pack $w.detail.$v -anchor w -padx 8 -pady 2
    }
    ttk::label $w.detail.note -text "Expert shows the numbers, the registers, and the bytes." \
        -foreground [gk::theme::color dim]
    pack $w.detail.note -anchor w -padx 8 -pady 2
    ttk::labelframe $w.see -text "Seeing and hearing"
    ttk::checkbutton $w.see.big -text "Bigger text and buttons" -variable gk::access::big \
        -command {gk::access::changed big}
    ttk::checkbutton $w.see.slow -text "Slower speech" -variable gk::access::slow \
        -command {gk::access::changed slow}
    ttk::checkbutton $w.see.mute -text "Captions only: Bit does not talk aloud" -variable gk::access::mute \
        -command {gk::access::changed mute}
    pack $w.see.big $w.see.slow $w.see.mute -anchor w -padx 8 -pady 2
    ttk::label $w.see.ctitle -text "A caption stays:"
    pack $w.see.ctitle -anchor w -padx 8 -pady {8 2}
    foreach {v text} {short "A short time" long "Longer" stay "Until the next one"} {
        ttk::radiobutton $w.see.c$v -text $text -value $v -variable gk::access::captions \
            -command {gk::access::changed captions}
        pack $w.see.c$v -anchor w -padx 20 -pady 2
    }
    # The colors: the flag --dark, or the setting `colors`, at the start.
    set ::gk::access::colors [gk::voice::setting colors]
    if {$::gk::access::colors eq ""} {set ::gk::access::colors [expr {$::gk::dark ? "dark" : "light"}]}
    ttk::labelframe $w.colors -text "Colors"
    foreach {v text} {light "Light" dark "Dark"} {
        ttk::radiobutton $w.colors.$v -text $text -value $v -variable gk::access::colors \
            -command {gk::voice::setting colors $::gk::access::colors}
        pack $w.colors.$v -anchor w -padx 8 -pady 2
    }
    ttk::label $w.colors.note -text "The new colors show at the next start of gamekit." \
        -foreground [gk::theme::color dim]
    pack $w.colors.note -anchor w -padx 8 -pady 2
    ttk::button $w.close -text "Close" -command [list destroy $w]
    pack $w.detail $w.see $w.colors -fill x -padx 12 -pady 8
    pack $w.close -anchor e -padx 12 -pady 8
    return $w
}

proc gk::access::changed {key} {
    gk::voice::setting $key [set ::gk::access::$key]
    if {$key eq "big"} apply
}
