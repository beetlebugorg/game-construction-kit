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
# does not reload its own write. The time has whole seconds, so a stamp
# made in the second of the change also has the CRC-32 of the file: a
# later change in that second with the same size gives another CRC.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::files {
    variable kinds {sprite sprites .sprite tiles tilesets .tiles level levels .level sound sounds .sound tune music .tune}
    variable stamps {}
    variable listeners {}
}

# The path of REL in the project, with the links and the ".." of REL
# resolved. An absolute REL, or one that resolves outside the project
# folder, is an error, so no proc of the project reads or writes a file
# outside it.
proc gk::files::abs {rel} {
    if {[file pathtype $rel] eq "absolute"} {error "\"$rel\" is outside the project"}
    set root [file normalize $::gk::project]
    set p [file normalize [file join $root $rel]]
    if {[string first $root/ $p] != 0} {error "\"$rel\" is outside the project"}
    return $p
}

# The path relative to the project of PATH. PATH is a path in the project
# or a path relative to it. Resolves the links and the ".." first, and
# is an error when the result is outside the project.
proc gk::files::rel {path} {
    if {$path eq ""} {error "a path is needed"}
    set root [file normalize $::gk::project]
    if {[file pathtype $path] eq "absolute"} {
        set p [file normalize $path]
    } else {
        set p [file normalize [file join $root $path]]
    }
    if {[string first $root/ $p] != 0} {error "\"$path\" is outside the project"}
    return [string range $p [string length $root/] end]
}

proc gk::files::read {rel} {
    set f [open [abs $rel] r]
    fconfigure $f -encoding utf-8
    try {return [::read $f]} finally {close $f}
}

# The project folder must exist. A write after the folder was moved or
# deleted would make it again, so the write is an error instead.
proc gk::files::needRoot {} {
    if {![file isdirectory $::gk::project]} {
        error "the project folder is gone or was moved; open it again to save"
    }
}

proc gk::files::write {rel text} {
    needRoot
    if {[llength [info commands ::gk::undo::before]]} {gk::undo::before}
    set path [abs $rel]
    file mkdir [file dirname $path]
    save $path w $text
    variable stamps
    dict set stamps $rel [stamp $rel]
    if {[llength [info commands ::gk::agent::touched]]} {gk::agent::touched $rel}
}

proc gk::files::readBytes {rel} {
    set f [open [abs $rel] rb]
    try {return [::read $f]} finally {close $f}
}

proc gk::files::writeBytes {rel bytes} {
    needRoot
    set path [abs $rel]
    file mkdir [file dirname $path]
    save $path wb $bytes
}

# Writes DATA to the file PATH through a temp file beside it, then renames
# the temp file over PATH. The file has the old or the new text, never a
# part of each, when a write fails. MODE is w (text) or wb (bytes).
proc gk::files::save {path mode data} {
    set tmp $path.tmp
    try {
        set f [open $tmp $mode]
        try {
            if {$mode eq "w"} {fconfigure $f -encoding utf-8 -translation lf}
            puts -nonewline $f $data
        } finally {close $f}
        file rename -force $tmp $path
    } on error {msg opts} {
        catch {file delete $tmp}
        return -options $opts $msg
    }
}

# The dict of a file, with an error that names the file when the text is
# no dict.
proc gk::files::readDict {rel} {
    set text [read $rel]
    # A line that starts with # is a comment when it is outside a value:
    # `info complete` is false inside a braced or quoted value, so a
    # # line in a value stays.
    set kept ""
    foreach line [split $text \n] {
        if {[string match "#*" [string trimleft $line]] && [info complete $kept]} continue
        append kept $line \n
    }
    set text $kept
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

# The name of the asset REL in the procs of an export: the file name,
# with _ for each character that a proc name cannot have. SEENVAR is a
# dict of the caller, from each name to its file. Two files of one kind
# with the same name are an error, because the second proc replaces the
# first.
proc gk::files::exportName {seenVar rel} {
    upvar 1 $seenVar seen
    regsub -all {[^A-Za-z0-9_]} [file rootname [file tail $rel]] _ id
    if {[info exists seen] && [dict exists $seen $id]} {
        error "[dict get $seen $id] and $rel have the same name in the game ($id): rename one of the files"
    }
    dict set seen $id $rel
    return $id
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

# The stamp of a file: {time size crc}. The crc is "" when the file is
# older than a second, because a new change gives a new time then.
proc gk::files::stamp {rel} {
    set path [abs $rel]
    set now [clock seconds]
    if {![file exists $path]} {return ""}
    set time [file mtime $path]
    return [list $time [file size $path] [expr {$now - $time <= 1 ? [sum $rel] : ""}]]
}

# The CRC-32 of the bytes of a file, or "" when it cannot be read.
proc gk::files::sum {rel} {
    if {[catch {zlib crc32 [readBytes $rel]} crc]} {return ""}
    return $crc
}

# 1 when the file REL with the stamp NEW is not the file of the stamp OLD.
proc gk::files::differs {rel old new} {
    if {[lrange $old 0 1] ne [lrange $new 0 1]} {return 1}
    set crc [lindex $old 2]
    return [expr {$crc ne "" && $crc ne [sum $rel]}]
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
        if {![dict exists $stamps $rel] || [differs $rel [dict get $stamps $rel] $s]} {
            lappend changed $rel
        }
        dict set stamps $rel $s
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

# A line in the log of the app, for the `log` tool. The line breaks of
# TEXT become spaces. A log past 100,000 characters keeps its last 80,000.
proc gk::log {text} {
    variable logtext
    append logtext "[string map {\r\n { } \n { } \r { }} [string trimright $text]]\n"
    if {[string length $logtext] > 100000} {set logtext [string range $logtext end-79999 end]}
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
