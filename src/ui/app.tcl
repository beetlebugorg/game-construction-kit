# The window of gamekit: the terminal pane of the agent program at the
# left, and the tabs of the editors at the right, with a status bar of
# the selection at the bottom.
#
# `gk::app::start` writes the files of the agent program in the project
# (`template.tcl`), builds the window, starts the bridge of the MCP
# server, opens the first asset of each editor, and starts the poll of
# the files. A change of a file goes to the `reload` of each editor.
#
# The terminal pane runs the agent program (`--agent`, default `claude`
# from the PATH) in the project folder, or the shell of the user when
# there is no agent program. With `--headless` it runs no program, and
# a script writes to it.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::app {
    variable tabs {sprites Sprites levels Levels sound Sound game Game}
    variable status ""
}

proc gk::app::start {{demo c64}} {
    ztk::style theme pixel
    gk::theme::init $::gk::dark
    gk::template::setup $demo
    set p [gk::files::project]
    wm title . "Game Construction Kit - [dict get $p name]"
    wm geometry . 1440x860
    ttk::panedwindow .pw -orient horizontal
    ttk::frame .pw.left
    if {$::gk::headless || $::gk::agent eq "-"} {
        ztk::terminal .pw.left.term -width 48 -height 30 -font [gk::theme::font term] -inputcommand gk::app::termInput
    } else {
        set prog [expr {$::gk::agent ne "" ? $::gk::agent : $::gk::shell}]
        ztk::terminal .pw.left.term -width 48 -height 30 -font [gk::theme::font term] -command [list $prog] -cwd $::gk::project \
            -exitcommand gk::app::agentExit
    }
    pack .pw.left.term -fill both -expand 1
    ttk::notebook .pw.tabs
    variable tabs
    foreach {key label} $tabs {
        switch $key {
            sprites {gk::sprited::build .pw.tabs.sprites}
            levels {gk::leveled::build .pw.tabs.levels}
            sound {gk::sounded::build .pw.tabs.sound}
            game {gk::game::build .pw.tabs.game}
        }
        .pw.tabs add .pw.tabs.$key -text $label
    }
    .pw add .pw.left -weight 2
    .pw add .pw.tabs -weight 5
    ttk::frame .status
    ttk::label .status.sel -text "Nothing is selected. Click a part of an asset, then tell the agent what to change." -anchor w
    ttk::label .status.bridge -text "" -anchor e -foreground [gk::theme::color dim]
    pack .status.bridge -side right -padx 8
    pack .status.sel -side left -fill x -expand 1 -padx 8
    pack .status -side bottom -fill x -pady 4
    pack .pw -side top -fill both -expand 1
    gk::sel::onchange gk::app::selChanged
    gk::files::onchange gk::app::fileChanged
    if {[catch {gk::bridge::start} port]} {
        .status.bridge configure -text "no MCP bridge: $port"
    } else {
        .status.bridge configure -text "MCP bridge on port $port"
    }
    openFirst
    gk::files::snapshot
    if {!$::gk::headless} {after 400 gk::files::watch}
    focus .pw.left.term
}

proc gk::app::openFirst {} {
    set s [concat [gk::files::assets sprite] [gk::files::assets tiles]]
    if {[llength $s]} {catch {gk::sprited::open [lindex $s 0]}}
    set l [gk::files::assets level]
    if {[llength $l]} {catch {gk::leveled::open [lindex $l 0]}}
    set n [gk::files::assets sound]
    if {[llength $n]} {catch {gk::sounded::open [lindex $n 0]}}
}

# The keys of the terminal when it runs no program: an echo, so the pane
# shows what the person types.
proc gk::app::termInput {data} {
    .pw.left.term write [string map [list \r \r\n] $data]
}

proc gk::app::agentExit {status} {
    .pw.left.term write "\r\n\[the program ended with status $status\]\r\n"
}

# Types a request into the terminal pane, as the person would.
proc gk::app::ask {text} {
    if {$::gk::headless || $::gk::agent eq "-"} {
        .pw.left.term write "> $text\r\n"
    } else {
        .pw.left.term paste $text
        after 50 {.pw.left.term send \r}
    }
    focus .pw.left.term
    gk::log "asked the agent: $text"
}

proc gk::app::selChanged {d text} {
    .status.sel configure -text [expr {[dict size $d] ? "Selected $text" : $text}]
}

proc gk::app::fileChanged {rel} {
    gk::log "changed: $rel"
    switch [gk::files::kindOf $rel] {
        sprite - tiles {
            gk::sprited::reload $rel
            gk::leveled::reload $rel
        }
        level {gk::leveled::reload $rel}
        sound {gk::sounded::reload $rel}
        default {
            if {$rel eq "project.gk"} {gk::game::refresh}
        }
    }
}

# Shows a tab: sprites, levels, sound, game, or window. Gives the
# widget of the tab, or `.` for the window.
proc gk::app::show {which} {
    variable tabs
    if {$which eq "window" || $which eq ""} {return .}
    if {![dict exists $tabs $which]} {error "bad editor \"$which\": must be window, [join [dict keys $tabs] {, }]"}
    .pw.tabs select .pw.tabs.$which
    update idletasks
    return .pw.tabs.$which
}

proc gk::app::currentTab {} {
    set w [.pw.tabs select]
    return [lindex [split $w .] end]
}

# Opens a file in its editor and shows the tab.
proc gk::app::openFile {rel} {
    switch [gk::files::kindOf $rel] {
        sprite - tiles {gk::sprited::open $rel; show sprites}
        level {gk::leveled::open $rel; show levels}
        sound {gk::sounded::open $rel; show sound}
        default {error "no editor for $rel"}
    }
}

# Writes a PNG of a widget to a file (for the screenshots of the docs).
proc gk::app::shot {w file} {
    update
    set data [binary decode base64 [ztk::snapshot $w]]
    set f [open $file wb]
    puts -nonewline $f $data
    close $f
}
