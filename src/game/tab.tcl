# The Game tab: build and run the game of the target.
#
# C64: Build writes the .prg file of the game script with ztcl::c64, and
# Run runs the script in the 6502 simulator of ztcl and shows the text of
# `puts`, the count of the writes to the SID, and the cycles. Export
# writes the sprites as `ztcl::board::data` lines. The simulator has no
# screen yet: the plan of the emulator in the window is in
# docs/dev/plan.md.
#
# NES: no game backend yet. Export writes a .nes file with the tiles and
# the sprites in its CHR ROM.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::game {
    variable w ""
    variable last ""
}

proc gk::game::build {w} {
    set ::gk::game::w $w
    ttk::frame $w
    ttk::frame $w.bar
    ttk::label $w.bar.target -text "" -font [gk::theme::font bold]
    ttk::button $w.bar.build -text "Build" -command {gk::game::action build}
    ttk::button $w.bar.run -text "Run" -command {gk::game::action run}
    ttk::button $w.bar.export -text "Export assets" -command {gk::game::action export}
    pack $w.bar.target -side left -padx {0 12}
    pack $w.bar.build $w.bar.run $w.bar.export -side left -padx 2
    text $w.out -height 20 -wrap word -font [gk::theme::font mono] -relief flat -borderwidth 0
    pack $w.bar -side top -fill x -padx 8 -pady 8
    pack $w.out -side top -fill both -expand 1 -padx 8 -pady {0 8}
    refresh
    return $w
}

proc gk::game::refresh {} {
    variable w
    set p [gk::files::project]
    set target [dict get $p target]
    $w.bar.target configure -text "[dict get $p name]: [string toupper $target]  ([dict get $p main])"
    if {$target eq "nes"} {
        $w.bar.build state disabled
        $w.bar.run state disabled
    } else {
        $w.bar.build state !disabled
        $w.bar.run state !disabled
    }
}

proc gk::game::show {text} {
    variable w
    variable last
    set last $text
    $w.out configure -state normal
    $w.out delete 1.0 end
    $w.out insert end $text
}

# Runs one action of the target and gives its text.
proc gk::game::run {what} {
    set target [dict get [gk::files::project] target]
    switch $target,$what {
        c64,build {
            lassign [gk::c64::build] rel size
            return "Built $rel: $size bytes. Load it with LOAD \"[string toupper [file rootname [file tail $rel]]]\",8 and RUN."
        }
        c64,run {
            set r [gk::c64::run]
            set text "Ran [dict get [gk::files::project] main] in the 6502 simulator of ztcl.\n"
            append text "status: [dict get $r status], cycles: [dict get $r cycles], SID writes: [llength [dict get $r sid]]\n\n"
            append text "Screen text:\n[dict get $r out]"
            return $text
        }
        c64,export {
            return "Wrote [gk::c64::export]."
        }
        nes,export {
            return [gk::nes::export]
        }
        nes,build - nes,run {
            return "The NES target has no game backend yet. Export writes a .nes file with the tiles."
        }
    }
    error "unknown target \"$target\""
}

proc gk::game::action {what} {
    if {[catch {run $what} text]} {
        set text "Error: $text"
    }
    show $text
    gk::log "game $what: [lindex [split $text \n] 0]"
    return $text
}
