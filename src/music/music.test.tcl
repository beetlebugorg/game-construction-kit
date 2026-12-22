# Tests of the tunes: the model, the WAV of the mix in Zig, the songs of
# the moods, the export to the C64, the MCP tool, and the clicks of the
# Music tab.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

test tune-notes {
    list [gk::tune::number C4] [gk::tune::number A4] [gk::tune::name 61] [format %.1f [gk::tune::hz A4]] \
        [catch {gk::tune::number H2} m] $m
} {60 69 C#4 440.0 1 {bad note "H2": a note is a letter A to G, maybe #, and an octave 0 to 7, as C4 or F#3}}

test tune-put-take {
    set d [gk::tune::new sid]
    set d [gk::tune::putNote $d 0 0 C4 4]
    set d [gk::tune::putNote $d 0 2 E4 2]
    set a [dict get [lindex [dict get $d tracks] 0] notes]
    set d [gk::tune::takeNote $d 0 3]
    list $a [dict get [lindex [dict get $d tracks] 0] notes] [gk::tune::noteAt $d 0 0]
} {{2 E4 2} {} {}}

test tune-check {
    set d [gk::tune::new sid]
    dict set d bpm 999
    set t [lindex [dict get $d tracks] 0]
    dict set t notes {0 C4 4 2 E4 1 40 G4 1 5 Q4 1}
    dict set d tracks [lreplace [dict get $d tracks] 0 0 $t]
    gk::tune::check $d
} {{the speed (bpm) must be 40 to 300} {track 1: two notes at once at step 2} {track 1: bad note "Q4": a note is a letter A to G, maybe #, and an octave 0 to 7, as C4 or F#3} {track 1: step 40 is outside the tune}}

# Each mood gives a good song on both chips, and the WAV is as long as
# the song.
test tune-moods {
    set r {}
    foreach chip {sid apu} {
        foreach mood $gk::tune::moods {
            set d [gk::tune::make $chip $mood]
            set probs [gk::tune::check $d]
            set bytes [gk::tune::wav $d 8000]
            set ms [expr {([string length $bytes] - 44) / 2 / 8.0}]
            lappend r [expr {![llength $probs] && $ms >= [gk::tune::duration $d] - 1 && $ms < [gk::tune::duration $d] + 2500}]
        }
    }
    lappend r [catch {gk::tune::make sid grumpy} m] $m
} {1 1 1 1 1 1 1 1 1 1 1 {bad mood "grumpy": must be happy, sad, spooky, fast, calm; or write the notes}}

test tune-round-trip {
    set d [gk::tune::make sid happy]
    gk::tune::save music/rt.tune $d
    set e [gk::tune::load music/rt.tune]
    file delete [gk::files::abs music/rt.tune]
    list [expr {[dict get $e tracks] eq [dict get $d tracks]}] [dict get $e bpm] [dict get $e name]
} {1 140 {Happy song}}

# The mix plays a note of a SID tune at its pitch: the WAV has sound in
# the time of the note, and none after its release. The default voice of
# a tune rings for about 230 ms after the gate of one step (125 ms), so
# sample 2100 at 8000 Hz is silent.
test tune-wav-quiet-after {
    set d [gk::tune::new sid]
    dict set d steps 8
    dict set d bpm 120
    set d [gk::tune::putNote $d 0 0 A4 1]
    set bytes [gk::tune::wav $d 8000]
    binary scan $bytes x44s* s
    set peak0 0
    foreach x [lrange $s 0 400] {set peak0 [expr {max($peak0, abs($x))}]}
    set tail 0
    foreach x [lrange $s 2100 end] {set tail [expr {max($tail, abs($x))}]}
    list [expr {$peak0 > 1000}] [expr {$tail < 100}]
} {1 1}

test tune-check-bad-step {
    set d [gk::tune::new sid]
    set t [lindex [dict get $d tracks] 0]
    dict set t notes {abc C4 1}
    dict set d tracks [lreplace [dict get $d tracks] 0 0 $t]
    gk::tune::check $d
} {{track 1: step abc is outside the tune}}

test tune-check-nested-overlap {
    set d [gk::tune::new sid]
    set t [lindex [dict get $d tracks] 0]
    dict set t notes {0 C4 8 2 C4 1 4 D4 1}
    dict set d tracks [lreplace [dict get $d tracks] 0 0 $t]
    gk::tune::check $d
} {{track 1: two notes at once at step 2} {track 1: two notes at once at step 4}}

test tune-put-zero-len {
    set d [gk::tune::putNote [gk::tune::new sid] 0 0 C4 4]
    list [catch {gk::tune::putNote $d 0 2 E4 0}] [dict get [lindex [dict get $d tracks] 0] notes]
} {1 {0 C4 4}}

test tune-c64-name-newline {
    set d [gk::tune::new sid]
    dict set d name "x\nset pwned 1"
    set text [lindex [gk::tune::exportC64 $d t] 0]
    expr {[lsearch -regexp [split $text \n] {^set pwned}] < 0}
} 1

test tune-export-dup-id {
    set d [gk::tune::new sid]
    gk::tune::save music/my-song.tune $d
    gk::tune::save music/my_song.tune $d
    set rc [catch {gk::tune::export} msg]
    file delete [gk::files::abs music/my-song.tune] [gk::files::abs music/my_song.tune]
    list $rc [string match {*have the same name*} $msg]
} {1 1}

# An NES tune has no proc in the export for the C64, so its name does not
# clash with the name of a SID tune.
test tune-export-other-chip {
    gk::tune::save music/my-song.tune [gk::tune::new sid]
    gk::tune::save music/my_song.tune [gk::tune::new apu]
    set rc [catch {gk::tune::export} msg]
    file delete [gk::files::abs music/my-song.tune] [gk::files::abs music/my_song.tune]
    list $rc $msg
} {0 {build/music-c64.tcl build/music-nes.txt}}

# The export to the C64 runs in the 6502 simulator and starts the
# notes: the frequency register of A4 (low byte) and the gate of the
# pulse wave. Each write of the SID is {CYCLE REGISTER VALUE}.
test tune-c64-export {
    set d [gk::tune::new sid]
    dict set d steps 4
    dict set d bpm 300
    set d [gk::tune::putNote $d 0 0 A4 2]
    set d [gk::tune::putNote $d 1 2 C3 1]
    lassign [gk::tune::exportC64 $d t] text n
    if {![gk::c64::available]} {
        set r [list $n skipped]
    } else {
        set out [gk::c64::run 3000000 "namespace import ztcl::board::*\n$text\ntune_t_setup\ntune_t_play\nputs done"]
        set sid [dict get $out sid]
        set r [list $n [string trim [dict get $out out]] [expr {[llength [lsearch -all -glob $sid "* 4 65"]] > 0}] [expr {[llength [lsearch -all -glob $sid "* 0 [expr {int(440 * 16777216.0 / 985248) & 255}]"]] > 0}]]
    }
} [expr {[gk::c64::available] ? {24 done 1 1} : {24 skipped}}]

test tune-export-files {
    gk::tune::save music/ex.tune [gk::tune::make sid calm]
    gk::tune::save music/exn.tune [gk::tune::make apu calm]
    set files [gk::tune::export]
    set c64 [gk::files::read build/music-c64.tcl]
    set nes [gk::files::read build/music-nes.txt]
    file delete [gk::files::abs music/ex.tune] [gk::files::abs music/exn.tune]
    list $files [regexp -all {proc tune_ex_play} $c64] [string match "*set tune_ex \{*" $c64] [regexp -all {\ntriangle } $nes]
} {{build/music-c64.tcl build/music-nes.txt} 1 1 16}

# "Play a happy song": the MCP tool makes the file, opens the Music tab,
# and undo takes the file away.
test tune-tool-make {
    set r [lindex [lindex [gk::tools::tune {path music/happy.tune action make mood happy}] 0] 1]
    set tab [gk::app::currentTab]
    set exists [file exists [gk::files::abs music/happy.tune]]
    gk::tuned::stop
    gk::undo::oops
    list [string match "playing music/happy.tune: Happy song,*" $r] $tab $exists [file exists [gk::files::abs music/happy.tune]]
} {1 music 1 0}

# A click on an empty cell puts a note of the track, a drag makes it
# longer, and a click on the note takes it away. Play moves the line.
test tune-editor-clicks {
    gk::tune::save music/ed.tune [gk::tune::new sid]
    gk::app::openFile music/ed.tune
    set gk::tuned::track 0
    set gk::tuned::low 60
    set c $gk::tuned::w.main.view.c
    $c xview moveto 0
    # The row of C5 is 12 rows from the top of 25 (C6 at the top).
    set y [expr {12 * $gk::tuned::ch + 5}]
    set x [expr {$gk::tuned::left + 2 * $gk::tuned::cw + 5}]
    gk::tuned::press $x $y
    gk::tuned::motion [expr {$x + 2 * $gk::tuned::cw}] $y
    gk::tuned::release
    set a [dict get [lindex [dict get [gk::tune::load music/ed.tune] tracks] 0] notes]
    gk::tuned::togglePlay
    set p $gk::tuned::at
    gk::tuned::press $x $y
    gk::tuned::release
    set b [dict get [lindex [dict get [gk::tune::load music/ed.tune] tracks] 0] notes]
    gk::tuned::stop
    file delete [gk::files::abs music/ed.tune]
    list $a $b [expr {$p >= 1}] $gk::tuned::at
} {{2 C5 3} {} 1 -1}

# The button plays and stops: its text and its color say which.
test tune-play-button {
    gk::tune::save music/pb.tune [gk::tune::make sid calm]
    gk::app::openFile music/pb.tune
    set b $gk::tuned::w.main.top.play
    set a [list [$b cget -text] [$b cget -style]]
    gk::tuned::togglePlay
    set p [list [$b cget -text] [$b cget -style]]
    gk::tuned::stop
    set r [list [$b cget -text] [$b cget -style]]
    file delete [gk::files::abs music/pb.tune]
    list $a $p $r
} {{{Play it!} Play.TButton} {Stop! Stop.TButton} {{Play it!} Play.TButton}}

# The preview of a note is 150 ms: one step at 100 beats a minute.
test tune-preview-length {
    set d [gk::tune::new sid]
    set one [gk::tuned::previewTune $d 0 A4]
    list [gk::tune::duration $one] [dict get $one steps] [llength [dict get [lindex [dict get $one tracks] 0] notes]]
} {150.0 1 3}

# A new song draws one column at a time: the steps before SHOWN have
# their notes, and the line sits on the last step shown.
test tune-reveal {
    set d [gk::tune::putNote [gk::tune::new sid] 0 0 A4 1]
    set d [gk::tune::putNote $d 0 3 C5 1]
    gk::tune::save music/rv.tune $d
    gk::app::openFile music/rv.tune
    set c $gk::tuned::w.main.view.c
    set gk::tuned::shown 2
    gk::tuned::draw
    set one [llength [$c find withtag note]]
    gk::tuned::revealStep
    set two [list $gk::tuned::shown $gk::tuned::at]
    gk::tuned::stopReveal
    set all [list $gk::tuned::shown $gk::tuned::at]
    gk::tuned::draw
    set last [llength [$c find withtag note]]
    file delete [gk::files::abs music/rv.tune]
    list $one $two $all $last
} {1 {3 2} {-1 -1} 2}

# The legend names the dashed boxes; the speed says its unit.
test tune-legend-speed {
    gk::tune::save music/lg.tune [gk::tune::new sid]
    gk::app::openFile music/lg.tune
    set w $gk::tuned::w.main
    set r [list [string match "Dashed boxes are the other tracks.*" [$w.info cget -text]] [$w.bar.unit cget -text]]
    file delete [gk::files::abs music/lg.tune]
    set r
} {1 {beats a minute}}

# The grid moves within the notes, and a tune with no track opens with
# the problem of the tune as its message.
test tune-shift-range {
    gk::tune::save music/shift.tune [gk::tune::new sid]
    gk::app::openFile music/shift.tune
    set gk::tuned::low 72
    gk::tuned::shift 12
    gk::tuned::shift 12
    set up $gk::tuned::low
    set gk::tuned::low 24
    gk::tuned::shift -12
    gk::tuned::shift -12
    set r [list $up $gk::tuned::low]
    gk::tuned::stop
    file delete [gk::files::abs music/shift.tune]
    set r
} {84 12}

# A tune with C7 opens at the highest octaves, and Higher does not move
# the grid down. A click on the row over B7 puts no note.
test tune-highest-row {
    gk::tune::save music/high.tune [gk::tune::putNote [gk::tune::new sid] 0 0 C7 1]
    gk::app::openFile music/high.tune
    set gk::tuned::track 0
    gk::tuned::fitTrack
    set a $gk::tuned::low
    gk::tuned::shift 12
    lappend a $gk::tuned::low
    set c $gk::tuned::w.main.view.c
    $c xview moveto 0
    $c yview moveto 0
    set x [expr {$gk::tuned::left + 2 * $gk::tuned::cw + 5}]
    lappend a [gk::tuned::cellAt $x 5] [gk::tuned::cellAt $x [expr {$gk::tuned::ch + 5}]]
    gk::tuned::press $x 5
    gk::tuned::release
    lappend a [dict get [lindex [dict get [gk::tune::load music/high.tune] tracks] 0] notes]
    file delete [gk::files::abs music/high.tune]
    set a
} {84 84 {} {2 B7} {0 C7 1}}

# Play on a tune with no notes stays off and says what to do.
test tune-play-empty {
    gk::tune::save music/none.tune [gk::tune::new sid]
    gk::app::openFile music/none.tune
    set w $gk::tuned::w.main
    gk::tuned::togglePlay
    set r [list $gk::tuned::playing [$w.top.play cget -text] [string match "The tune has no notes yet.*" [$w.info cget -text]]]
    gk::tuned::stop
    file delete [gk::files::abs music/none.tune]
    set r
} {0 {Play it!} 1}

test tune-no-track {
    gk::tune::save music/empty.tune [dict replace [gk::tune::new sid] tracks {}]
    gk::app::openFile music/empty.tune
    set r [list $gk::tuned::path $gk::tuned::problems]
    file delete [gk::files::abs music/empty.tune]
    set r
} {music/empty.tune {{the tune has no track}}}

test tune-no-track-note {
    list [catch {gk::tune::takeNote [gk::tune::new sid] 7 0} m] $m [catch {gk::tune::noteAt [gk::tune::new sid] 9 0} n] $n
} {1 {no track 8} 1 {no track 10}}

# The speed in the box counts when Play is pressed, and it is saved.
test tune-speed-typed {
    gk::tune::save music/speed.tune [gk::tune::new sid]
    gk::app::openFile music/speed.tune
    set gk::tuned::bpm 180
    gk::tuned::togglePlay
    gk::tuned::stop
    set r [dict get [gk::tune::load music/speed.tune] bpm]
    file delete [gk::files::abs music/speed.tune]
    set r
} 180
