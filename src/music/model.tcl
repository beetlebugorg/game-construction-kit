# The model of the tunes, with no UI.
#
# A tune file (`music/NAME.tune`) is a dict: `chip` (sid or apu),
# `name`, `description` (the words of the person), `bpm` (beats a
# minute; a beat is 4 steps), `steps` (the length of the tune), and
# `tracks`. A track is a dict: `name`, `sound` (the parameters of a
# sound of the chip, as in a .sound file, with no freq), and `notes`, a
# flat list of STEP NOTE LENGTH: the note `C4`, `F#3`, and so on (A4 is
# 440 Hz) plays from STEP for LENGTH steps. A SID tune has at most 3
# tracks (the 3 voices of the chip), an APU tune at most 4 (pulse1,
# pulse2, triangle, noise: the channel of the sound of the track). A
# voice plays one note at a time, so a new note cuts the one before.
#
# `wav` gives each note to `gamekit::sound mix` as a sound with the
# frequency of the note and the length of the note (gate_ms on the SID,
# duration_ms on the APU). `make` writes a short tune for a mood from a
# chord progression and a scale, with no random numbers, so the same
# words give the same song. `exportC64` gives the text of a C64 game
# script: a list of 2 numbers for each step and voice (the frequency,
# and 1 for a new note, 2 for a release, 0 to hold), which the 6502
# subset keeps as a table, and the procs that play it with
# `ztcl::board::sid`.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::tune {
    variable names {C C# D D# E F F# G G# A A# B}
    variable moods {happy sad spooky fast calm}
    # The sounds of the tracks of a new tune.
    variable sid_tracks {
        {name Tune sound {wave pulse pw 1024 attack 0 decay 6 sustain 9 release 4} notes {}}
        {name Bass sound {wave triangle attack 0 decay 8 sustain 10 release 3} notes {}}
        {name Drums sound {wave noise attack 0 decay 5 sustain 0 release 3} notes {}}
    }
    variable apu_tracks {
        {name Tune sound {channel pulse1 duty 2 constant 0 envelope 6 volume 15} notes {}}
        {name Harmony sound {channel pulse2 duty 1 constant 0 envelope 4 volume 10} notes {}}
        {name Bass sound {channel triangle} notes {}}
        {name Drums sound {channel noise noise_period 6 constant 0 envelope 2 volume 12} notes {}}
    }
}

proc gk::tune::new {chip} {
    variable sid_tracks
    variable apu_tracks
    if {$chip ni {sid apu}} {error "chip must be sid or apu"}
    dict create chip $chip name Untitled description {} bpm 120 steps 32 \
        tracks [expr {$chip eq "apu" ? $apu_tracks : $sid_tracks}]
}

proc gk::tune::load {rel} {
    set d [gk::files::readDict $rel]
    if {![dict exists $d chip]} {dict set d chip sid}
    foreach {k v} {bpm 120 steps 32 tracks {}} {
        if {![dict exists $d $k]} {dict set d $k $v}
    }
    # The notes as a plain list, with no line breaks of the file.
    set tracks {}
    foreach t [dict get $d tracks] {
        if {[dict exists $t notes]} {dict set t notes [list {*}[dict get $t notes]]} else {dict set t notes {}}
        lappend tracks $t
    }
    dict set d tracks $tracks
    return $d
}

proc gk::tune::text {d} {
    set out ""
    foreach k {chip name description bpm steps} {
        if {[dict exists $d $k]} {append out "[list $k] [list [dict get $d $k]]\n"}
    }
    append out "tracks \{\n"
    foreach t [dict get $d tracks] {
        append out "    \{\n"
        foreach k {name sound} {append out "        [list $k] [list [dict get $t $k]]\n"}
        append out "        notes \{"
        set i 0
        foreach {s n l} [dict get $t notes] {
            append out [expr {$i % 8 == 0 ? "\n            " : "  "}] "$s $n $l"
            incr i
        }
        append out [expr {$i ? "\n        \}\n" : "\}\n"}] "    \}\n"
    }
    append out "\}\n"
    return $out
}

proc gk::tune::save {rel d} {
    gk::files::write $rel [text $d]
}

# The number of a note name (MIDI: C4 is 60, A4 is 69), or an error.
proc gk::tune::number {note} {
    variable names
    if {![regexp {^([A-Ga-g])(#?)([0-7])$} $note -> l sharp oct]} {
        error "bad note \"$note\": a note is a letter A to G, maybe #, and an octave 0 to 7, as C4 or F#3"
    }
    set i [lsearch -exact $names [string toupper $l]$sharp]
    if {$i < 0} {error "bad note \"$note\": E and B have no #"}
    return [expr {12 * ($oct + 1) + $i}]
}

proc gk::tune::name {num} {
    variable names
    return [lindex $names [expr {$num % 12}]][expr {$num / 12 - 1}]
}

proc gk::tune::hz {note} {
    expr {440.0 * pow(2, ([number $note] - 69) / 12.0)}
}

# The length of a step in milliseconds.
proc gk::tune::stepMs {d} {
    expr {60000.0 / [dict get $d bpm] / 4}
}

# The problems of a tune, in plain words; none for a good tune.
proc gk::tune::check {d} {
    set out {}
    set chip [dict get $d chip]
    if {$chip ni {sid apu}} {return [list "chip must be sid or apu"]}
    set bpm [dict get $d bpm]
    if {![string is double -strict $bpm] || $bpm < 40 || $bpm > 300} {lappend out "the speed (bpm) must be 40 to 300"}
    set steps [dict get $d steps]
    if {![string is integer -strict $steps] || $steps < 1 || $steps > 256} {
        lappend out "the length (steps) must be 1 to 256"
        set steps 256
    }
    set max [expr {$chip eq "sid" ? 3 : 4}]
    if {[llength [dict get $d tracks]] > $max} {lappend out "a [string toupper $chip] tune has at most $max tracks"}
    if {![llength [dict get $d tracks]]} {lappend out "the tune has no track"}
    set k 0
    foreach t [dict get $d tracks] {
        incr k
        if {[catch {gamekit::sound check [dict merge [dict get $t sound] [list chip $chip]]} msg]} {
            lappend out "track $k: $msg"
        }
        set notes [dict get $t notes]
        if {[llength $notes] % 3} {
            lappend out "track $k: the notes must be STEP NOTE LENGTH"
            continue
        }
        set end -1
        foreach {s n l} [lsort -stride 3 -dictionary -index 0 $notes] {
            if {![string is integer -strict $s] || $s < 0 || $s >= $steps} {lappend out "track $k: step $s is outside the tune"; continue}
            if {![string is integer -strict $l] || $l < 1 || $s + $l > $steps} {lappend out "track $k: the note at step $s is too long"}
            if {[catch {number $n} msg]} {lappend out "track $k: $msg"}
            if {$s < $end} {lappend out "track $k: two notes at once at step $s"}
            if {[string is integer -strict $l]} {set end [expr {max($end, $s + $l)}]}
        }
    }
    return $out
}

# The events of `gamekit::sound mix`: one for each note.
proc gk::tune::events {d} {
    set chip [dict get $d chip]
    set ms [stepMs $d]
    set out {}
    foreach t [dict get $d tracks] {
        set snd [dict merge [dict get $t sound] [list chip $chip]]
        set notes [lsort -stride 3 -integer -index 0 [dict get $t notes]]
        set n [expr {[llength $notes] / 3}]
        for {set i 0} {$i < $n} {incr i} {
            lassign [lrange $notes [expr {$i * 3}] [expr {$i * 3 + 2}]] s note l
            set f [hz $note]
            set e [dict merge $snd [list freq [format %.2f $f]]]
            if {$chip eq "sid"} {
                dict set e gate_ms [format %.1f [expr {$l * $ms}]]
                if {[dict exists $snd freq_end] && [dict get $snd freq_end] > 0} {
                    set f0 [expr {[dict exists $snd freq] ? [dict get $snd freq] : 440.0}]
                    dict set e freq_end [format %.2f [expr {min(3995.0, [dict get $snd freq_end] * $f / $f0)}]]
                }
            } else {
                dict set e duration_ms [format %.1f [expr {$l * $ms}]]
            }
            # The next note of the voice cuts this one.
            set cut 10000
            if {$i + 1 < $n} {set cut [expr {([lindex $notes [expr {$i * 3 + 3}]] - $s) * $ms}]}
            lappend out [list [expr {$s * $ms}] $cut $e]
        }
    }
    return $out
}

proc gk::tune::wav {d {rate 44100}} {
    set n [llength [dict get $d tracks]]
    gamekit::sound mix [expr {$n > 1 ? 1.5 / $n : 0.8}] [events $d] $rate
}

# The length of the tune in milliseconds, with no tail.
proc gk::tune::duration {d} {
    expr {[dict get $d steps] * [stepMs $d]}
}

# Puts a note on a track at a step, LEN steps long. A note of the
# track that it overlaps goes away (a voice plays one note at a time).
proc gk::tune::putNote {d track step note {len 1}} {
    number $note
    if {$step < 0 || $step >= [dict get $d steps]} {error "step $step is outside the tune"}
    if {$len < 1} {error "the length must be 1 or more"}
    set tracks [dict get $d tracks]
    set t [lindex $tracks $track]
    if {$t eq ""} {error "no track [expr {$track + 1}]"}
    set end [expr {min($step + $len, [dict get $d steps])}]
    set keep {}
    foreach {s n l} [dict get $t notes] {
        if {$s < $end && $s + $l > $step} continue
        lappend keep $s $n $l
    }
    lappend keep $step $note [expr {$end - $step}]
    dict set t notes [lsort -stride 3 -integer -index 0 $keep]
    lset tracks $track $t
    dict set d tracks $tracks
    return $d
}

# The track of a number from 0, or the error of a track that is not in the tune.
proc gk::tune::trackAt {d track} {
    set tracks [dict get $d tracks]
    if {$track < 0 || $track >= [llength $tracks]} {error "no track [expr {$track + 1}]"}
    return [lindex $tracks $track]
}

# Takes away the note of a track that plays at a step.
proc gk::tune::takeNote {d track step} {
    set tracks [dict get $d tracks]
    set t [trackAt $d $track]
    set keep {}
    foreach {s n l} [dict get $t notes] {
        if {$step >= $s && $step < $s + $l} continue
        lappend keep $s $n $l
    }
    dict set t notes $keep
    lset tracks $track $t
    dict set d tracks $tracks
    return $d
}

# The note of a track at a step: {STEP NOTE LENGTH}, or "".
proc gk::tune::noteAt {d track step} {
    foreach {s n l} [dict get [trackAt $d $track] notes] {
        if {$step >= $s && $step < $s + $l} {return [list $s $n $l]}
    }
    return ""
}

# A tune for a mood: happy, sad, spooky, fast, or calm. Four bars (64
# steps) of a chord progression, one chord a bar: the tune walks the notes of the chord
# and the scale, the bass plays the root, and the drums keep the beat.
proc gk::tune::make {chip mood} {
    variable moods
    # bpm, the scale (semitones from the key), the roots of the 4 chords
    # (degrees of the scale), the shape of the tune (degrees above the
    # root for each half beat), and the key (MIDI).
    switch -- $mood {
        happy {set p {140 {0 2 4 5 7 9 11} {0 3 4 0} {0 2 4 2 0 4 2 4} 60}}
        sad {set p {80 {0 2 3 5 7 8 10} {0 5 3 4} {4 2 0 2 4 4 2 -} 57}}
        spooky {set p {90 {0 1 3 5 6 8 10} {0 1 0 4} {0 2 - 1 0 - 4 -} 57}}
        fast {set p {170 {0 2 3 5 7 8 10} {0 5 6 4} {0 0 2 4 2 4 6 4} 57}}
        calm {set p {70 {0 2 4 7 9} {0 3 4 0} {2 - 4 - 3 - 0 -} 60}}
        default {error "bad mood \"$mood\": must be [join $moods {, }]; or write the notes"}
    }
    lassign $p bpm scale roots shape key
    set d [new $chip]
    dict set d name "[string totitle $mood] song"
    dict set d description "a $mood song"
    dict set d bpm $bpm
    dict set d steps 64
    set sn [llength $scale]
    set deg {{i} {
        upvar 1 scale scale sn sn
        expr {12 * ($i / $sn) + [lindex $scale [expr {$i % $sn}]]}
    }}
    set nt [llength [dict get $d tracks]]
    for {set c 0} {$c < 4} {incr c} {
        set root [lindex $roots $c]
        set at [expr {$c * 16}]
        # The tune: a note each half beat (2 steps), "-" holds.
        set k 0
        foreach s $shape {
            if {$s ne "-"} {
                set len 2
                if {[lindex $shape [expr {$k + 1}]] eq "-"} {set len 4}
                set d [putNote $d 0 [expr {$at + $k * 2}] [name [expr {$key + 12 + [apply $deg [expr {$root + $s}]]}]] $len]
            }
            incr k
        }
        # The bass: the root on each beat, two octaves down.
        set bass [expr {$nt == 4 ? 2 : 1}]
        foreach b {0 4 8 12} {
            set d [putNote $d $bass [expr {$at + $b}] [name [expr {$key - 12 + [apply $deg $root]}]] 3]
        }
        # The harmony of the APU: the third of the chord, held.
        if {$nt == 4} {
            set d [putNote $d 1 $at [name [expr {$key + [apply $deg [expr {$root + 2}]]}]] 15]
        }
        # The drums: a low hit on the beat, a high one between.
        set drums [expr {$nt - 1}]
        foreach {b n} {0 C2 2 C6 4 C2 6 C6 8 C2 10 C6 12 C2 14 C6} {
            if {$mood eq "calm" && $n eq "C6"} continue
            set d [putNote $d $drums [expr {$at + $b}] $n 1]
        }
    }
    return $d
}

# The selection of a click on the grid.
proc gk::tune::describe {sel} {
    set text "track [expr {[dict get $sel track] + 1}], step [dict get $sel step]"
    if {[dict exists $sel note]} {append text ", note [dict get $sel note]"}
    return $text
}

# A name in a comment of the export: a line break would end the comment.
proc gk::tune::oneLine {s} {
    regsub -all {[\r\n]+} $s { }
}

# The C64 player of a tune: the table `tune_ID` and the procs
# `tune_ID_setup` and `tune_ID_play` of the 6502 subset of ztcl::c64.
# The table has 2 numbers for each step and voice: the frequency in Hz
# (whole Hz, as `ztcl::board::sid freq` takes it) and 1 for a new note,
# 2 for a release, or 0 to hold. Gives {text count}: the count of
# numbers of the table.
proc gk::tune::exportC64 {d id} {
    if {[dict get $d chip] ne "sid"} {error "only a SID tune plays on the C64"}
    set steps [dict get $d steps]
    set tracks [lrange [dict get $d tracks] 0 2]
    set table [lrepeat [expr {$steps * 6}] 0]
    set v 0
    foreach t $tracks {
        foreach {s n l} [dict get $t notes] {
            set i [expr {$s * 6 + $v * 2}]
            lset table $i [expr {max(1, min(3995, int(round([hz $n]))))}]
            lset table [expr {$i + 1}] 1
            set e [expr {$s + $l}]
            if {$e < $steps && [lindex $table [expr {$e * 6 + $v * 2 + 1}]] == 0} {
                lset table [expr {$e * 6 + $v * 2 + 1}] 2
            }
        }
        incr v
    }
    set ms [expr {int(round([stepMs $d]))}]
    set out "# The tune \"[oneLine [dict get $d name]]\", from gamekit: $steps steps of $ms ms.\n"
    append out "# Call tune_${id}_setup once, then tune_${id}_play.\n"
    append out "set tune_$id {$table}\n"
    append out "proc tune_${id}_setup {} {\n    ztcl::board::sid volume 15\n"
    set v 1
    foreach t $tracks {
        set snd [dict get $t sound]
        set get {{k def} {upvar 1 snd snd; expr {[dict exists $snd $k] ? [dict get $snd $k] : $def}}}
        append out "    ztcl::board::sid adsr $v [apply $get attack 0] [apply $get decay 9] [apply $get sustain 0] [apply $get release 0]\n"
        append out "    ztcl::board::sid pulse $v [expr {int([apply $get pw 2048])}]\n"
        append out "    ztcl::board::sid wave $v [apply $get wave pulse]\n"
        incr v
    }
    append out "}\nproc tune_${id}_play {} {\n    global tune_$id\n"
    append out "    for {set i 0} {\$i < $steps} {incr i} {\n"
    set v 1
    foreach t $tracks {
        set o [expr {($v - 1) * 2}]
        append out "        set c \[lindex \$tune_$id \[expr {\$i * 6 + [expr {$o + 1}]}\]\]\n"
        append out "        if {\$c > 0} {\n"
        append out "            ztcl::board::sid gate $v 0\n"
        append out "            if {\$c == 1} {\n"
        append out "                ztcl::board::sid freq $v \[lindex \$tune_$id \[expr {\$i * 6 + $o}\]\]\n"
        append out "                ztcl::board::sid gate $v 1\n"
        append out "            }\n        }\n"
        incr v
    }
    append out "        after $ms\n    }\n"
    for {set k 1} {$k < $v} {incr k} {append out "    ztcl::board::sid gate $k 0\n"}
    append out "}\n"
    return [list $out [llength $table]]
}

# The NES table of a tune: the timer of each note of each channel, a
# line for each note. ztcl has no NES board yet (docs/dev/plan.md), so
# a game cannot play it yet.
proc gk::tune::exportNes {d} {
    set out "# The tune \"[oneLine [dict get $d name]]\", from gamekit: [dict get $d steps] steps of [format %.1f [stepMs $d]] ms.\n"
    append out "# channel step length timer (CPU / (16 or 32 * (timer + 1)) Hz)\n"
    foreach t [dict get $d tracks] {
        set ch [expr {[dict exists $t sound channel] ? [dict get $t sound channel] : "pulse1"}]
        set div [expr {$ch eq "triangle" ? 32 : 16}]
        foreach {s n l} [dict get $t notes] {
            set timer [expr {max(0, min(2047, int(round(1789773.0 / ($div * [hz $n])) - 1)))}]
            append out "$ch $s $l $timer\n"
        }
    }
    return $out
}

# Writes the export of each tune: build/music-c64.tcl and
# build/music-nes.txt. Gives the files it wrote.
proc gk::tune::export {} {
    set c64 "# The tunes of the project, from gamekit.\n"
    set nes ""
    array set seen {}
    foreach rel [gk::files::assets tune] {
        set d [load $rel]
        set id [string map {- _} [file rootname [file tail $rel]]]
        regsub -all {[^A-Za-z0-9_]} $id _ id
        if {[info exists seen($id)]} {error "tunes $seen($id) and $rel have the same name in the export"}
        set seen($id) $rel
        if {[dict get $d chip] eq "sid"} {
            append c64 [lindex [exportC64 $d $id] 0]
        } else {
            append nes [exportNes $d]
        }
    }
    gk::files::write build/music-c64.tcl $c64
    gk::files::write build/music-nes.txt $nes
    return {build/music-c64.tcl build/music-nes.txt}
}
