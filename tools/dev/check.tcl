# The checks of `./dev check` and of the lander. Each check is a row of
# `dev::checks`: its name, the globs of the files of its area, and a
# proc that gives a list of faults. `./dev check run -changed REF` runs
# only the checks whose area has a file that differs from REF.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval dev::cmd {}
namespace eval dev::check {}

namespace eval dev {
    # name area text
    variable checks {
        copyright {*.zig *.tcl dev tools/* tests/* assets/*} "each source file has the copyright line and the SPDX line"
        size {src/* tests/* tools/*} "each source file has at most 2,000 lines"
        layers {src/*} "the models and the formats use no Tk command"
        private {*} "no local path, user name, or session link in a tracked file"
        writing {*.md docs/* changes/*} "the docs have no em dash"
        changes {src/*} "a change of src/ has a file in changes/"
        test {*} "zig build test passes"
    }
    variable max_lines 2000
}

# The tracked files, and the new files that git does not ignore.
proc dev::files {} {
    set out [split [string trim [exec git ls-files --cached --others --exclude-standard]] \n]
    lmap f $out {if {[file isfile $f]} {set f} else continue}
}

proc dev::sources {} {
    set out {}
    foreach f [files] {
        if {[string match licenses/* $f] || [string match assets/* $f]} continue
        if {[file extension $f] in {.zig .tcl .cpp} || $f eq "dev"} {lappend out $f}
    }
    return $out
}

proc dev::readFile {f} {
    set ch [open $f r]
    fconfigure $ch -encoding utf-8
    try {return [read $ch]} finally {close $ch}
}

proc dev::check::copyright {} {
    set out {}
    foreach f [dev::sources] {
        set head [join [lrange [split [dev::readFile $f] \n] 0 60] \n]
        if {![string match "*Copyright (c) 2026 Jeremy Collins*" $head]} {lappend out "$f: no copyright line"}
        if {![string match "*SPDX-License-Identifier: GPL-3.0-or-later*" $head]} {lappend out "$f: no SPDX line"}
    }
    # The assets are a separate work: each folder with files has the note
    # LICENSE.txt with the line of CC BY-NC 4.0 (licenses/game-assets.txt).
    set dirs {}
    foreach f [dev::files] {
        if {[string match assets/* $f]} {dict set dirs [file dirname $f] 1}
    }
    foreach d [dict keys $dirs] {
        set top [lindex [file split $d] 0]/[lindex [file split $d] 1]
        set note ""
        foreach c [list $d [file dirname $d] $top] {
            if {[file exists $c/LICENSE.txt]} {set note $c/LICENSE.txt; break}
        }
        if {$note eq "" || ![string match "*SPDX-License-Identifier: CC-BY-NC-4.0*" [dev::readFile $note]]} {
            lappend out "$d: no LICENSE.txt with the SPDX line of CC-BY-NC-4.0"
        }
    }
    return $out
}

proc dev::check::size {} {
    set out {}
    foreach f [dev::sources] {
        set n [llength [split [dev::readFile $f] \n]]
        if {$n > $::dev::max_lines} {lappend out "$f: $n lines, more than $::dev::max_lines"}
    }
    return $out
}

# The models are the files that the MCP server and the tests use with no
# window: they must not call Tk. See docs/dev/architecture.md.
proc dev::check::layers {} {
    set out {}
    set models [concat [glob -nocomplain src/*/model.tcl] [glob -nocomplain src/project/*.tcl] [glob -nocomplain src/target/*/*.tcl]]
    foreach f $models {
        set n 0
        foreach line [split [dev::readFile $f] \n] {
            incr n
            if {[string match "#*" [string trim $line]]} continue
            if {[regexp {\m(ttk::\w+|canvas|winfo|toplevel|bind|ztk::\w+|image create)\M} $line -> word]} {
                lappend out "$f:$n: $word in a model"
            }
        }
    }
    foreach f [glob -nocomplain src/*/*.zig src/*/*/*.zig] {
        # An api.zig is the Tcl side of a model (layer 2), and may put a
        # picture in a photo of ztk.
        if {[file tail $f] eq "api.zig"} continue
        if {[string match "*@import(\"ztk\")*" [dev::readFile $f]]} {lappend out "$f: a model imports ztk"}
    }
    return $out
}

proc dev::check::private {} {
    set out {}
    set pats [list /Users/ /home/ claude.ai/code/session Co-Authored-By "Generated with"]
    foreach f [dev::files] {
        if {[string match licenses/* $f] || [string match *.png $f] || [string match *.bin $f] || $f eq "LICENSE" || $f eq "tools/dev/check.tcl"} continue
        set text [dev::readFile $f]
        foreach p $pats {
            if {[string first $p $text] >= 0} {lappend out "$f: has \"$p\""}
        }
    }
    return $out
}

proc dev::check::writing {} {
    set out {}
    foreach f [dev::files] {
        if {[file extension $f] ne ".md" || [string match licenses/* $f]} continue
        if {[string first — [dev::readFile $f]] >= 0} {lappend out "$f: an em dash"}
    }
    return $out
}

# A branch that changes src/ adds a file to changes/ (changes/README.md).
proc dev::check::changes {} {
    variable ::dev::base
    if {![info exists ::dev::base] || $::dev::base eq ""} {return {}}
    set diff [split [string trim [exec git diff --name-only $::dev::base...HEAD]] \n]
    set src 0
    set entry 0
    foreach f $diff {
        if {[string match src/* $f]} {set src 1}
        if {[string match changes/*.md $f] && $f ne "changes/README.md"} {set entry 1}
    }
    if {$src && !$entry} {return [list "the branch changes src/ and has no file in changes/"]}
    return {}
}

proc dev::check::test {} {
    if {[catch {exec zig build test 2>@1} out]} {
        return [list "zig build test failed:\n[join [lrange [split $out \n] end-30 end] \n]"]
    }
    return {}
}

proc dev::cmd::check {args} {
    set sub [lindex $args 0]
    set args [lrange $args 1 end]
    switch $sub {
        list {
            foreach {name area text} $::dev::checks {dev::say [format "  %-10s %s" $name $text]}
            return 0
        }
        run {
            set ::dev::base ""
            set names {}
            while {[llength $args]} {
                set a [lindex $args 0]
                set args [lrange $args 1 end]
                if {$a eq "-changed"} {
                    set ::dev::base [lindex $args 0]
                    set args [lrange $args 1 end]
                } else {
                    lappend names $a
                }
            }
            return [dev::runChecks $names]
        }
    }
    error "usage: check list | check run ?-changed REF? ?NAME ...?"
}

# Runs the checks; gives 0 when each passes, else 1.
proc dev::runChecks {{names {}}} {
    set changed {}
    if {$::dev::base ne ""} {
        set changed [split [string trim [exec git diff --name-only $::dev::base...HEAD]] \n]
        lappend changed {*}[split [string trim [exec git diff --name-only]] \n]
    }
    set failed 0
    foreach {name area text} $::dev::checks {
        if {[llength $names] && $name ni $names} continue
        if {$::dev::base ne "" && $name ne "changes"} {
            set hit 0
            foreach f $changed {
                foreach g $area {if {[string match $g $f]} {set hit 1}}
            }
            if {!$hit} {
                dev::say [format "skip %-10s no file of its area changed" $name]
                continue
            }
        }
        set faults [dev::check::$name]
        if {[llength $faults]} {
            set failed 1
            dev::say [format "FAIL %-10s %d faults" $name [llength $faults]]
            foreach f [lrange $faults 0 20] {dev::say "     $f"}
        } else {
            dev::say [format "ok   %-10s" $name]
        }
    }
    return $failed
}
