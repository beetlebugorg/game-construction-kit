# The Game tab: build, run, and play the game of the target.
#
# C64: Build writes the .prg file of the game script with ztcl::c64, and
# Run runs the script in the 6502 simulator of ztcl and shows the text of
# `puts`, the count of the writes to the SID, and the cycles. Export
# writes the sprites as `ztcl::board::data` lines. Play builds the .prg
# file and plays it in the C64 machine (VICE x64sc, src/game/play.tcl),
# with the ROMs of gk::c64::romdir.
#
# NES: Build compiles the game script, after the NES library of the
# project (the tiles, the levels, the sprites, and the tunes), to a .nes
# file with ztcl::nes (src/target/nes/build.tcl). Run runs it in the NES
# simulator of ztcl and keeps a PNG of its last frame. Export writes the
# library, build/nes-lib.tcl. Play builds and plays the file in the NES
# machine (src/game/play.tcl), with its picture, its sound, and the keys
# of the pad. A gamekit with no ztcl::nes has the preview program of
# src/target/nes/export.tcl in place of the game: Export and Play use it.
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
    ttk::button $w.bar.export -text "Export" -command {gk::game::action export}
    pack $w.bar.target -side left -padx {0 12}
    pack $w.bar.build $w.bar.run $w.bar.export -side left -padx 2
    ttk::frame $w.play
    ttk::button $w.play.go -text "Play" -command {gk::game::action play}
    ttk::button $w.play.pause -text "Pause" -command gk::game::pause
    ttk::button $w.play.reset -text "Reset" -command gk::play::reset
    ttk::checkbutton $w.play.sound -text "Sound" -variable gk::play::sound -command gk::play::soundChanged
    pack $w.play.go $w.play.pause $w.play.reset $w.play.sound -side left -padx 2
    ttk::frame $w.body
    set screen [gk::play::build $w.body]
    ttk::label $w.body.keys -text "Keys: arrows, X = A, Z = B, Return = Start, Tab or right Shift = Select" -font [gk::theme::font small]
    text $w.out -height 8 -width 24 -wrap word -font [gk::theme::font mono] -relief flat -borderwidth 0 -state disabled
    grid $screen -in $w.body -row 0 -column 0 -sticky nw
    grid $w.body.keys -in $w.body -row 1 -column 0 -sticky nw -pady 4
    grid $w.out -in $w.body -row 0 -column 1 -rowspan 2 -sticky nsew -padx {8 0}
    grid columnconfigure $w.body 1 -weight 1 -minsize 200
    grid rowconfigure $w.body 1 -weight 1
    # The picture of the game fits the room that the tab has, and the help
    # of the keys wraps below it, so the output keeps its width.
    bind $w.body <Configure> {%W.keys configure -wraplength [expr {max(120, min(448, %w - 216))}]; gk::play::fit [expr {%w - 216}] [expr {%h - [winfo reqheight %W.keys] - 8}]}
    pack $w.bar -side top -fill x -padx 8 -pady {8 2}
    pack $w.play -side top -fill x -padx 8 -pady {2 6}
    pack $w.body -side top -fill both -expand 1 -padx 8 -pady {0 8}
    refresh
    return $w
}

proc gk::game::refresh {} {
    variable w
    set p [gk::files::project]
    set target [dict get $p target]
    $w.bar.target configure -text "[dict get $p name]: [string toupper $target]  ([dict get $p main])"
    if {$target eq "nes" && ![gk::nes::available]} {
        $w.bar.build state disabled
        $w.bar.run state disabled
    } else {
        $w.bar.build state !disabled
        $w.bar.run state !disabled
    }
    set kinds [gamekit::machine kinds]
    if {$target in $kinds} {$w.play.go state !disabled} else {$w.play.go state disabled}
}

proc gk::game::show {text} {
    variable w
    variable last
    set last $text
    $w.out configure -state normal
    $w.out delete 1.0 end
    $w.out insert end $text
    # The pane shows text and has no typing: a copy of it still works.
    $w.out configure -state disabled
}

# Runs one action of the target and gives its text.
proc gk::game::run {what} {
    set p [gk::files::project]
    set target [dict get $p target]
    # Build, Run, and Play of a game script need the script: the NES
    # export and the preview of Play do not.
    if {($what in {build run} || ($what eq "play" && ($target eq "c64" || [gk::nes::available]))) && ![file exists [gk::files::abs [dict get $p main]]]} {
        return "The project has no [dict get $p main]. Put the game script in the project folder."
    }
    switch $target,$what {
        c64,build {
            lassign [gk::c64::build] rel size
            set text "Built $rel: $size bytes. Load it with LOAD \"[string toupper [file rootname [file tail $rel]]]\",8 and RUN."
            foreach n $::gk::c64::notes {append text "\n$n"}
            return $text
        }
        c64,run {
            set r [gk::c64::run]
            set text "Ran [dict get [gk::files::project] main] in the 6502 simulator of ztcl.\n"
            append text "status: [dict get $r status], cycles: [dict get $r cycles], SID writes: [llength [dict get $r sid]]\n\n"
            append text "Screen text:\n[dict get $r out]"
            return $text
        }
        c64,export {
            set text "Wrote [join [gk::c64::export] {, }]. Build puts the sprites, levels, tunes, and sounds before game.tcl with no paste: these files are for reading."
            foreach n $::gk::c64::notes {append text "\n$n"}
            return $text
        }
        nes,build {
            if {![gk::nes::available]} {return "This gamekit has no ztcl::nes, so the NES game script does not build yet. Export writes a .nes file with the tiles and the preview program, and Play plays it."}
            lassign [gk::nes::build] rel size
            set text "Built $rel: $size bytes, from the NES library (build/nes-lib.tcl) and [dict get [gk::files::project] main]. Play plays it."
            foreach n $::gk::nes::notes {append text "\n$n"}
            return $text
        }
        nes,run {
            if {![gk::nes::available]} {return "This gamekit has no ztcl::nes, so the NES game script does not build yet. Export writes a .nes file with the tiles and the preview program, and Play plays it."}
            set r [gk::nes::run 120 0 119]
            set text "Ran [dict get [gk::files::project] main] in the NES simulator of ztcl for [dict get $r frames] frames.\n"
            append text "status: [dict get $r status], the most work in a frame: [dict get $r work_max] of 29780 cycles, late frames: [dict get $r late], APU writes: [llength [dict get $r apu]]\n"
            if {[llength [dict get $r shots]]} {append text "The last frame: [lindex [dict get $r shots] end]\n"}
            append text "\n[dict get $r out]"
            return $text
        }
        nes,export {
            if {[gk::nes::available]} {
                gk::nes::script
                return "Wrote build/nes-lib.tcl (the procs of the tiles, the levels, the sprites, and the tunes for game.tcl) and build/chr-map.txt."
            }
            return [gk::nes::export]
        }
        nes,play {
            if {[gk::nes::available]} {
                set rel [lindex [gk::nes::build] 0]
                set text "Built $rel from [dict get [gk::files::project] main]."
                foreach n $::gk::nes::notes {append text "\n$n"}
            } else {
                set text [gk::nes::export]
                set rel [lindex [split $text :] 0]
            }
            gk::play::start nes [gk::files::readBytes $rel]
            return "Playing $rel in the NES machine (Nestopia UE). Click the picture for the keys.\n\n$text"
        }
        c64,play {
            if {"c64" ni [gamekit::machine kinds]} {
                return "This gamekit has no C64 machine: Run uses the 6502 simulator."
            }
            lassign [gk::c64::build] rel
            gk::c64::play [gk::files::readBytes $rel]
            return "Playing $rel in the C64 machine (VICE). Click the picture for the joystick: the arrow keys, and X to fire."
        }
    }
    error "unknown target \"$target\""
}

proc gk::game::action {what} {
    gk::firstrun::event $what
    variable w
    if {$what eq "play" && $w ne "" && [winfo exists $w.play.pause]} {$w.play.pause configure -text "Pause"}
    if {$what in {build run play}} {
        # A compile or a run lasts a while: the tab says so first, and the
        # window goes on while the job runs (src/game/job.tcl).
        show [expr {$what eq "play" ? "Starting the machine..." : "Working on the game..."}]
        update idletasks
    }
    if {[catch {run $what} text]} {
        set text "Error: $text"
    }
    show $text
    gk::log "game $what: [lindex [split $text \n] 0]"
    return $text
}

# The Pause button: pauses the game, and its second press goes on from
# the same place. Play starts the game again from the start.
proc gk::game::pause {} {
    variable w
    set on [gk::play::toggle]
    if {$w ne "" && [winfo exists $w.play.pause]} {
        $w.play.pause configure -text [expr {$on || $::gk::play::kind eq "" ? "Pause" : "Go on"}]
    }
    return $on
}
