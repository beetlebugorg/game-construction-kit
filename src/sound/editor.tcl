# The Sound tab: the editor of the sounds.
#
# The person describes a sound in words in the box at the top, and
# "Ask the agent" types the request into the terminal pane. The agent
# writes the parameters to the file, and the tab shows each one: the
# list at the right has the value, the range, and the meaning of each
# parameter of the chip, and the plots show the result. The plots are
# one cycle of the waveform, the envelope over the length of the sound
# with its phases, the pitch, the response of the filter (SID), and the
# level of the output. The data of the plots is from the Zig model
# (`gamekit::sound plot`), so the plots and the sound agree.
#
# A click on a plot or on a parameter sets the selection: the plot, the
# phase of the envelope at that time, and the parameter that shapes it.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::sounded {
    variable w ""
    variable path ""
    variable d {}
    variable files {}
    variable problems {}
    variable ask ""
    variable vals
    variable plots {}
    variable lastplay ""
    variable hint "a laser zap that falls fast"
}

proc gk::sounded::build {w} {
    set ::gk::sounded::w $w
    ttk::frame $w
    ttk::frame $w.side
    listbox $w.side.list -width 18 -exportselection 0 -activestyle none
    bind $w.side.list <<ListboxSelect>> gk::sounded::pick
    ttk::menubutton $w.side.new -text "New" -menu $w.side.new.m
    menu $w.side.new.m -tearoff 0
    $w.side.new.m add command -label "SID sound (C64)" -command {gk::sounded::create sid}
    $w.side.new.m add command -label "APU sound (NES)" -command {gk::sounded::create apu}
    pack $w.side.new -side bottom -fill x -padx 4 -pady 4
    pack $w.side.list -side top -fill both -expand 1 -padx 4 -pady 4

    ttk::frame $w.main
    ttk::frame $w.main.ask
    ttk::label $w.main.ask.l -text "Tell Bit what it should sound like:"
    ttk::entry $w.main.ask.e -textvariable gk::sounded::ask
    ttk::button $w.main.ask.b -text "Ask Bit" -command gk::sounded::askAgent
    bind $w.main.ask.e <Return> gk::sounded::askAgent
    bind $w.main.ask.e <FocusIn> gk::sounded::hintClear
    bind $w.main.ask.e <FocusOut> gk::sounded::hintShow
    pack $w.main.ask.l -side left
    pack $w.main.ask.b -side right -padx 2
    pack $w.main.ask.e -side left -fill x -expand 1 -padx 6

    # The title row has the name of the sound and the Play button at its right end.
    ttk::frame $w.main.head
    ttk::button $w.main.play -text "Play it!" -style Big.TButton -command gk::sounded::play
    ttk::label $w.main.title -text "" -font [gk::theme::font title] -anchor w
    ttk::label $w.main.desc -text "" -anchor w -wraplength 800

    ttk::frame $w.main.body
    canvas $w.main.body.plots -background [gk::theme::color canvas] -highlightthickness 0 -width 360 -height 240
    gk::scroll::column $w.main.body.pb
    pack $w.main.body.pb -side right -fill y -padx {8 0}
    pack $w.main.body.plots -side left -fill both -expand 1

    ttk::label $w.main.info -text "" -anchor w -justify left -wraplength 900
    pack $w.main.ask -side top -fill x -padx 6 -pady 6
    pack $w.main.head -side top -fill x -padx 8
    pack $w.main.play -in $w.main.head -side right -padx {8 0} -pady 2
    pack $w.main.title -in $w.main.head -side left -fill x -expand 1
    pack $w.main.desc -side top -fill x -padx 8 -pady {0 4}
    pack $w.main.info -side bottom -fill x -padx 8 -pady 6
    pack $w.main.body -side top -fill both -expand 1 -padx 6

    pack $w.side -side left -fill y
    pack $w.main -side left -fill both -expand 1

    bind $w.main.body.plots <ButtonPress-1> {gk::sounded::plotClick %x %y}
    bind $w.main.body.plots <Configure> gk::sounded::drawPlots
    hintShow
    refreshList
    return $w
}

proc gk::sounded::refreshList {} {
    variable w
    variable files
    variable path
    set files [gk::files::assets sound]
    $w.side.list delete 0 end
    foreach f $files {$w.side.list insert end [file rootname [file tail $f]]}
    set i [lsearch -exact $files $path]
    if {$i >= 0} {$w.side.list selection set $i}
}

proc gk::sounded::pick {} {
    variable w
    variable files
    set i [lindex [$w.side.list curselection] 0]
    if {$i eq ""} return
    open [lindex $files $i]
}

proc gk::sounded::create {chip} {
    set n 1
    while {[file exists [gk::files::abs sounds/new-$n.sound]]} {incr n}
    gk::sound::save sounds/new-$n.sound [gk::sound::new $chip]
    open sounds/new-$n.sound
}

proc gk::sounded::open {rel} {
    variable path
    variable d
    variable problems
    variable lastplay
    # The file is read first: a file that is no sound leaves the editor
    # empty and shows the problem of the file.
    if {[catch {gk::sound::load $rel} loaded]} {
        clear "[file tail $rel] is not a sound file that the editor can read. Ask Bit to write it again."
        refreshList
        return
    }
    set path $rel
    set d $loaded
    set lastplay ""
    set problems [gk::sound::check $d]
    refreshList
    draw
}

proc gk::sounded::reload {rel} {
    variable path
    if {$rel eq $path && [file exists [gk::files::abs $rel]]} {
        open $rel
    } elseif {$rel eq $path && $path ne ""} {
        clear "[file tail $rel] is gone."
        refreshList
    } elseif {[gk::files::kindOf $rel] eq "sound"} {
        refreshList
    }
}

# Empties the editor: no file is open, so no edit can write a file. The
# message is the problem line of the info label.
proc gk::sounded::clear {{msg ""}} {
    variable w
    variable path
    variable d
    variable problems
    variable lastplay
    set path ""
    set d {}
    set problems [expr {$msg eq "" ? {} : [list $msg]}]
    set lastplay ""
    if {$w eq ""} return
    $w.main.title configure -text ""
    $w.main.desc configure -text ""
    foreach child [winfo children $w.main.body.pb.c.f] {destroy $child}
    $w.main.body.plots delete all
    showInfo
}

proc gk::sounded::draw {} {
    variable w
    variable d
    variable path
    variable problems
    if {$w eq "" || ![dict size $d]} return
    set name [expr {[dict exists $d name] ? [dict get $d name] : [file rootname [file tail $path]]}]
    set chip [dict get $d chip]
    $w.main.title configure -text "$name  ([string toupper $chip], $path)"
    set desc [expr {[dict exists $d description] ? [dict get $d description] : ""}]
    $w.main.desc configure -text [expr {$desc eq "" ? "No description yet." : "\"$desc\""}]
    drawParams
    drawPlots
    showInfo
}

proc gk::sounded::drawParams {} {
    variable w
    variable d
    variable vals
    set f $w.main.body.pb.c.f
    foreach child [winfo children $f] {destroy $child}
    array unset vals
    ttk::label $f.h -text "Parameters" -font [gk::theme::font bold]
    grid $f.h -row 0 -column 0 -columnspan 2 -sticky w -pady {0 4}
    set row 1
    foreach {name kind range text} [gk::sound::params [dict get $d chip]] {
        if {![gk::sound::applies $d $name]} continue
        set vals($name) [gk::sound::shown $name [gk::sound::value $d $name]]
        ttk::label $f.n$row -text [paramLabel $name [dict get $d chip]] -font [gk::theme::font mono]
        switch $kind {
            choice {
                ttk::combobox $f.v$row -values $range -textvariable gk::sounded::vals($name) -width 9 -state readonly
                bind $f.v$row <<ComboboxSelected>> [list gk::sounded::setParam $name]
            }
            bool {
                ttk::checkbutton $f.v$row -variable gk::sounded::vals($name) -command [list gk::sounded::setParam $name]
            }
            default {
                lassign $range lo hi
                set inc [expr {$kind eq "int" ? 1 : ($hi > 100 ? 10 : 1)}]
                spinbox $f.v$row -from $lo -to $hi -increment $inc -textvariable gk::sounded::vals($name) -width 8 \
                    -command [list gk::sounded::setParam $name]
                bind $f.v$row <Return> [list gk::sounded::setParam $name]
                bind $f.v$row <FocusOut> [list gk::sounded::setParam $name]
            }
        }
        # The meaning of the parameter is the tooltip of its name, and
        # the text of the selection after a click on the name.
        catch {ztk::tooltip $f.n$row "$name: $text"}
        grid $f.n$row $f.v$row -row $row -sticky w -padx 2 -pady 1
        bind $f.n$row <ButtonPress-1> [list gk::sounded::selectParam $name]
        incr row
    }
}

# The plain name of a parameter in the list. The raw key stays in the
# file and in the tooltip.
proc gk::sounded::paramLabel {name chip} {
    if {$chip eq "apu" && $name eq "freq"} {return Pitch}
    set labels {
        wave {Sound shape} freq {Start pitch} freq_end {End pitch} sweep_ms {Slide time}
        pw {Pulse width} pw_end {Width end} attack {Fade in} decay {Fade down} sustain {Hold level}
        release {Fade out} gate_ms {Hold time} cutoff Muffle resonance Buzz volume Loudness
        vibrato_hz Wobble vibrato_cents {Wobble depth}
    }
    if {[dict exists $labels $name]} {return [dict get $labels $name]}
    return $name
}

# What a higher or lower value does, for the status line. Gives "" for a
# parameter without a short direction.
proc gk::sounded::direction {name} {
    set words {
        cutoff {Lower = more muffled, higher = more buzzy.}
        resonance {Higher = more buzz at the filter edge.}
        attack {Higher = slower fade in.}
        decay {Higher = slower fade down.}
        sustain {Higher = louder hold.}
        release {Higher = slower fade out.}
        gate_ms {Longer = the hold lasts longer.}
        freq {Higher = higher pitch.}
        freq_end {Higher = the slide ends higher.}
        sweep_ms {Longer = slower slide.}
        vibrato_hz {Higher = faster wobble.}
        vibrato_cents {Higher = deeper wobble.}
        volume {Higher = louder.}
    }
    if {[dict exists $words $name]} {return [dict get $words $name]}
    return ""
}

# Writes a parameter from its box to the file.
proc gk::sounded::setParam {name} {
    variable d
    variable vals
    variable path
    variable problems
    # After a clear no file is open, so the edit writes no file.
    if {$path eq "" || ![dict size $d]} return
    set v [string trim $vals($name)]
    set test $d
    if {$v eq "" && $name eq "pw_end"} {
        if {![dict exists $d $name]} return
        dict unset test $name
    } else {
        if {[dict exists $d $name] && [dict get $d $name] eq $v} {
            # The value of the file again: a problem of an earlier value is gone.
            if {[llength $problems]} {
                set problems [gk::sound::check $d]
                drawPlots
                showInfo
            }
            return
        }
        dict set test $name $v
    }
    set p [gk::sound::check $test]
    if {[llength $p]} {
        set problems $p
        drawPlots
        showInfo
        return
    }
    if {![file exists [gk::files::abs $path]]} {
        clear "[file tail $path] is gone."
        return
    }
    set d $test
    gk::sound::save $path $d
    set problems {}
    # A choice can show or hide other parameters (gk::sound::applies).
    if {$name in {wave filter sweep_ms vibrato_hz channel sweep constant}} {after idle gk::sounded::drawParams}
    drawPlots
    showInfo
}

# The rectangles of the plots: {name x0 y0 x1 y1}.
proc gk::sounded::layout {} {
    variable w
    variable d
    set c $w.main.body.plots
    set cw [expr {max(240, [winfo width $c])}]
    set ch [expr {max(180, [winfo height $c])}]
    set pad 14
    set gw [expr {($cw - 3 * $pad) / 2}]
    set gh [expr {($ch - 4 * $pad) / 3}]
    set out {}
    set names [list waveform envelope pitch [expr {[dict get $d chip] eq "sid" ? "filter" : "duty"}] output]
    set i 0
    foreach n $names {
        if {$n eq "output"} {
            lappend out [list $n $pad [expr {$pad + 2 * ($gh + $pad)}] [expr {$cw - $pad}] [expr {$pad + 2 * ($gh + $pad) + $gh}]]
            continue
        }
        set col [expr {$i % 2}]
        set r [expr {$i / 2}]
        set x0 [expr {$pad + $col * ($gw + $pad)}]
        set y0 [expr {$pad + $r * ($gh + $pad)}]
        lappend out [list $n $x0 $y0 [expr {$x0 + $gw}] [expr {$y0 + $gh}]]
        incr i
    }
    return $out
}

proc gk::sounded::frame {c x0 y0 x1 y1 title} {
    $c create rectangle $x0 $y0 $x1 $y1 -outline [gk::theme::color axis] -fill [gk::theme::color panel]
    $c create text [expr {$x0 + 6}] [expr {$y0 + 4}] -text $title -anchor nw -fill [gk::theme::color dim] -font [gk::theme::font small]
}

# A line of `pts` in the box, from `lo` to `hi`. Each plot has its own
# dash (DASH) and its title, so no plot differs by its color alone.
proc gk::sounded::line {c x0 y0 x1 y1 pts lo hi color {tag plot} {dash {}}} {
    set n [llength $pts]
    if {$n < 2} return
    set coords {}
    set top [expr {$y0 + 18}]
    set bot [expr {$y1 - 6}]
    # A long line is slow to draw: the plots of 3,900 points took
    # 0.8 s to show in a ReleaseSafe build. So each column of 8 pixels
    # keeps the lowest and the highest point of its values, in their
    # order, and the shape of the plot stays the same.
    set i 0
    set col -1
    set lo_ {}
    set hi_ {}
    foreach v $pts {
        set x [expr {$x0 + 6 + ($x1 - $x0 - 12) * $i / double($n - 1)}]
        set k [expr {$hi == $lo ? 0.5 : ($v - $lo) / double($hi - $lo)}]
        set k [expr {max(0.0, min(1.0, $k))}]
        set y [expr {$bot - ($bot - $top) * $k}]
        set cx [expr {int($x) / 8}]
        if {$cx != $col} {
            lappend coords {*}[columnPoints $lo_ $hi_]
            set col $cx
            set lo_ [list $i $x $y]
            set hi_ $lo_
        } else {
            if {$y < [lindex $lo_ 2]} {set lo_ [list $i $x $y]}
            if {$y > [lindex $hi_ 2]} {set hi_ [list $i $x $y]}
        }
        incr i
    }
    lappend coords {*}[columnPoints $lo_ $hi_]
    if {[llength $coords] < 4} {lappend coords {*}$coords}
    $c create line {*}$coords -fill $color -width 2 -dash $dash -tags $tag
}

# The points of one column of a plot line: the lowest and the highest,
# each a list of its index, x, and y, in the order of their index.
proc gk::sounded::columnPoints {a b} {
    if {$a eq ""} {return {}}
    if {$a eq $b} {return [lrange $a 1 2]}
    if {[lindex $a 0] > [lindex $b 0]} {lassign [list $b $a] a b}
    return [list {*}[lrange $a 1 2] {*}[lrange $b 1 2]]
}

proc gk::sounded::drawPlots {} {
    variable w
    variable d
    variable problems
    if {$w eq "" || ![dict size $d]} return
    set c $w.main.body.plots
    $c delete all
    if {[llength $problems]} {
        $c create text 20 20 -anchor nw -text "The sound has a problem:\n[join $problems \n]" -fill [gk::theme::color enemy] -font [gk::theme::font bold]
        return
    }
    set chip [dict get $d chip]
    set dur [gamekit::sound duration $d]
    foreach box [layout] {
        lassign $box name x0 y0 x1 y1
        set n [expr {max(32, int($x1 - $x0 - 12))}]
        switch $name {
            waveform {
                set wave [expr {$chip eq "sid" ? [gk::sound::value $d wave] : [gk::sound::value $d channel]}]
                frame $c $x0 $y0 $x1 $y1 "Shape of one buzz ($wave)"
                set mid [expr {($y0 + 18 + $y1 - 6) / 2.0}]
                $c create line [expr {$x0 + 6}] $mid [expr {$x1 - 6}] $mid -fill [gk::theme::color axis] -dash {2 3}
                line $c $x0 $y0 $x1 $y1 [gamekit::sound plot $d cycle $n] -1.05 1.05 [gk::theme::color plot]
            }
            envelope {
                frame $c $x0 $y0 $x1 $y1 "Loudness over time: [format %.0f $dur] ms"
                line $c $x0 $y0 $x1 $y1 [gamekit::sound plot $d envelope $n] 0 1.05 [gk::theme::color plot2] plot {8 3}
                if {$chip eq "sid"} {phaseMarks $c $x0 $y0 $x1 $y1 $dur}
            }
            pitch {
                set pts [gamekit::sound plot $d pitch $n]
                set lo [tcl::mathfunc::min {*}$pts]
                set hi [tcl::mathfunc::max {*}$pts]
                if {$hi - $lo < 1} {set lo [expr {$lo * 0.5}]; set hi [expr {$hi * 1.5 + 1}]}
                set first [format %.0f [lindex $pts 0]]
                set last [format %.0f [lindex $pts end]]
                set verb [expr {$last < $first ? "falls from $first to $last" : ($last > $first ? "rises from $first to $last" : "stays at $first")}]
                frame $c $x0 $y0 $x1 $y1 "Pitch $verb"
                line $c $x0 $y0 $x1 $y1 $pts $lo $hi [gk::theme::color plot3] plot {2 3}
            }
            filter {
                set mode [gk::sound::value $d filter]
                frame $c $x0 $y0 $x1 $y1 "filter: $mode [gk::sound::value $d cutoff], res [gk::sound::value $d resonance]"
                line $c $x0 $y0 $x1 $y1 [gamekit::sound plot $d filter $n] -40 15 [gk::theme::color hover] plot {8 3 2 3}
                $c create text [expr {$x0 + 6}] [expr {$y1 - 4}] -text "deep hum" -anchor sw -fill [gk::theme::color dim] -font [gk::theme::font small]
                $c create text [expr {$x1 - 6}] [expr {$y1 - 4}] -text "high squeak" -anchor se -fill [gk::theme::color dim] -font [gk::theme::font small]
            }
            duty {
                set ch [gk::sound::value $d channel]
                frame $c $x0 $y0 $x1 $y1 "channel $ch: duty [lindex {12.5 25 50 75} [gk::sound::value $d duty]]%, sweep [expr {[gk::sound::value $d sweep] ? "on" : "off"}]"
                line $c $x0 $y0 $x1 $y1 [gamekit::sound plot $d cycle 64] -1.05 1.05 [gk::theme::color hover]
            }
            output {
                frame $c $x0 $y0 $x1 $y1 "output level"
                set pts [gamekit::sound plot $d output $n]
                line $c $x0 $y0 $x1 $y1 $pts 0 1.05 [gk::theme::color plot]
                set neg {}
                foreach v $pts {lappend neg [expr {-$v}]}
                line $c $x0 $y0 $x1 $y1 $neg -1.05 0 [gk::theme::color plot] plot2
            }
        }
    }
    markSelection
}

# The times of the phases of a SID envelope: {name from to} in ms.
proc gk::sounded::phases {dur} {
    variable d
    set table {2 8 16 24 38 56 68 80 100 250 500 800 1000 3000 5000 8000}
    set a [lindex $table [gk::sound::value $d attack]]
    set dec [expr {3 * [lindex $table [gk::sound::value $d decay]]}]
    set gate [gk::sound::value $d gate_ms]
    set out [list [list attack 0 [expr {min($a, $gate)}]]]
    if {$gate > $a} {
        set dend [expr {min($gate, $a + $dec)}]
        lappend out [list decay $a $dend]
        if {$gate > $dend} {lappend out [list sustain $dend $gate]}
    }
    lappend out [list release $gate $dur]
    return $out
}

proc gk::sounded::phaseMarks {c x0 y0 x1 y1 dur} {
    foreach p [phases $dur] {
        lassign $p name from to
        set xa [expr {$x0 + 6 + ($x1 - $x0 - 12) * $from / $dur}]
        set xb [expr {$x0 + 6 + ($x1 - $x0 - 12) * $to / $dur}]
        $c create line $xa [expr {$y0 + 16}] $xa [expr {$y1 - 4}] -fill [gk::theme::color axis] -dash {2 2}
        set word [dict get {attack {fade in} decay {fade down} sustain hold release {fade out}} $name]
        if {$xb - $xa > [font measure [gk::theme::font small] $word] + 8} {
            $c create text [expr {($xa + $xb) / 2.0}] [expr {$y1 - 6}] -text $word -anchor s -fill [gk::theme::color dim] -font [gk::theme::font small]
        }
    }
}

proc gk::sounded::plotClick {x y} {
    variable d
    variable path
    if {![dict size $d]} return
    set dur [gamekit::sound duration $d]
    foreach box [layout] {
        lassign $box name x0 y0 x1 y1
        if {$x < $x0 || $x > $x1 || $y < $y0 || $y > $y1} continue
        set k [expr {max(0.0, min(1.0, ($x - $x0 - 6) / double($x1 - $x0 - 12)))}]
        set sel [dict create editor sound file $path chip [dict get $d chip] plot $name]
        switch $name {
            waveform {
                set p [expr {[dict get $d chip] eq "sid" ? "wave" : "channel"}]
                dict set sel param $p
                dict set sel value [gk::sound::value $d $p]
            }
            envelope - output {
                set t [expr {round($k * $dur)}]
                dict set sel time_ms $t
                if {[dict get $d chip] eq "sid"} {
                    foreach p [phases $dur] {
                        lassign $p ph from to
                        if {$t >= $from && $t <= $to} {
                            dict set sel phase $ph
                            set param [dict get {attack attack decay decay sustain sustain release release} $ph]
                            dict set sel param $param
                            dict set sel value [gk::sound::value $d $param]
                            break
                        }
                    }
                } else {
                    set param [expr {[gk::sound::value $d constant] ? "volume" : "envelope"}]
                    dict set sel param $param
                    dict set sel value [gk::sound::value $d $param]
                }
                set lvl [gamekit::sound plot $d envelope 200]
                dict set sel level [lindex $lvl [expr {min(199, int($k * 200))}]]
            }
            pitch {
                set t [expr {round($k * $dur)}]
                dict set sel time_ms $t
                set pts [gamekit::sound plot $d pitch 200]
                dict set sel hz [format %.1f [lindex $pts [expr {min(199, int($k * 200))}]]]
                set p [expr {$k < 0.5 ? "freq" : ([dict get $d chip] eq "sid" ? "freq_end" : "sweep_shift")}]
                # The noise channel plays at its noise period, not at freq.
                if {[dict get $d chip] eq "apu" && [gk::sound::value $d channel] eq "noise"} {set p noise_period}
                dict set sel param $p
                dict set sel value [gk::sound::value $d $p]
            }
            filter {
                set hz [expr {round(20 * pow(1000, $k))}]
                set sel [dict merge $sel [dict create hz $hz param cutoff value [gk::sound::value $d cutoff]]]
            }
            duty {
                set sel [dict merge $sel [dict create param duty value [gk::sound::value $d duty]]]
            }
        }
        gk::sel::put $sel
        markSelection
        showInfo
        return $sel
    }
}

proc gk::sounded::selectParam {name} {
    variable d
    variable path
    set sel [dict create editor sound file $path chip [dict get $d chip] plot parameters param $name value [gk::sound::value $d $name]]
    foreach {n kind range text} [gk::sound::params [dict get $d chip]] {
        if {$n eq $name} {set sel [dict merge $sel [dict create range $range meaning $text]]}
    }
    gk::sel::put $sel
    showInfo
    return $sel
}

# One plain sentence about the selection: a parameter with its value and
# what a change does, or the plot that was clicked.
proc gk::sounded::selectedText {sel} {
    variable d
    if {[dict get $sel plot] eq "parameters" && [dict exists $sel param]} {
        set p [dict get $sel param]
        set dir [direction $p]
        if {$dir eq ""} {
            foreach {n kind range text} [gk::sound::params [dict get $d chip]] {
                if {$n eq $p} {set dir "[string toupper [string index $text 0]][string range $text 1 end]."}
            }
        }
        return "[paramLabel $p [dict get $d chip]]: [dict get $sel value]. $dir"
    }
    return "Selected: [gk::sound::describe $sel]"
}

proc gk::sounded::markSelection {} {
    variable w
    variable path
    set c $w.main.body.plots
    $c delete sel
    set sel [gk::sel::get]
    if {![dict size $sel] || [dict get $sel editor] ne "sound" || [dict get $sel file] ne $path} return
    foreach box [layout] {
        lassign $box name x0 y0 x1 y1
        if {$name ne [dict get $sel plot]} continue
        $c create rectangle [expr {$x0 - 2}] [expr {$y0 - 2}] [expr {$x1 + 2}] [expr {$y1 + 2}] -outline [gk::theme::color select] -width 2 -tags sel
        if {[dict exists $sel time_ms]} {
            set dur [gamekit::sound duration $::gk::sounded::d]
            set x [expr {$x0 + 6 + ($x1 - $x0 - 12) * [dict get $sel time_ms] / $dur}]
            $c create line $x [expr {$y0 + 16}] $x [expr {$y1 - 4}] -fill [gk::theme::color select] -width 2 -tags sel
        }
    }
}

proc gk::sounded::showInfo {} {
    variable w
    variable path
    variable problems
    variable lastplay
    set sel [gk::sel::get]
    set text "Click a plot or a parameter to point at it."
    if {[dict size $sel] && [dict get $sel editor] eq "sound" && [dict get $sel file] eq $path} {
        set text [selectedText $sel]
    }
    if {[llength $problems]} {append text "\nProblem: [join $problems {; }]"}
    if {$lastplay ne ""} {append text "\n$lastplay"}
    $w.main.info configure -text $text
}

proc gk::sounded::play {} {
    variable d
    variable lastplay
    if {![dict size $d]} return
    set how [gk::sound::play $d]
    set lastplay [expr {$how eq "" ? "Bit can't play sounds on this computer yet. Ask a grown-up to open .gamekit/play.wav." : "Played with $how."}]
    showInfo
}

# The example in the box is shown while the box is empty and not focused.
# It is the text of `ask`, so askAgent skips it.
proc gk::sounded::hintShow {} {
    variable w
    variable ask
    variable hint
    if {[string trim $ask] ne ""} return
    set ask $hint
    $w.main.ask.e configure -foreground [gk::theme::color dim]
}

proc gk::sounded::hintClear {} {
    variable w
    variable ask
    variable hint
    if {$ask ne $hint} return
    set ask ""
    $w.main.ask.e configure -foreground [gk::theme::color text]
}

# Sends the request to Bit, with the file to change.
proc gk::sounded::askAgent {} {
    variable ask
    variable path
    variable hint
    variable w
    if {[string trim $ask] eq "" || $ask eq $hint} {
        $w.main.info configure -text "Type what the sound should do first, then press Ask Bit."
        return
    }
    set file [expr {$path eq "" ? "a new file in sounds/" : $path}]
    gk::app::ask "Sound editor, $file: $ask. Keep my words in description."
    set ask ""
}
