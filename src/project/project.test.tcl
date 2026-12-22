# Tests of the project files: the template for the agent program, the
# poll of the changes, and the exports of the targets.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

test template-files {
    list [file exists [gk::files::abs CLAUDE.md]] [file exists [gk::files::abs .mcp.json]] [file exists [gk::files::abs .gamekit/bridge]]
} {1 1 1}

# A CLAUDE.md of an earlier gamekit gets the new text; a CLAUDE.md
# that a person wrote stays.
test template-claude-md-update {
    set now [gk::files::read CLAUDE.md]
    set oldText "# This project\n\nAn old text of gamekit.\n"
    set mine "# My notes\n\nKeep this.\n"
    set keep $::gk::template::old
    lappend ::gk::template::old [zlib crc32 $oldText]
    try {
        gk::files::write CLAUDE.md $oldText
        gk::template::setup
        set a [expr {[gk::files::read CLAUDE.md] eq $now}]
        gk::files::write CLAUDE.md $mine
        gk::template::setup
        set b [expr {[gk::files::read CLAUDE.md] eq $mine}]
    } finally {
        set ::gk::template::old $keep
        gk::files::write CLAUDE.md $now
    }
    list $a $b [expr {[zlib crc32 [encoding convertto utf-8 $now]] in $keep}]
} {1 1 1}

test template-mcp-json {
    package require ztcl::json
    dict get [ztcl::json parse [gk::files::read .mcp.json]] mcpServers gamekit args
} {--mcp .}

# A CLAUDE.md with the text of the other target is rewritten for this target.
test template-claude-md-other-target {
    set now [gk::files::read CLAUDE.md]
    set nes [string map [list TARGET NES] $::gk::template::claude_md]
    try {
        gk::files::write CLAUDE.md $nes
        gk::template::setup
        set a [expr {[gk::files::read CLAUDE.md] eq $now}]
    } finally {
        gk::files::write CLAUDE.md $now
    }
    list $a
} {1}

test template-claude-md {
    string match "*Commodore 64*selection*" [gk::files::read CLAUDE.md]
} 1

test project-dict {
    dict get [gk::files::project] target
} c64

test files-assets {
    list [gk::files::assets level] [gk::files::kindOf x/y.tiles] [gk::files::kindOf game.tcl]
} {levels/garden-1.level tiles {}}

test files-poll {
    gk::files::snapshot
    after 1100
    set f [open [gk::files::abs sounds/zap.sound] a]
    puts $f "notes {louder}"
    close $f
    set changed [gk::files::poll]
    list $changed [gk::files::poll]
} {sounds/zap.sound {}}

test files-not-a-dict {
    gk::files::write sounds/bad.sound "chip sid wave"
    set r [catch {gk::sound::load sounds/bad.sound} msg]
    file delete [gk::files::abs sounds/bad.sound]
    list $r $msg
} {1 {sounds/bad.sound is not a Tcl dict}}

test nes-export {
    gk::test::in $gk::test::nesdir {
        set text [gk::nes::export]
        set f [open [gk::files::abs build/lantern-keep.nes] rb]
        set rom [read $f]
        close $f
        binary scan $rom a4cucu magic prg chr
        list $magic $prg $chr [string length $rom] [string match "build/lantern-keep.nes: 21 tiles*" $text]
    }
} [list NES\x1a 1 1 24592 1]

test c64-export {
    set rel [lindex [gk::c64::export] 0]
    set text [gk::files::read $rel]
    list $rel [regexp -all {ztcl::board::data 0x} $text] [string match "*ztcl::board::data 0xC000 \{*" $text]
} {build/sprites-c64.tcl 3 1}

test c64-build {
    if {![gk::c64::available]} {
        set r skipped
    } else {
        lassign [gk::c64::build] rel size
        set r [list $rel [expr {$size > 100}]]
    }
} [expr {[gk::c64::available] ? {build/comet-garden.prg 1} : "skipped"}]

test c64-run {
    if {![gk::c64::available]} {
        set r skipped
    } else {
        set out [gk::c64::run]
        set r [list [string match "comet garden*press fire*" [string trim [dict get $out out]]] [expr {[llength [dict get $out sid]] > 4}]]
    }
} [expr {[gk::c64::available] ? {1 1} : "skipped"}]

# A relative script path is in the folder of the process, also when $PWD
# names another folder: the run step of zig build and the lander start
# the program in a worktree with the PWD of the person's tree, and the
# tests then came from the wrong tree.
test script-path-real-folder {
    set here [gk::test::tempdir]
    set there [gk::test::tempdir]
    foreach {dir word} [list $here here $there there] {
        set ch [open [file join $dir probe.tcl] w]
        puts $ch "puts $word; exit 0"
        close $ch
    }
    set old [pwd]
    cd $here
    try {
        set out [exec env PWD=$there $::gk::exe --script probe.tcl 2>@1]
    } finally {
        cd $old
    }
    string trim $out
} here

# A path that leaves the project folder, by ".." or by an absolute
# path, is an error in each tool, and no file is written outside it.
test files-stay-in-project {
    set outside [file join [file dirname [file normalize $::gk::project]] escape-test.tune]
    file delete $outside
    set tune [catch {gk::bridge::call tune {path music/../../escape-test.tune action make}} m1]
    set level [catch {gk::bridge::call level {path /etc/passwd action fill x 0 y 0 key G}} m2]
    set read [catch {gk::files::read $outside} m3]
    set wrote [file exists $outside]
    file delete $outside
    list $tune $level $read $wrote [string match "*outside the project*" $m1] [string match "*outside the project*" $m3]
} {1 1 1 0 1 1}

# A write into a project folder that is gone is an error, and the folder
# is not made again.
test files-root-gone {
    set saved $::gk::project
    set ::gk::project [file join [file dirname [file normalize $saved]] gone-[pid]]
    set e [catch {gk::files::write sprites/x.sprite "hi\n"} m]
    set made [file isdirectory $::gk::project]
    set ::gk::project $saved
    list $e $made [string match "*gone or was moved*" $m]
} {1 0 1}

# An empty path is an error that says a path is needed.
test files-rel-empty {
    list [catch {gk::files::rel ""} m] [string match "*a path is needed*" $m]
} {1 1}

# A line of the undo that writes a file makes the next poll report it.
test undo-oops-poll {
    set before [gk::files::read sounds/jump.sound]
    gk::files::poll
    gk::undo::checkpoint
    gk::files::write sounds/jump.sound "chip sid wave noise freq 100\n"
    gk::files::poll
    gk::undo::oops
    set changed [gk::files::poll]
    list [expr {"sounds/jump.sound" in $changed}] [expr {[gk::files::read sounds/jump.sound] eq $before}]
} {1 1}

# A step of undo for each second of writes: a write within a second of the
# last checkpoint takes none, so the time of the last one does not move.
test undo-group-by-checkpoint {
    set keep [expr {[info exists ::gk::undo::checked] ? $::gk::undo::checked : 0}]
    set ::gk::undo::checked [expr {[clock milliseconds] - 500}]
    set fake $::gk::undo::checked
    gk::undo::before
    set quick [expr {$::gk::undo::checked eq $fake}]
    set ::gk::undo::checked [expr {[clock milliseconds] - 1500}]
    set old [set ::gk::undo::checked]
    gk::undo::before
    set late [expr {$::gk::undo::checked ne $old}]
    set ::gk::undo::checked $keep
    list $quick $late
} {1 1}

test files-rel-inside {
    list [gk::files::rel music/x.tune] [gk::files::rel music/../levels/a.level] [gk::files::rel [file join $::gk::project levels a.level]]
} {music/x.tune levels/a.level levels/a.level}

# A # line inside a braced value is part of the value; a # line between
# the entries of the dict is a comment.
test files-dict-comments {
    set rel comments-test.txt
    gk::files::write $rel "# top comment\nname demo\nnote {\n# inside the value\nline two\n}\n"
    set d [gk::files::readDict $rel]
    file delete [gk::files::abs $rel]
    list [dict get $d name] [string match "*\n# inside the value\n*" [dict get $d note]] [dict exists $d top]
} {demo 1 0}

# A write that fails before the new text is complete leaves the old text
# in the file: the temp file of the write cannot be opened here.
test files-write-keeps-old {
    set rel write-test.txt
    gk::files::write $rel old-text
    file mkdir [gk::files::abs $rel.tmp]
    set failed [catch {gk::files::write $rel new-text} m]
    set kept [gk::files::read $rel]
    file delete [gk::files::abs $rel.tmp]
    file delete [gk::files::abs $rel]
    list $failed $kept
} {1 old-text}
# The .mcp.json of an earlier gamekit gets the new command path; a
# file with another change stays.
test template-mcp-json-moved {
    package require ztcl::json
    gk::test::in [gk::test::project c64] {
        set keep $::gk::exe
        try {
            set ::gk::exe /old/path/ztk
            gk::files::write .mcp.json [gk::template::mcpJson]
            set ::gk::exe /new/path/ztk
            gk::template::setup
            dict get [ztcl::json parse [gk::files::read .mcp.json]] mcpServers gamekit command
        } finally {
            set ::gk::exe $keep
        }
    }
} /new/path/ztk

# Waits for MS milliseconds. A single `after` can return early while
# the window of the app has events, so this loops on the clock.
proc gk::test::pause {ms} {
    set end [expr {[clock milliseconds] + $ms}]
    while {[clock milliseconds] < $end} {after 10}
}

# Two checkpoints in 1.2 s of edits: the second write is more than a
# second after the first checkpoint, so it does not join the first.
test undo-one-step-per-second {
    gk::test::in [gk::test::project c64] {
        set ::gk::undo::stack {}
        set ::gk::undo::checked 0
        gk::files::write game.tcl "# one\n"
        gk::test::pause 600
        gk::files::write game.tcl "# two\n"
        gk::test::pause 600
        gk::files::write game.tcl "# three\n"
        llength $::gk::undo::stack
    }
} 2

# A failed restore leaves the step on the stack.
test undo-oops-keeps-step-on-error {
    gk::test::in [gk::test::project c64] {
        set ::gk::undo::stack {}
        set ::gk::undo::checked 0
        set pj [gk::files::abs project.gk]
        set keep [gk::files::read project.gk]
        gk::undo::checkpoint
        gk::files::write game.tcl "# changed\n"
        gk::files::write project.gk "$keep\n# changed\n"
        # The temp file of the write cannot be made, so the restore fails.
        file mkdir $pj.tmp
        try {
            set err [catch {gk::undo::oops}]
        } finally {
            file delete $pj.tmp
        }
        list $err [llength $::gk::undo::stack]
    }
} {1 1}

# A file that cannot be read at a checkpoint is not deleted by oops.
test undo-unreadable-kept {
    gk::test::in [gk::test::project c64] {
        set ::gk::undo::stack {}
        set ::gk::undo::checked 0
        set path [gk::files::abs game.tcl]
        file attributes $path -permissions 0000
        try {
            gk::undo::checkpoint
        } finally {
            file attributes $path -permissions 0644
        }
        gk::undo::oops
        file exists $path
    }
} 1

# A demo copy that fails part way leaves no asset, so the next start
# makes the demo again.
test sample-make-rolls-back {
    set d [gk::test::tempdir]
    gk::test::in $d {
        file mkdir [gk::files::abs sprites]
        file attributes [gk::files::abs sprites] -permissions 0555
        try {
            set failed [catch {gk::sample::make c64}]
        } finally {
            file attributes [gk::files::abs sprites] -permissions 0755
        }
        list $failed [llength [gk::files::all]]
    }
} {1 0}

# A failed write of the selection file is logged.
test selection-write-error-logged {
    gk::test::in [gk::test::project c64] {
        set keep [gk::sel::get]
        set dir [gk::files::abs .gamekit]
        file mkdir $dir
        file attributes $dir -permissions 0555
        try {
            gk::sel::put {editor test file game.tcl}
        } finally {
            file attributes $dir -permissions 0755
            set ::gk::sel::current $keep
        }
        string match "*cannot write .gamekit/selection.txt*" $::gk::logtext
    }
} 1

# A change from outside in the second of the last write, with the same
# size, is a change. A write of the app is not.
test files-poll-same-second {
    gk::test::in [gk::test::project c64] {
        gk::files::snapshot
        set r {}
        foreach n {1 2 3} {
            gk::files::write game.tcl "cccc$n"
            lappend r [gk::files::poll]
            set f [open [gk::files::abs game.tcl] w]
            puts -nonewline $f "dddd$n"
            close $f
            lappend r [gk::files::poll] [gk::files::poll]
        }
        set r
    }
} {{} game.tcl {} {} game.tcl {} {} game.tcl {}}

# A message is one line of the log, and a log past the cap keeps 80,000
# characters.
test log-lines-cap {
    set keep $::gk::logtext
    set ::gk::logtext ""
    gk::log "two\nlines\n"
    set r [list $::gk::logtext]
    set ::gk::logtext [string repeat x 99999]
    gk::log end
    lappend r [string length $::gk::logtext] [string range $::gk::logtext end-4 end]
    set ::gk::logtext $keep
    set r
} [list "two lines\n" 80000 "xend\n"]

# The file of the selection says when nothing is selected: after a clear,
# and in a project that opens.
test selection-file-cleared {
    gk::test::in [gk::test::project c64] {
        set keep [gk::sel::get]
        try {
            gk::sel::put {editor test file game.tcl}
            set a [lindex [split [gk::files::read .gamekit/selection.txt] \n] 0]
            gk::sel::clear
            set b [string trim [gk::files::read .gamekit/selection.txt]]
            gk::files::write .gamekit/selection.txt "game.tcl: old\n"
            gk::template::setup
            list $a $b [string trim [gk::files::read .gamekit/selection.txt]]
        } finally {
            set ::gk::sel::current $keep
        }
    }
} {{game.tcl: test} {nothing is selected} {nothing is selected}}

# Two files of a kind whose names differ only in - and _ have the same
# proc in the game: the export names the two files. Files of another kind,
# and files that are not in the game of the target, do not clash.
test export-same-name {
    set r {}
    foreach {target lib} {c64 gk::c64::library nes gk::nes::lib} {
        foreach kind {sprite level sound tune} {
            # The demo maze has the C64 character set that a level needs.
            gk::test::in [gk::test::project [expr {"$target $kind" eq "c64 level" ? "maze" : $target}]] {
                set chip [expr {$target eq "c64" ? "sid" : "apu"}]
                switch $kind {
                    sound {gk::sound::save sounds/a.sound [gk::sound::new $chip]}
                    tune {gk::tune::save music/a.tune [gk::tune::make $chip calm]}
                    level {
                        if {$target eq "c64"} {gk::level::save levels/a.level [dict replace [gk::level::new side 10 10] tileset walls]}
                    }
                }
                # The first asset of the kind that is in the game.
                foreach rel [gk::files::assets $kind] {
                    set ext [file extension $rel]
                    set dir [file dirname $rel]
                    file copy [gk::files::abs $rel] [gk::files::abs $dir/zz-1$ext]
                    set one [catch $lib]
                    file copy [gk::files::abs $rel] [gk::files::abs $dir/zz_1$ext]
                    set two [catch $lib m]
                    file delete [gk::files::abs $dir/zz-1$ext] [gk::files::abs $dir/zz_1$ext]
                    if {$one || $two} break
                }
                lappend r [list $one $two [string match "$dir/zz-1$ext and $dir/zz_1$ext have the same name in the game (zz_1)*" $m]]
            }
        }
    }
    gk::test::in [gk::test::project nes] {
        gk::sprite::save sprites/zz-1.sprite [gk::sprite::new c64multi]
        file copy [gk::files::abs sprites/zz-1.sprite] [gk::files::abs sprites/zz_1.sprite]
        lappend r [catch gk::nes::lib]
    }
    set r
} {{0 1 1} {0 1 1} {0 1 1} {0 1 1} {0 1 1} {0 1 1} {0 1 1} {0 1 1} 0}
