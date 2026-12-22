# The window of gamekit: the tabs of the editors and the game fill it,
# and Bit, the helper, sits in the bar at the bottom with its bubble and
# the big Oops button. There is no terminal: the child talks to Bit
# (src/voice/talk.tcl), and the agent runs in the background
# (src/agent/agent.tcl). The grown-ups' menu has the settings and the
# drawer of the log.
#
# `gk::app::start` writes the files of the agent program in the project
# (`template.tcl`), builds the window, starts the bridge of the MCP
# server, opens the first asset of each editor, and starts the poll of
# the files. A change of a file goes to the `reload` of each editor. At
# the first launch the speech model downloads in the background.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::app {
    variable tabs {sprites Sprites levels Levels sound Sound music Music game Game}
    variable status ""
    variable hint "Click a thing, then hold the space bar and talk to Bit."
    # The size of the screen for a test, WIDTH HEIGHT; empty: the real
    # screen.
    variable screen {}
    variable saveId ""
}

proc gk::app::start {{demo c64}} {
    gk::voice::load
    # The colors of the settings, else the flag --dark.
    set colors [gk::voice::setting colors]
    if {$colors in {light dark}} {
        set ::gk::dark [expr {$colors eq "dark"}]
        catch {ztk::style scheme $colors}
    }
    ztk::style theme pixel
    ztk::style add [gk::theme::css]
    gk::theme::init $::gk::dark
    gk::template::setup $demo
    set p [gk::files::project]
    wm title . "Game Construction Kit - [dict get $p name]"
    fit
    ttk::style configure Big.TButton -font [gk::theme::font title] -padding {18 12}
    gk::machine::build .top
    pack .top -side top -fill x
    ttk::frame .main
    ttk::notebook .main.tabs
    variable tabs
    foreach {key label} $tabs {
        switch $key {
            sprites {gk::sprited::build .main.tabs.sprites}
            levels {gk::leveled::build .main.tabs.levels}
            sound {gk::sounded::build .main.tabs.sound}
            music {gk::tuned::build .main.tabs.music}
            game {gk::game::build .main.tabs.game}
        }
        .main.tabs add .main.tabs.$key -text $label
    }
    gk::drawer::build .main.drawer
    pack .main.tabs -side left -fill both -expand 1
    ttk::frame .bar
    gk::bit::build .bar.bit .bar.bubble
    ttk::label .bar.bubble -text "Hi! I'm Bit. Hold the space bar and tell me what to make." \
        -font [gk::theme::font title] -wraplength 900 -anchor w -justify left
    ttk::entry .bar.type -font [gk::theme::font title]
    set ::gk::talk::typing .bar.type
    bind .bar.type <Return> {gk::talk::typed; break}
    bind .bar.type <Escape> gk::talk::untype
    ttk::button .bar.oops -text "Oops!" -style Big.TButton -command gk::talk::oops
    bind .bar.bit <ButtonPress-1> gk::talk::press
    bind .bar.bit <ButtonRelease-1> gk::talk::release
    pack .bar.bit -side left -padx {8 0} -pady 4
    pack .bar.oops -side right -padx 16 -pady 10 -ipadx 14 -ipady 10
    pack .bar.bubble -side left -fill x -expand 1 -padx 8
    ttk::frame .status
    variable hint
    ttk::label .status.sel -text $hint -anchor w -foreground [gk::theme::color dim]
    ttk::label .status.bridge -text "" -anchor e -foreground [gk::theme::color dim]
    gk::grownups::build .status.grownups
    gk::access::apply
    pack .status.grownups -side right -padx 8
    pack .status.bridge -side right -padx 8
    pack .status.sel -side left -fill x -expand 1 -padx 8
    pack .status -side bottom -fill x -pady {0 4}
    pack .bar -side bottom -fill x
    pack .main -side top -fill both -expand 1
    gk::sel::onchange gk::app::selChanged
    gk::sel::onchange {apply {{d text} {gk::firstrun::event select}}}
    gk::files::onchange gk::app::fileChanged
    bridge
    set ::gk::agent::listener gk::talk::agent
    set ::gk::voice::stt::speech::onprogress gk::app::download
    gk::talk::bind
    openFirst
    # The window opens on the level, the picture of the game.
    if {[llength [gk::files::assets level]]} {show levels}
    gk::files::snapshot
    gk::undo::checkpoint
    if {!$::gk::headless} {
        after 400 gk::files::watch
        # The ears of Bit download in the background at the first launch.
        after 1000 {
            if {![gk::voice::stt::speech::fetch]} {catch gk::voice::stt::speech::warmup}
        }
        # The agent program and the words that Bit says often are ready
        # before the first press.
        after 1500 {catch gk::agent::warm}
        after 2500 {if {![gk::voice::setting mute]} {catch {gk::voice::call tts warm}}}
    }
    if {!$::gk::headless && [gk::firstrun::due]} {after 800 gk::firstrun::start}
    focus .
}

# Starts the bridge. A failure shows in the status bar and in the drawer
# of the log.
proc gk::app::bridge {} {
    if {[catch {gk::bridge::start} port]} {
        .status.bridge configure -text "no MCP bridge: $port"
        gk::log "no MCP bridge: $port"
        gk::drawer::add error "no MCP bridge: $port"
    } else {
        .status.bridge configure -text ""
        gk::log "MCP bridge on port $port"
    }
}

# The part of the screen that the window may use: X Y WIDTH HEIGHT. On
# macOS `gamekit::workarea` gives the screen less the menu bar and the
# Dock. The other systems give the screen of `winfo`, less 48 pixels
# for a task bar.
proc gk::app::workArea {} {
    variable screen
    if {[llength $screen] == 2} {return [list 0 0 {*}$screen]}
    if {!$::gk::headless && ![catch gamekit::workarea a] && [llength $a] == 4} {return $a}
    return [list 0 0 [winfo screenwidth .] [expr {[winfo screenheight .] - 48}]]
}

# Sizes the window to the screen: the last size and place of the person
# when they fit, else at most 92% of the work area (and 1440 by 900),
# centered. The title bar of the system is 32 pixels at most and is not
# part of the geometry.
proc gk::app::fit {} {
    lassign [workArea] ax ay aw ah
    set ah [expr {$ah - 32}]
    set mw [expr {min(720, $aw)}]
    set mh [expr {min(480, $ah)}]
    wm minsize . $mw $mh
    set saved [gk::voice::setting window]
    if {[regexp {^(\d+)x(\d+)([+-]-?\d+)([+-]-?\d+)$} $saved -> w h x y]
            && $w >= $mw && $h >= $mh && $w <= $aw && $h <= $ah} {
        # A place left of or above the screen is "+-10" or "-10".
        set x [string trimleft $x +]
        set y [string trimleft $y +]
        set x [expr {max($ax, min($ax + $aw - $w, $x))}]
        set y [expr {max($ay, min($ay + $ah - $h, $y))}]
    } else {
        set w [expr {max($mw, min(1440, int($aw * 0.92)))}]
        set h [expr {max($mh, min(900, int($ah * 0.92)))}]
        set x [expr {$ax + ($aw - $w) / 2}]
        set y [expr {$ay + ($ah + 32 - $h) / 2}]
    }
    wm geometry . ${w}x${h}+$x+$y
    bind . <Configure> {if {"%W" eq "."} gk::app::placed}
}

# The window moved or changed size: its geometry goes in the settings
# half a second after the last change.
proc gk::app::placed {} {
    variable saveId
    after cancel $saveId
    set saveId [after 500 {
        if {[wm state .] eq "normal"} {gk::voice::setting window [wm geometry .]}
    }]
}

# Opens the project again after a change of its files from outside the
# editors (the starter of the first run): the title, the lists, the
# first asset of each editor, and the Game tab.
proc gk::app::reopen {} {
    wm title . "Game Construction Kit - [dict get [gk::files::project] name]"
    foreach ed {sprited leveled sounded tuned} {
        set ::gk::${ed}::path ""
        catch {gk::${ed}::refreshList}
    }
    openFirst
    gk::machine::changed
}

proc gk::app::download {f} {
    set first [expr {$::gk::bit::progress < 0}]
    gk::bit::progress $f
    if {$f >= 0 && $first} {
        gk::bit::say "I'm getting my ears ready. You can type to me until then: press Return."
    } elseif {$f < 0} {
        gk::bit::say "I can hear you now! Hold the space bar and talk to me."
    }
}

proc gk::app::openFirst {} {
    set s [concat [gk::files::assets sprite] [gk::files::assets tiles]]
    if {[llength $s]} {catch {gk::sprited::open [lindex $s 0]}}
    set l [gk::files::assets level]
    if {[llength $l]} {catch {gk::leveled::open [lindex $l 0]}}
    set n [gk::files::assets sound]
    if {[llength $n]} {catch {gk::sounded::open [lindex $n 0]}}
    set m [gk::files::assets tune]
    if {[llength $m]} {catch {gk::tuned::open [lindex $m 0]}}
}

# Sends a request to the agent, as if the child said it.
proc gk::app::ask {text} {
    gk::talk::request $text
}

proc gk::app::selChanged {d text} {
    variable hint
    # The file is for the agent: the child sees the thing.
    regsub {^[^:]*: } $text "" thing
    .status.sel configure -text [expr {[dict size $d] ? "You picked $thing" : $hint}]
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
        tune {gk::tuned::reload $rel}
        default {
            if {$rel eq "project.gk"} {
                wm title . "Game Construction Kit - [dict get [gk::files::project] name]"
                gk::machine::changed
            }
        }
    }
}

# Shows a tab: sprites, levels, sound, music, game, or window. Gives the
# widget of the tab, or `.` for the window.
proc gk::app::show {which} {
    variable tabs
    if {$which eq "window" || $which eq ""} {return .}
    if {![dict exists $tabs $which]} {error "bad editor \"$which\": must be window, [join [dict keys $tabs] {, }]"}
    .main.tabs select .main.tabs.$which
    update idletasks
    return .main.tabs.$which
}

proc gk::app::currentTab {} {
    set w [.main.tabs select]
    return [lindex [split $w .] end]
}

# Opens a file in its editor and shows the tab.
proc gk::app::openFile {rel} {
    switch [gk::files::kindOf $rel] {
        sprite - tiles {gk::sprited::open $rel; show sprites}
        level {gk::leveled::open $rel; show levels}
        sound {gk::sounded::open $rel; show sound}
        tune {gk::tuned::open $rel; show music}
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
