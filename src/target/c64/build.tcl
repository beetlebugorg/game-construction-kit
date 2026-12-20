# The C64 target: the build of the game script to a .prg file, a run in
# the 6502 simulator of ztcl, and the export of the sprites as data.
#
# The game script (`game.tcl`, or the `main` of project.gk) is in the
# 6502 subset of Tcl of `ztcl::c64` (docs/modules/c64.md of ztcl). The
# build writes `build/NAME.prg`. The run gives the text of `puts`, the
# writes to the SID, and the cycles of the simulator; it has no picture
# of the screen.
#
# The ztcl of this build of gamekit may have no `ztcl::c64` module.
# Then the target runs a `ztcl` program that has `ztcl c64`: the program
# of the environment variable GAMEKIT_ZTCL, else `ztcl` on the PATH.
#
# The export writes `build/sprites-c64.tcl`: one `ztcl::board::data`
# command for each frame of each C64 sprite, 64 bytes apart from $C000,
# with a comment that names the sprite and the frame. A game script
# pastes the lines it needs. $C000 is in bank 3 of the VIC-II, so a game
# that shows these sprites selects that bank.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::c64 {}

# How the target builds: {module} with ztcl::c64 in this program,
# {exec PROGRAM} with a ztcl program, or {} with none.
proc gk::c64::backend {} {
    variable backend
    if {[info exists backend]} {return $backend}
    if {![catch {package require ztcl::c64}]} {return [set backend module]}
    set progs {}
    if {[info exists ::env(GAMEKIT_ZTCL)]} {lappend progs $::env(GAMEKIT_ZTCL)}
    set found [auto_execok ztcl]
    if {$found ne ""} {lappend progs [lindex $found 0]}
    foreach p $progs {
        if {![catch {exec $p c64 boards} out] && [string match *c64* $out]} {
            return [set backend [list exec $p]]
        }
    }
    return [set backend {}]
}

proc gk::c64::available {} {
    expr {[backend] ne ""}
}

proc gk::c64::noBackend {} {
    error "no ztcl with ztcl::c64: set GAMEKIT_ZTCL to a ztcl program that has \"ztcl c64\""
}

proc gk::c64::script {} {
    set p [gk::files::project]
    return [gk::files::read [dict get $p main]]
}

proc gk::c64::prgName {} {
    set name [string tolower [dict get [gk::files::project] name]]
    regsub -all {[^a-z0-9]+} $name - name
    return build/[string trim $name -].prg
}

# Builds the .prg file. Gives {file size}.
proc gk::c64::build {} {
    set rel [prgName]
    set b [backend]
    switch [lindex $b 0] {
        module {
            set bytes [ztcl::c64::build [script] -board c64]
            gk::files::writeBytes $rel $bytes
        }
        exec {
            file mkdir [gk::files::abs build]
            exec [lindex $b 1] c64 build [gk::files::abs [dict get [gk::files::project] main]] -o [gk::files::abs $rel]
        }
        default noBackend
    }
    return [list $rel [file size [gk::files::abs $rel]]]
}

# Runs the game script in the simulator. Gives a dict: `out` (the text
# of the screen), `sid` (the writes: cycle register value), `status`,
# and `cycles` when the backend gives them.
proc gk::c64::run {{max_cycles 2000000}} {
    set b [backend]
    switch [lindex $b 0] {
        module {
            return [ztcl::c64::run [script] -board c64 -max-cycles $max_cycles]
        }
        exec {
            set file [gk::files::abs [dict get [gk::files::project] main]]
            set status ok
            if {[catch {exec [lindex $b 1] c64 run $file -sid -max-cycles $max_cycles} text opts]} {
                set code [lindex [dict get $opts -errorcode] end]
                set status [expr {$code == 3 ? "cycle limit" : "error"}]
            }
            set out {}
            set sid {}
            foreach line [split $text \n] {
                if {[regexp {^sid (\d+) \$([0-9a-f]+) \$([0-9a-f]+)$} $line -> cyc reg val]} {
                    lappend sid [list $cyc 0x$reg 0x$val]
                } else {
                    lappend out $line
                }
            }
            set cycles [expr {[llength $sid] ? [lindex $sid end 0] : "-"}]
            return [dict create out [join $out \n] sid $sid status $status cycles $cycles]
        }
    }
    noBackend
}

# The text of the export of the C64 sprites.
proc gk::c64::exportText {} {
    set addr 0xC000
    set out "# The sprites of the project, from gamekit. Each frame is 64 bytes.\n"
    foreach rel [gk::files::assets sprite] {
        set d [gk::sprite::load $rel]
        if {[gk::sprite::target $d] ne "c64"} continue
        set i 0
        foreach f [gk::sprite::frames $d] {
            binary scan [gamekit::sprite encode [dict get $d format] $f] cu* bytes
            append out "# [file rootname [file tail $rel]] frame $i: pointer [expr {($addr & 0x3fff) / 64}]\n"
            append out "ztcl::board::data [format 0x%04X $addr] {$bytes}\n"
            incr addr 64
            incr i
        }
    }
    return $out
}

proc gk::c64::export {} {
    gk::files::write build/sprites-c64.tcl [exportText]
    return build/sprites-c64.tcl
}
