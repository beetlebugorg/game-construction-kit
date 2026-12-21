# The NES game: the build of game.tcl to a .nes file with the board
# `nes` of ztcl::nes (NROM: 32 KB of PRG ROM, 8 KB of CHR ROM), and a
# run in the NES simulator of ztcl, with PNG frames.
#
# The build puts the NES library of the project (`build/nes-lib.tcl`,
# src/target/nes/lib.tcl) before the game script, so game.tcl calls the
# procs of the levels, the sprites, and the tunes. An error of the
# compiler names its line in game.tcl, or in nes-lib.tcl.
#
# The backend is the one of the C64 (gk::c64::backend): a ztcl program
# through GAMEKIT_ZTCL, else the module ztcl::nes of the ztcl inside
# gamekit, when it has one. With no backend, Play plays the preview of
# src/target/nes/export.tcl.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::nes {}

proc gk::nes::backend {} {
    if {[info exists ::env(GAMEKIT_ZTCL)] && [file executable $::env(GAMEKIT_ZTCL)]} {
        return [list program $::env(GAMEKIT_ZTCL)]
    }
    expr {[catch {package require ztcl::nes}] ? "" : "module"}
}

proc gk::nes::available {} {
    expr {[backend] ne ""}
}

proc gk::nes::romName {} {
    set name [string tolower [dict get [gk::files::project] name]]
    regsub -all {[^a-z0-9]+} $name - name
    return build/[string trim $name -].nes
}

# The script of the game: the library, then game.tcl. Writes
# build/nes-lib.tcl and build/chr-map.txt. Gives {script libLines}.
proc gk::nes::script {{text ""}} {
    lassign [lib] libText map
    gk::files::write build/nes-lib.tcl $libText
    gk::files::write build/chr-map.txt "[join $map \n]\n"
    if {$text eq ""} {set text [gk::files::read [dict get [gk::files::project] main]]}
    return [list "$libText\n$text" [llength [split $libText \n]]]
}

# The text of an error of the compiler, with the line in its file.
proc gk::nes::where {msg n} {
    set main [dict get [gk::files::project] main]
    set msg [lindex [split [string trim $msg] \n] 0]
    if {[regexp {^\S*\.nes-script\.tcl:(\d+): (.*)$} $msg -> line rest] || [regexp {^line (\d+): (.*)$} $msg -> line rest]} {
        if {$line > $n} {
            return "line [expr {$line - $n}] of $main: $rest"
        }
        return "line $line of build/nes-lib.tcl: $rest"
    }
    return $msg
}

# Runs `ztcl nes ...` or the runner script in the program Z.
proc gk::nes::zrun {z args} {
    ::exec $z {*}$args 2>@1
}

# Builds the .nes file of the game (TEXT in place of game.tcl when it is
# not ""). Gives {file size}.
proc gk::nes::build {{text ""}} {
    lassign [script $text] s n
    set rel [romName]
    set b [backend]
    switch [lindex $b 0] {
        module {
            if {[catch {ztcl::nes::build $s -board nes} bytes]} {error [where $bytes $n]}
            gk::files::writeBytes $rel $bytes
        }
        program {
            gk::files::write build/.nes-script.tcl $s
            try {
                if {[catch {gk::nes::zrun [lindex $b 1] nes build [gk::files::abs build/.nes-script.tcl] -board nes -o [gk::files::abs $rel]} m]} {
                    error [where [string trim $m] $n]
                }
            } finally {
                file delete [gk::files::abs build/.nes-script.tcl]
            }
        }
        default {error "this build of gamekit has no ztcl::nes: the NES game does not build yet"}
    }
    return [list $rel [file size [gk::files::abs $rel]]]
}

# Runs the game in the NES simulator of ztcl for FRAMES frames, with the
# pad bytes PADS (one for each frame; the last holds). Writes the PNG of
# each frame of SHOTS to build/frame-N.png. Gives the dict of
# ztcl::nes::run, with `shots` as a list of frame and file.
proc gk::nes::run {{frames 120} {pads 0} {shots {}} {text ""}} {
    lassign [script $text] s n
    set b [backend]
    set opts [list -board nes -frames $frames -pads $pads -shots $shots -max-cycles [expr {$frames * 29781 + 100000}]]
    switch [lindex $b 0] {
        module {
            if {[catch {ztcl::nes::run $s {*}$opts} r]} {error [where $r $n]}
            set files {}
            foreach {f png} [dict get $r shots] {
                gk::files::writeBytes build/frame-$f.png $png
                lappend files $f build/frame-$f.png
            }
            dict set r shots $files
        }
        program {
            gk::files::write build/.nes-script.tcl $s
            gk::files::write build/.nes-run.tcl {package require ztcl::nes
set ch [open [lindex $argv 0]]
set s [read $ch]
close $ch
set r [ztcl::nes::run $s {*}[lrange $argv 2 end]]
set files {}
foreach {f png} [dict get $r shots] {
    set o [open [file join [lindex $argv 1] frame-$f.png] wb]
    puts -nonewline $o $png
    close $o
    lappend files $f build/frame-$f.png
}
dict set r shots $files
puts $r
}
            try {
                if {[catch {gk::nes::zrun [lindex $b 1] --allow file,channels,package [gk::files::abs build/.nes-run.tcl] [gk::files::abs build/.nes-script.tcl] [gk::files::abs build] {*}$opts} r]} {
                    error [where [lindex [split [string trim $r] \n] 0] $n]
                }
            } finally {
                file delete [gk::files::abs build/.nes-script.tcl] [gk::files::abs build/.nes-run.tcl]
            }
        }
        default {error "this build of gamekit has no ztcl::nes: the NES game does not run yet"}
    }
    return $r
}
