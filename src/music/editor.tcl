# The Music tab: the editor of the tunes.
#
# The list at the left has each tune. The big buttons at the top play
# the tune and make a new song for a mood. The track buttons pick the
# track to edit. The grid has a column for each step and a row for each
# note of two octaves; Higher and Lower move the two octaves. The notes
# of the track are full boxes, and the notes of the other tracks are
# empty boxes, so the track does not show by color alone. A click on an
# empty cell puts a note there (and plays it), a drag to the right
# makes it longer, and a click on a note takes it away. The editor
# writes the file at the end of each click.
#
# Play renders the tune (gk::tune::wav) and plays it once with
# ztcl::audio; a line in black and white moves over the grid with it.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::tuned {
    variable w ""
    variable path ""
    variable d {}
    variable files {}
    variable track 0
    # The lowest note of the grid (MIDI), and the size of a cell.
    variable low 60
    variable rows 25
    # The range of low: C0 to C6. The highest note of a tune is B7
    # (gk::tune::number), so with low at C6 the top row has no note.
    variable lowest 12
    variable highest 84
    variable maxNote 107
    variable cw 28
    variable ch 21
    variable drawnHeight 0
    variable left 44
    variable drag {}
    variable playing 0
    variable timer ""
    variable at -1
    variable bpm 120
    variable problems {}
    # The steps that a new song has drawn so far (-1: all), and the timer.
    variable shown -1
    variable revealTimer ""
}

proc gk::tuned::build {w} {
    set ::gk::tuned::w $w
    ttk::frame $w
    ttk::frame $w.side
    listbox $w.side.list -width 18 -exportselection 0 -activestyle none
    bind $w.side.list <<ListboxSelect>> gk::tuned::pick
    ttk::menubutton $w.side.new -text "New" -menu $w.side.new.m
    menu $w.side.new.m -tearoff 0
    $w.side.new.m add command -label "SID tune (C64)" -command {gk::tuned::create sid}
    $w.side.new.m add command -label "APU tune (NES)" -command {gk::tuned::create apu}
    pack $w.side.new -side bottom -fill x -padx 4 -pady 4
    pack $w.side.list -side top -fill both -expand 1 -padx 4 -pady 4

    ttk::frame $w.main
    ttk::frame $w.main.top
    ttk::style configure Play.TButton -font [gk::theme::font title] -padding {18 12} \
        -foreground [gk::theme::color canvas] -background [gk::theme::color go]
    ttk::style map Play.TButton -background [list active [gk::theme::color go] pressed [gk::theme::color go]]
    ttk::style configure Stop.TButton -font [gk::theme::font title] -padding {18 12} \
        -foreground [gk::theme::color canvas] -background [gk::theme::color stop]
    ttk::style map Stop.TButton -background [list active [gk::theme::color stop] pressed [gk::theme::color stop]]
    ttk::button $w.main.top.play -text "Play it!" -style Play.TButton -command gk::tuned::togglePlay
    ttk::label $w.main.top.l -text "Make a song:"
    pack $w.main.top.play -side left -padx {0 16}
    pack $w.main.top.l -side left -padx 4
    foreach mood $::gk::tune::moods {
        ttk::button $w.main.top.$mood -text [string totitle $mood] -style Big.TButton -command [list gk::tuned::make $mood]
        pack $w.main.top.$mood -side left -padx 2
    }

    ttk::label $w.main.title -text "" -font [gk::theme::font title] -anchor w
    ttk::frame $w.main.bar
    ttk::style configure Big.TRadiobutton -font [gk::theme::font title] -padding {12 8}
    ttk::frame $w.main.bar.tracks
    ttk::button $w.main.bar.up -text "Higher" -style Big.TButton -command {gk::tuned::shift 12}
    ttk::button $w.main.bar.down -text "Lower" -style Big.TButton -command {gk::tuned::shift -12}
    ttk::label $w.main.bar.sl -text "Speed:"
    ttk::spinbox $w.main.bar.bpm -from 40 -to 300 -increment 10 -width 5 -textvariable gk::tuned::bpm -command gk::tuned::setBpm
    bind $w.main.bar.bpm <Return> gk::tuned::setBpm
    ttk::label $w.main.bar.unit -text "beats a minute"
    bind $w.main.bar.bpm <FocusOut> gk::tuned::setBpm
    pack $w.main.bar.tracks -side top -fill x
    pack $w.main.bar.unit $w.main.bar.bpm $w.main.bar.sl $w.main.bar.down $w.main.bar.up -side right -padx 2

    ttk::frame $w.main.view
    canvas $w.main.view.c -background [gk::theme::color canvas] -highlightthickness 0 -width 200 -height 160 \
        -xscrollcommand [list $w.main.view.x set] -yscrollcommand [list $w.main.view.y set]
    ttk::scrollbar $w.main.view.x -orient horizontal -command [list $w.main.view.c xview]
    ttk::scrollbar $w.main.view.y -orient vertical -command [list $w.main.view.c yview]
    pack $w.main.view.x -side bottom -fill x
    pack $w.main.view.y -side right -fill y
    pack $w.main.view.c -side top -fill both -expand 1
    bind $w.main.view.c <Configure> {
        if {%h != $gk::tuned::drawnHeight} {set gk::tuned::drawnHeight %h; gk::tuned::draw}
    }
    ttk::label $w.main.info -text "" -anchor w -justify left -wraplength 900 -font [gk::theme::font default]

    pack $w.main.top -side top -fill x -padx 6 -pady 6
    pack $w.main.title -side top -fill x -padx 8
    pack $w.main.bar -side top -fill x -padx 6 -pady 4
    pack $w.main.info -side bottom -fill x -padx 8 -pady 6
    pack $w.main.view -side top -fill both -expand 1 -padx 6

    pack $w.side -side left -fill y
    pack $w.main -side left -fill both -expand 1

    set c $w.main.view.c
    bind $c <ButtonPress-1> {gk::tuned::press %x %y}
    bind $c <B1-Motion> {gk::tuned::motion %x %y}
    bind $c <ButtonRelease-1> gk::tuned::release
    refreshList
    return $w
}

proc gk::tuned::refreshList {} {
    variable w
    variable files
    variable path
    set files [gk::files::assets tune]
    $w.side.list delete 0 end
    foreach f $files {$w.side.list insert end [file rootname [file tail $f]]}
    set i [lsearch -exact $files $path]
    if {$i >= 0} {$w.side.list selection set $i}
}

proc gk::tuned::pick {} {
    variable w
    variable files
    set i [lindex [$w.side.list curselection] 0]
    if {$i eq ""} return
    open [lindex $files $i]
}

# A new tune: for the chip of the target of the project.
proc gk::tuned::create {chip} {
    set n 1
    while {[file exists [gk::files::abs music/new-$n.tune]]} {incr n}
    gk::tune::save music/new-$n.tune [gk::tune::new $chip]
    open music/new-$n.tune
}

proc gk::tuned::chip {} {
    set t [dict get [gk::files::project] target]
    return [expr {$t eq "nes" ? "apu" : "sid"}]
}

# Makes a song for a mood: in the open tune, or in a new file.
proc gk::tuned::make {mood} {
    variable path
    variable d
    set chip [expr {[dict size $d] ? [dict get $d chip] : [chip]}]
    if {$path eq ""} {
        set path music/$mood.tune
        set n 1
        while {[file exists [gk::files::abs $path]]} {set path music/$mood-[incr n].tune}
    }
    gk::undo::checkpoint
    gk::tune::save $path [gk::tune::make $chip $mood]
    open $path
    reveal
}

# A new song draws in note by note: one column each 60 ms, and the line
# sweeps with them. Headless, the song draws at once.
proc gk::tuned::reveal {} {
    variable shown
    variable revealTimer
    variable d
    if {$::gk::headless || ![dict size $d]} return
    stopReveal
    set shown 0
    draw
    set revealTimer [after 60 gk::tuned::revealStep]
}

proc gk::tuned::revealStep {} {
    variable shown
    variable revealTimer
    variable at
    variable d
    incr shown
    set revealTimer ""
    if {$shown >= [dict get $d steps]} {
        set shown -1
        set at -1
        draw
        return
    }
    set at [expr {$shown - 1}]
    draw
    set revealTimer [after 60 gk::tuned::revealStep]
}

# Ends a reveal in progress: the whole song shows.
proc gk::tuned::stopReveal {} {
    variable shown
    variable revealTimer
    variable at
    after cancel $revealTimer
    set revealTimer ""
    if {$shown >= 0} {
        set shown -1
        set at -1
    }
}

proc gk::tuned::open {rel} {
    variable playing
    variable path
    # Another tune stops the audio of the tune that plays. The same tune
    # reloads while it plays, when the speed is saved.
    if {$playing && $rel ne $path} {stop}
    set path $rel
    variable d
    variable problems
    variable track
    variable bpm
    stopReveal
    set d [gk::tune::load $rel]
    set problems [gk::tune::check $d]
    set bpm [dict get $d bpm]
    if {$track >= [llength [dict get $d tracks]]} {set track 0}
    fitTrack
    refreshList
    trackButtons
    draw
}

proc gk::tuned::reload {rel} {
    variable path
    if {$rel eq $path && [file exists [gk::files::abs $rel]]} {
        open $rel
    } elseif {$rel eq $path && $path ne ""} {
        clear
    } elseif {[gk::files::kindOf $rel] eq "tune"} {
        refreshList
    }
}

# Closes the tune of the editor when its file is gone: the grid, the
# speed, and the audio go, so the next edit cannot write the file back.
proc gk::tuned::clear {} {
    variable w
    variable path
    variable d
    variable playing
    variable problems
    if {$playing} {stop}
    set path ""
    set d {}
    set problems {}
    refreshList
    if {$w eq ""} return
    $w.main.title configure -text ""
    $w.main.view.c delete all
    foreach c [winfo children $w.main.bar.tracks] {destroy $c}
    $w.main.info configure -text "The tune file is gone."
}

proc gk::tuned::trackButtons {} {
    variable w
    variable d
    set f $w.main.bar.tracks
    foreach c [winfo children $f] {destroy $c}
    set i 0
    foreach t [dict get $d tracks] {
        ttk::radiobutton $f.t$i -style Big.TRadiobutton -text "[expr {$i + 1}] [dict get $t name]" -value $i -variable gk::tuned::track \
            -command {gk::tuned::fitTrack; gk::tuned::draw}
        pack $f.t$i -side left -padx 4
        incr i
    }
}

# Moves the two octaves of the grid to the notes of the track.
proc gk::tuned::fitTrack {} {
    variable d
    variable track
    variable low
    variable lowest
    variable highest
    set nums {}
    # A tune with no track has no notes: the grid starts at the default.
    set t [lindex [dict get $d tracks] $track]
    if {$t ne ""} {
        foreach {s n l} [dict get $t notes] {
            if {![catch {gk::tune::number $n} k]} {lappend nums $k}
        }
    }
    if {[llength $nums]} {
        set low [expr {max($lowest, min($highest, 12 * ([tcl::mathfunc::min {*}$nums] / 12)))}]
    } else {
        set low [expr {$track == 0 ? 60 : 36}]
    }
}

# Moves the grid by k rows, within the octaves that a tune can have.
proc gk::tuned::shift {k} {
    variable low
    variable lowest
    variable highest
    set low [expr {max($lowest, min($highest, $low + $k))}]
    draw
}

# Takes the speed of the box into the tune and saves it when it changed.
proc gk::tuned::setBpm {} {
    variable d
    variable bpm
    variable path
    if {![dict size $d]} return
    if {![string is integer -strict $bpm] || $bpm < 40 || $bpm > 300} {
        set bpm [dict get $d bpm]
        return
    }
    if {$bpm == [dict get $d bpm]} return
    dict set d bpm $bpm
    gk::tune::save $path $d
}

proc gk::tuned::color {i} {
    gk::theme::color [lindex {plot plot2 plot3 platform} [expr {$i % 4}]]
}

proc gk::tuned::draw {} {
    variable w
    variable d
    variable path
    variable low
    variable rows
    variable cw
    variable ch
    variable left
    variable track
    variable problems
    variable shown
    variable maxNote
    if {$w eq "" || ![dict size $d]} return
    set c $w.main.view.c
    $c delete all
    $w.main.title configure -text "[dict get $d name] ([string toupper [dict get $d chip]])"
    set steps [dict get $d steps]
    # The rows fit the height of the canvas: 12 to 21 pixels each.
    set vh [winfo height $c]
    set ch [expr {$vh > 1 ? max(12, min(21, $vh / $rows)) : 21}]
    set gw [expr {$left + $steps * $cw}]
    set gh [expr {$rows * $ch}]
    # The rows, top is high; a C row has its name.
    for {set r 0} {$r <= $rows} {incr r} {
        set y [expr {$r * $ch}]
        $c create line $left $y $gw $y -fill [gk::theme::color grid]
        if {$r < $rows} {
            set num [expr {$low + $rows - 1 - $r}]
            set name [gk::tune::name $num]
            if {$num <= $maxNote && [regexp {^C[0-9]$} $name]} {
                $c create text [expr {$left - 6}] [expr {$y + $ch / 2}] -text $name -anchor e -fill [gk::theme::color text] -font [gk::theme::font small]
            }
        }
    }
    for {set s 0} {$s <= $steps} {incr s} {
        set x [expr {$left + $s * $cw}]
        $c create line $x 0 $x $gh -fill [gk::theme::color [expr {$s % 4 == 0 ? "axis" : "grid"}]] -width [expr {$s % 16 == 0 ? 3 : ($s % 4 == 0 ? 2 : 1)}]
    }
    # The other tracks first, then the track.
    set order {}
    for {set i 0} {$i < [llength [dict get $d tracks]]} {incr i} {if {$i != $track} {lappend order $i}}
    if {$track < [llength [dict get $d tracks]]} {lappend order $track}
    set limit [expr {$shown >= 0 ? $shown : $steps}]
    foreach i $order {
        foreach {s n l} [dict get [lindex [dict get $d tracks] $i] notes] {
            if {$s >= $limit} continue
            if {[catch {gk::tune::number $n} num]} continue
            set r [expr {$low + $rows - 1 - $num}]
            if {$r < 0 || $r >= $rows} continue
            set x0 [expr {$left + $s * $cw + 2}]
            set y0 [expr {$r * $ch + 2}]
            set x1 [expr {$left + ($s + $l) * $cw - 2}]
            set y1 [expr {($r + 1) * $ch - 2}]
            if {$i == $track} {
                $c create rectangle $x0 $y0 $x1 $y1 -fill [color $i] -outline [gk::theme::color text] -width 1 -tags note
            } else {
                $c create rectangle $x0 $y0 $x1 $y1 -outline [color $i] -width 2 -dash {4 2} -tags other
            }
        }
    }
    $c configure -scrollregion [list 0 0 $gw $gh]
    playhead
    set legend "Dashed boxes are the other tracks. Click an empty cell to put a note, drag right to make it longer, and click a note to take it away."
    set text [expr {[llength $problems] ? "Problems: [join $problems {; }]\n$legend" : $legend}]
    $w.main.info configure -text $text
}

# The line of the place of the music while it plays.
proc gk::tuned::playhead {} {
    variable w
    variable at
    variable left
    variable cw
    variable ch
    variable rows
    set c $w.main.view.c
    $c delete head
    if {$at < 0} return
    set x [expr {$left + $at * $cw}]
    $c create line $x 0 $x [expr {$rows * $ch}] -fill black -width 5 -tags head
    $c create line $x 0 $x [expr {$rows * $ch}] -fill white -width 2 -tags head
}

# The step and the note of a point of the canvas, or "".
proc gk::tuned::cellAt {x y} {
    variable w
    variable left
    variable cw
    variable ch
    variable rows
    variable low
    variable maxNote
    variable d
    if {![dict size $d]} {return ""}
    set c $w.main.view.c
    set cx [$c canvasx $x]
    set cy [$c canvasy $y]
    set s [expr {int(floor(($cx - $left) / double($cw)))}]
    set r [expr {int(floor($cy / double($ch)))}]
    if {$s < 0 || $s >= [dict get $d steps] || $r < 0 || $r >= $rows} {return ""}
    set num [expr {$low + $rows - 1 - $r}]
    if {$num > $maxNote} {return ""}
    return [list $s [gk::tune::name $num]]
}

proc gk::tuned::press {x y} {
    variable d
    variable track
    variable drag
    variable path
    set cell [cellAt $x $y]
    if {$cell eq ""} return
    lassign $cell s note
    set sel [dict create editor tune file $path track $track step $s]
    set old [gk::tune::noteAt $d $track $s]
    if {$old ne "" && [lindex $old 1] eq $note} {
        set d [gk::tune::takeNote $d $track $s]
        set drag {}
        hear $note
    } else {
        set d [gk::tune::putNote $d $track $s $note 1]
        set drag [list $s $note]
        dict set sel note $note
        hear $note
    }
    gk::sel::put $sel
    draw
}

proc gk::tuned::motion {x y} {
    variable d
    variable drag
    variable track
    variable cw
    variable left
    variable w
    if {![llength $drag]} return
    lassign $drag s note
    set cx [$w.main.view.c canvasx $x]
    set e [expr {int(floor(($cx - $left) / double($cw)))}]
    set len [expr {max(1, min($e - $s + 1, [dict get $d steps] - $s))}]
    set cur [gk::tune::noteAt $d $track $s]
    if {[lindex $cur 2] == $len} return
    set d [gk::tune::putNote $d $track $s $note $len]
    draw
}

proc gk::tuned::release {} {
    variable d
    variable path
    variable drag
    variable problems
    variable bpm
    set drag {}
    if {$path eq "" || ![dict size $d] || ![file exists [gk::files::abs $path]]} return
    # The speed of the box counts even when Return was not pressed.
    if {[string is integer -strict $bpm] && $bpm >= 40 && $bpm <= 300} {dict set d bpm $bpm}
    gk::tune::save $path $d
    set problems [gk::tune::check $d]
    draw
}

# The tune of one note of the track, 150 ms long: one step at 100
# beats a minute (gk::tune::stepMs is 150 ms).
proc gk::tuned::previewTune {d track note} {
    dict create chip [dict get $d chip] bpm 100 steps 1 \
        tracks [list [dict replace [lindex [dict get $d tracks] $track] notes [list 0 $note 1]]]
}

# Plays one note of the track, short, when the note is put or taken, so
# the child hears the pitch. Headless, it returns at once. With no audio,
# the catch skips the play.
proc gk::tuned::hear {note} {
    variable d
    variable track
    if {$::gk::headless} return
    catch {ztcl::audio play -data [gk::tune::wav [previewTune $d $track $note] 22050]}
}

proc gk::tuned::togglePlay {} {
    variable playing
    variable w
    variable timer
    variable d
    variable at
    if {$playing} {
        stop
        return
    }
    setBpm
    if {![dict size $d]} {
        $w.main.info configure -text "Open a tune or make one first, then press Play."
        return
    }
    if {[llength [gk::tune::check $d]]} {
        $w.main.info configure -text "Fix the problems first: [join [gk::tune::check $d] {; }]"
        return
    }
    if {![llength [concat {*}[lmap t [dict get $d tracks] {dict get $t notes}]]]} {
        $w.main.info configure -text "The tune has no notes yet. Click a cell of the grid to put a note there, then press Play."
        return
    }
    stopReveal
    set playing 1
    $w.main.top.play configure -text "Stop!" -style Stop.TButton
    if {!$::gk::headless && [llength [info commands ::ztcl::audio]]} {
        catch {ztcl::audio play -data [gk::tune::wav $d]}
    }
    set at 0
    tick
}

proc gk::tuned::stop {} {
    variable playing
    variable w
    variable timer
    variable at
    after cancel $timer
    if {$playing && !$::gk::headless} {catch {ztcl::audio stop}}
    set playing 0
    set at -1
    $w.main.top.play configure -text "Play it!" -style Play.TButton
    playhead
}

# Moves the line to the next step, at the speed of the tune.
proc gk::tuned::tick {} {
    variable at
    variable d
    variable timer
    variable playing
    if {!$playing} return
    if {$at >= [dict get $d steps]} {
        stop
        return
    }
    playhead
    incr at
    set timer [after [expr {int([gk::tune::stepMs $d])}] gk::tuned::tick]
}
