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
    ttk::button $w.main.top.play -text "Play" -style Big.TButton -command gk::tuned::togglePlay
    ttk::label $w.main.top.l -text "Make a song:"
    pack $w.main.top.play -side left -padx {0 16}
    pack $w.main.top.l -side left -padx 4
    foreach mood $::gk::tune::moods {
        ttk::button $w.main.top.$mood -text [string totitle $mood] -style Big.TButton -command [list gk::tuned::make $mood]
        pack $w.main.top.$mood -side left -padx 2
    }

    ttk::label $w.main.title -text "" -font [gk::theme::font title] -anchor w
    ttk::frame $w.main.bar
    ttk::style configure Big.TRadiobutton -font [gk::theme::font title] -padding {6 4}
    ttk::frame $w.main.bar.tracks
    ttk::button $w.main.bar.up -text "Higher" -style Big.TButton -command {gk::tuned::shift 12}
    ttk::button $w.main.bar.down -text "Lower" -style Big.TButton -command {gk::tuned::shift -12}
    ttk::label $w.main.bar.sl -text "Speed"
    ttk::spinbox $w.main.bar.bpm -from 40 -to 300 -increment 10 -width 5 -textvariable gk::tuned::bpm -command gk::tuned::setBpm
    bind $w.main.bar.bpm <Return> gk::tuned::setBpm
    pack $w.main.bar.tracks -side left
    pack $w.main.bar.bpm $w.main.bar.sl $w.main.bar.down $w.main.bar.up -side right -padx 2

    ttk::frame $w.main.view
    canvas $w.main.view.c -background [gk::theme::color canvas] -highlightthickness 0 -width 200 -height 160 \
        -xscrollcommand [list $w.main.view.x set]
    ttk::scrollbar $w.main.view.x -orient horizontal -command [list $w.main.view.c xview]
    pack $w.main.view.x -side bottom -fill x
    pack $w.main.view.c -side top -fill both -expand 1
    bind $w.main.view.c <Configure> {
        if {%h != $gk::tuned::drawnHeight} {set gk::tuned::drawnHeight %h; gk::tuned::draw}
    }
    ttk::label $w.main.info -text "" -anchor w -justify left -wraplength 900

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
}

proc gk::tuned::open {rel} {
    variable path $rel
    variable d
    variable problems
    variable track
    variable bpm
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
    } elseif {[gk::files::kindOf $rel] eq "tune"} {
        refreshList
    }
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
    set nums {}
    foreach {s n l} [dict get [lindex [dict get $d tracks] $track] notes] {
        if {![catch {gk::tune::number $n} k]} {lappend nums $k}
    }
    if {[llength $nums]} {
        set low [expr {12 * ([tcl::mathfunc::min {*}$nums] / 12)}]
    } else {
        set low [expr {$track == 0 ? 60 : 36}]
    }
}

proc gk::tuned::shift {k} {
    variable low
    set low [expr {max(12, min(84, $low + $k))}]
    draw
}

proc gk::tuned::setBpm {} {
    variable d
    variable bpm
    variable path
    if {![dict size $d]} return
    if {![string is integer -strict $bpm] || $bpm < 40 || $bpm > 300} {
        set bpm [dict get $d bpm]
        return
    }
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
            if {[regexp {^C[0-9]$} $name]} {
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
    lappend order $track
    foreach i $order {
        foreach {s n l} [dict get [lindex [dict get $d tracks] $i] notes] {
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
    set text [expr {[llength $problems] ? "Problems: [join $problems {; }]" : "Click to put a note, drag right to make it longer, click a note to take it away."}]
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
    variable d
    if {![dict size $d]} {return ""}
    set c $w.main.view.c
    set cx [$c canvasx $x]
    set s [expr {int(floor(($cx - $left) / double($cw)))}]
    set r [expr {int(floor($y / double($ch)))}]
    if {$s < 0 || $s >= [dict get $d steps] || $r < 0 || $r >= $rows} {return ""}
    return [list $s [gk::tune::name [expr {$low + $rows - 1 - $r}]]]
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
    set drag {}
    if {$path eq "" || ![dict size $d]} return
    gk::tune::save $path $d
    set problems [gk::tune::check $d]
    draw
}

# Plays one note of the track, short, so the child hears the pitch.
proc gk::tuned::hear {note} {
    variable d
    variable track
    if {$::gk::headless} return
    set one [dict create chip [dict get $d chip] bpm [dict get $d bpm] steps 2 \
        tracks [list [dict replace [lindex [dict get $d tracks] $track] notes [list 0 $note 1]]]]
    catch {ztcl::audio play -data [gk::tune::wav $one 22050]}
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
    if {![dict size $d] || [llength [gk::tune::check $d]]} return
    set playing 1
    $w.main.top.play configure -text "Stop"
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
    $w.main.top.play configure -text "Play"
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
