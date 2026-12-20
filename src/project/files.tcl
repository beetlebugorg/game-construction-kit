# The files of a project: paths, reads and writes, the list of the
# assets of each kind, and the poll that finds a change of a file.
#
# A project is a folder. `project.gk` names the game and its target,
# and each asset is a text file in a folder of its kind:
#
#   sprites/NAME.sprite    tilesets/NAME.tiles    levels/NAME.level
#   sounds/NAME.sound      music/NAME.tune
#   game.tcl (the game script of the C64)
#
# Each asset file is a Tcl dict, so the agent program edits it as text.
# The poll compares the modification time and the size of each asset
# every 400 ms, and calls the procs of `gk::files::onchange` with the
# relative path. A write of the app records the new time, so the app
# does not reload its own write.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::files {
    variable kinds {sprite sprites .sprite tiles tilesets .tiles level levels .level sound sounds .sound tune music .tune}
    variable stamps {}
    variable listeners {}
}

proc gk::files::abs {rel} {
    if {[file pathtype $rel] eq "absolute"} {return $rel}
    return [file join $::gk::project $rel]
}

proc gk::files::rel {path} {
    set root [file normalize $::gk::project]/
    set p [file normalize $path]
    if {[string first $root $p] == 0} {return [string range $p [string length $root] end]}
    return $path
}

proc gk::files::read {rel} {
    set f [open [abs $rel] r]
    fconfigure $f -encoding utf-8
    try {return [::read $f]} finally {close $f}
}

proc gk::files::write {rel text} {
    if {[llength [info commands ::gk::undo::before]]} {gk::undo::before}
    set path [abs $rel]
    file mkdir [file dirname $path]
    set f [open $path w]
    fconfigure $f -encoding utf-8 -translation lf
    try {puts -nonewline $f $text} finally {close $f}
    variable stamps
    dict set stamps $rel [stamp $rel]
    if {[llength [info commands ::gk::agent::touched]]} {gk::agent::touched $rel}
}

proc gk::files::readBytes {rel} {
    set f [open [abs $rel] rb]
    try {return [::read $f]} finally {close $f}
}

proc gk::files::writeBytes {rel bytes} {
    set path [abs $rel]
    file mkdir [file dirname $path]
    set f [open $path wb]
    try {puts -nonewline $f $bytes} finally {close $f}
}

# The dict of a file, with an error that names the file when the text is
# no dict.
proc gk::files::readDict {rel} {
    set text [read $rel]
    # Lines that start with # are comments.
    set lines {}
    foreach line [split $text \n] {
        if {[string match "#*" [string trimleft $line]]} continue
        lappend lines $line
    }
    set text [join $lines \n]
    if {[catch {dict size $text}]} {
        error "$rel is not a Tcl dict"
    }
    return $text
}

# The kind of an asset path: sprite, tiles, level, sound, or "".
proc gk::files::kindOf {rel} {
    variable kinds
    foreach {kind dir ext} $kinds {
        if {[file extension $rel] eq $ext} {return $kind}
    }
    return ""
}

# The relative paths of the assets of a kind, sorted.
proc gk::files::assets {kind} {
    variable kinds
    foreach {k dir ext} $kinds {
        if {$k ne $kind} continue
        set out {}
        foreach f [glob -nocomplain -directory [abs $dir] *$ext] {
            lappend out $dir/[file tail $f]
        }
        return [lsort $out]
    }
    error "unknown asset kind \"$kind\""
}

proc gk::files::stamp {rel} {
    set path [abs $rel]
    if {![file exists $path]} {return ""}
    return [list [file mtime $path] [file size $path]]
}

proc gk::files::all {} {
    variable kinds
    set out {}
    foreach {kind dir ext} $kinds {lappend out {*}[assets $kind]}
    if {[file exists [abs game.tcl]]} {lappend out game.tcl}
    if {[file exists [abs project.gk]]} {lappend out project.gk}
    return $out
}

# Records the state of each file, with no call.
proc gk::files::snapshot {} {
    variable stamps
    set stamps {}
    foreach rel [all] {dict set stamps $rel [stamp $rel]}
}

# The files that changed since the last call or snapshot. Each listener
# gets each changed path.
proc gk::files::poll {} {
    variable stamps
    variable listeners
    set changed {}
    set seen {}
    foreach rel [all] {
        dict set seen $rel 1
        set s [stamp $rel]
        if {![dict exists $stamps $rel] || [dict get $stamps $rel] ne $s} {
            dict set stamps $rel $s
            lappend changed $rel
        }
    }
    foreach rel [dict keys $stamps] {
        if {![dict exists $seen $rel]} {
            dict unset stamps $rel
            lappend changed $rel
        }
    }
    foreach rel $changed {
        foreach cmd $listeners {
            if {[catch {{*}$cmd $rel} msg]} {gk::log "reload of $rel: $msg"}
        }
    }
    return $changed
}

proc gk::files::onchange {cmd} {
    variable listeners
    lappend listeners $cmd
}

proc gk::files::watch {} {
    poll
    after 400 gk::files::watch
}

# The project dict of project.gk, with defaults.
proc gk::files::project {} {
    set d {name Untitled target c64 main game.tcl}
    if {[file exists [abs project.gk]]} {
        set d [dict merge $d [readDict project.gk]]
    }
    return $d
}

# A dict as text: one key on each line. A value in `long` goes on its
# own lines, one element on each line, with `indent`.
proc gk::files::formatDict {d {long {}} {indent "    "}} {
    set out {}
    dict for {k v} $d {
        if {$k in $long} {
            append out "$k \{\n"
            foreach item $v {append out "$indent[list $item]\n"}
            append out "\}\n"
        } else {
            append out "[list $k] [list $v]\n"
        }
    }
    return $out
}

namespace eval gk {
    variable logtext {}
}

# A line in the log of the app, for the `log` tool.
proc gk::log {text} {
    variable logtext
    append logtext "$text\n"
    if {[string length $logtext] > 100000} {set logtext [string range $logtext end-80000 end]}
}

# The path of REL in the assets of gamekit (the folder assets/ of the
# source tree, installed as share/gamekit/): the folder of the variable
# GAMEKIT_ASSETS (set by the script tests of zig build test), beside the
# program, in ../share/gamekit/ of its bin folder, or in ../../assets/
# of zig-out/bin.
# Gives "" when no folder has REL.
proc gk::files::asset {rel} {
    set bin [file dirname $::gk::exe]
    set dirs {}
    if {[info exists ::env(GAMEKIT_ASSETS)]} {lappend dirs $::env(GAMEKIT_ASSETS)}
    foreach dir [list {*}$dirs [file join $bin share gamekit] [file join $bin .. share gamekit] [file join $bin .. .. assets]] {
        set p [file join $dir $rel]
        if {[file exists $p]} {return [file normalize $p]}
    }
    return ""
}
