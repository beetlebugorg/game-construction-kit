# The views of Bit's look and voice for a grown-up (docs/avatars.md), in
# the grown-ups' menu. A child changes Bit by talking to Bit; these
# windows show the same look and voice, and let a grown-up fine-tune
# them. Each change goes through gk::avatar::edit::change or
# gk::voice::bit::change, with the same rules and one undo step, and the
# Bit of the bar shows it at once: Bit is the live preview, and "Say a
# test line" makes it talk.
#
# The look: a list of the parts (each frame of each state, each mouth
# shape), the cells of the part at up to 40 pixels, and the colors
# of the look. A click or a drag paints a cell with the color; the right
# button clears it. The change goes in at the release of the button. The
# arrow keys move a cursor cell, Return or space paints it, and Delete
# clears it. On a frame, a black and white box marks the place of the
# mouth.
#
# The voice: the base voice, the pitch, the speed, the character and its
# strength, as sliders and buttons, and a test line.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::looked {
    variable w .look
    variable part {}
    variable grid {}
    variable color b
    variable cell 20
    variable side 640
    variable note ""
    # The cell of the keys: {x y}.
    variable cursor {0 0}
    # The colors that the swatches show.
    variable swatches {}
}

# The parts of the look: {label kind key index}.
proc gk::looked::parts {} {
    set p [gk::bit::pack]
    set out {}
    dict for {s v} [dict get $p states] {
        set i 0
        foreach g [dict get $v frames] {
            lappend out [list "$s $i" state $s $i]
            incr i
        }
    }
    foreach k [dict keys [dict get $p mouth shapes]] {lappend out [list "mouth $k" shape $k 0]}
    return $out
}

proc gk::looked::show {} {
    variable w
    if {[winfo exists $w]} {
        raise $w
        return $w
    }
    toplevel $w
    wm title $w "Bit's look"
    ttk::frame $w.left
    listbox $w.left.parts -height 20 -width 16 -exportselection 0
    bind $w.left.parts <<ListboxSelect>> gk::looked::pick
    pack $w.left.parts -fill y -expand 1
    pack $w.left -side left -fill y -padx 8 -pady 8
    ttk::frame $w.main
    # The cells fit the screen: the window has about 260 pixels more than
    # the canvas.
    variable side [expr {max(320, min(640, [lindex [gk::app::workArea] 3] - 32 - 260))}]
    canvas $w.main.c -width [expr {$side + 20}] -height [expr {$side + 20}] -highlightthickness 0 -background [gk::theme::color canvas]
    $w.main.c configure -takefocus 1
    ztk::accessible $w.main.c -name "The cells of the picture"
    bind $w.main.c <ButtonPress-1> {focus %W; gk::looked::paint %x %y}
    bind $w.main.c <B1-Motion> {gk::looked::paint %x %y}
    bind $w.main.c <ButtonRelease-1> gk::looked::commit
    bind $w.main.c <ButtonPress-3> {gk::looked::paint %x %y .}
    bind $w.main.c <B3-Motion> {gk::looked::paint %x %y .}
    bind $w.main.c <ButtonRelease-3> gk::looked::commit
    # The `break` keeps space and Return from the keys that talk to Bit.
    foreach k {Left Right Up Down Return space Delete BackSpace} {
        bind $w.main.c <KeyPress-$k> {gk::looked::key %K; break}
    }
    bind $w.main.c <KeyRelease-space> break
    bind $w.main.c <FocusOut> {%W delete cursor}
    ttk::frame $w.main.colors
    ttk::label $w.main.note -textvariable gk::looked::note -wraplength [expr {$side}]
    ttk::frame $w.main.bar
    ttk::button $w.main.bar.say -text "Say a test line" -command {gk::talk::speak "Hi! This is how I look now."}
    ttk::button $w.main.bar.color -text "New color..." -command gk::looked::newColor
    ttk::button $w.main.bar.reset -text "Back to normal" -command gk::avatar::edit::reset
    pack $w.main.bar.say $w.main.bar.color $w.main.bar.reset -side left -padx 4
    pack $w.main.c $w.main.colors $w.main.note $w.main.bar -side top -anchor w -pady 4
    pack $w.main -side left -fill both -expand 1 -padx 8 -pady 8
    fill
    trace remove variable ::gk::looked::color write gk::looked::changed
    trace add variable ::gk::looked::color write gk::looked::changed
    return $w
}

proc gk::looked::changed {args} {
    variable w
    if {[winfo exists $w.main.colors.mnone]} mark
}

# The list of the parts, the colors, and the cells, after a change of the
# pack. The list and the swatches change only when their contents do, so
# a stroke keeps the scroll of the list and the focus.
proc gk::looked::fill {} {
    variable w
    variable part
    if {![winfo exists $w]} return
    set all [parts]
    set labels [lmap x $all {lindex $x 0}]
    if {[$w.left.parts get 0 end] ne $labels} {
        $w.left.parts delete 0 end
        $w.left.parts insert end {*}$labels
    }
    set i [lsearch -exact -index 0 $all [lindex $part 0]]
    if {$i < 0} {set i 0}
    $w.left.parts selection clear 0 end
    $w.left.parts selection set $i
    colors
    pick
}

proc gk::looked::colors {} {
    variable w
    variable color
    variable swatches
    set all [dict get [gk::bit::pack] colors]
    if {$color ne "." && ![dict exists $all $color]} {
        set color [expr {[dict size $all] ? [lindex $all 0] : "."}]
    }
    if {[winfo exists $w.main.colors.none] && $all eq $swatches} return
    set swatches $all
    foreach c [winfo children $w.main.colors] {destroy $c}
    radiobutton $w.main.colors.none -text none -variable gk::looked::color -value . -indicatoron 0 -width 6
    set names {none .}
    dict for {k v} $all {
        radiobutton $w.main.colors.c$k -text "" -variable gk::looked::color -value $k -indicatoron 0 \
            -width 3 -background $v -selectcolor $v -activebackground $v
        ztk::accessible $w.main.colors.c$k -name "Color $v"
        lappend names c$k $k
    }
    set col 0
    foreach {name k} $names {
        frame $w.main.colors.m$name -height 4
        grid $w.main.colors.$name -row 0 -column $col -padx 2
        grid $w.main.colors.m$name -row 1 -column $col -padx 2 -pady {3 0} -sticky ew
        incr col
    }
    mark
}

# Draws a line under the swatch of the color that paints: the theme draws
# a selected swatch as the others.
proc gk::looked::mark {} {
    variable w
    variable color
    set on [expr {$color eq "." ? "mnone" : "mc$color"}]
    foreach m [winfo children $w.main.colors] {
        if {[winfo class $m] ne "Frame"} continue
        $m configure -background [gk::theme::color [expr {[winfo name $m] eq $on ? "text" : "bg"}]]
    }
}

# Shows the part that the list selects.
proc gk::looked::pick {} {
    variable w
    variable part
    variable grid
    set i [$w.left.parts curselection]
    if {$i eq ""} return
    set part [lindex [parts] $i]
    set grid [stored]
    draw
}

# The grid of the part in the pack.
proc gk::looked::stored {} {
    variable part
    set p [gk::bit::pack]
    lassign $part - kind key index
    if {$kind eq "state"} {return [lindex [dict get $p states $key frames] $index]}
    return [dict get $p mouth shapes $key]
}

proc gk::looked::draw {} {
    variable w
    variable grid
    variable cell
    variable part
    set c $w.main.c
    $c delete all
    set p [gk::bit::pack]
    variable side
    set cell [expr {$side / max([llength $grid], [string length [lindex $grid 0]], 16)}]
    set colors [dict get $p colors]
    set r 0
    foreach row $grid {
        set x 0
        foreach ch [split $row ""] {
            set fill [expr {$ch eq "." ? [gk::theme::color canvas] : [dict get $colors $ch]}]
            $c create rectangle [expr {$x * $cell}] [expr {$r * $cell}] [expr {($x + 1) * $cell}] [expr {($r + 1) * $cell}] \
                -fill $fill -outline [gk::theme::color grid]
            incr x
        }
        incr r
    }
    if {[lindex $part 1] eq "state" && [lindex $part 2] in [dict get $p mouth on]} {
        lassign [dict get $p mouth anchor] ax ay
        set m [dict get $p mouth shapes rest]
        gk::theme::mark $c [expr {$ax * $cell}] [expr {$ay * $cell}] [expr {($ax + [string length [lindex $m 0]]) * $cell}] [expr {($ay + [llength $m]) * $cell}] anchor {4 4}
    }
}

# Paints the cell at X Y (canvas pixels) with the color, or with WITH.
proc gk::looked::paint {x y {with ""}} {
    variable grid
    variable cell
    variable color
    if {$with eq ""} {set with $color}
    set cx [expr {int($x / $cell)}]
    set cy [expr {int($y / $cell)}]
    if {$cy < 0 || $cy >= [llength $grid] || $cx < 0 || $cx >= [string length [lindex $grid 0]]} return
    lset grid $cy [string replace [lindex $grid $cy] $cx $cx $with]
    draw
}

# Moves the cursor cell of the keys by one cell, or paints or clears it.
proc gk::looked::key {k} {
    variable w
    variable grid
    variable cell
    variable cursor
    lassign $cursor cx cy
    # A mouth shape is smaller than a frame.
    set maxx [expr {[string length [lindex $grid 0]] - 1}]
    set maxy [expr {[llength $grid] - 1}]
    set cx [expr {max(0, min($maxx, $cx))}]
    set cy [expr {max(0, min($maxy, $cy))}]
    switch -- $k {
        Left {set cx [expr {max(0, $cx - 1)}]}
        Right {set cx [expr {min($maxx, $cx + 1)}]}
        Up {set cy [expr {max(0, $cy - 1)}]}
        Down {set cy [expr {min($maxy, $cy + 1)}]}
        default {
            paint [expr {$cx * $cell}] [expr {$cy * $cell}] [expr {$k in {Delete BackSpace} ? "." : ""}]
            commit
        }
    }
    set cursor [list $cx $cy]
    $w.main.c delete cursor
    gk::theme::mark $w.main.c [expr {$cx * $cell}] [expr {$cy * $cell}] [expr {($cx + 1) * $cell}] [expr {($cy + 1) * $cell}] cursor {2 2}
}

# Puts the painted part in the look (one undo step), or tells why not. A
# part with no change stays out of the undo and of the files.
proc gk::looked::commit {} {
    variable part
    variable grid
    variable note
    if {$grid eq [stored]} {
        set note ""
        return 1
    }
    lassign $part - kind key index
    set a [expr {$kind eq "state" ? [list state $key frame $index rows $grid] : [list shape $key rows $grid]}]
    if {[catch {gk::avatar::edit::change $a} m]} {
        set note $m
        pick
        return 0
    }
    set note ""
    return 1
}

# Adds a color to the look, from the color dialog, and selects it. A
# color that the look has is only selected.
proc gk::looked::newColor {} {
    variable color
    set v [tk_chooseColor -title "A new color for Bit"]
    if {$v eq ""} return
    set p [gk::bit::pack]
    dict for {k old} [dict get $p colors] {
        if {$old eq [string tolower $v]} {
            set color $k
            return
        }
    }
    foreach k [split abcdefghijklmnopqrstuvwxyz ""] {
        if {![dict exists $p colors $k]} break
    }
    if {[catch {gk::avatar::edit::change [list colors [list $k $v]]} m]} {
        set ::gk::looked::note $m
        return
    }
    set ::gk::looked::note ""
    set color $k
}

namespace eval gk::voiced {
    variable w .voiceed
    # The settings in the sliders: an array of the fields of the voice.
    variable v
    variable line "Hi! I'm Bit. Let's make a game."
    variable note ""
    # The numbers beside the sliders, with the decimals of `formats`.
    variable shown
    variable formats {pitch %.1f speed %.2f strength %.2f}
}

# Puts the voice of voice.json in the sliders and the buttons.
proc gk::voiced::refresh {args} {
    variable w
    variable v
    if {![winfo exists $w]} return
    array set v [gk::voice::bit::get]
    if {$v(base) eq ""} {set v(base) "the default voice"}
    foreach key {pitch speed strength} {number $key}
}

# Shows the number of the slider KEY, also while it moves.
proc gk::voiced::number {key args} {
    variable v
    variable shown
    variable formats
    set shown($key) [format [dict get $formats $key] $v($key)]
}

proc gk::voiced::show {} {
    variable w
    if {[winfo exists $w]} {
        refresh
        raise $w
        return $w
    }
    toplevel $w
    refresh
    # The window follows each change of the voice: an undo, and a change
    # that Bit makes.
    trace remove variable ::gk::voice::bit::changes write gk::voiced::refresh
    trace add variable ::gk::voice::bit::changes write gk::voiced::refresh
    wm title $w "Bit's voice"
    ttk::frame $w.f -padding 12
    pack $w.f -fill both -expand 1
    set f $w.f
    ttk::label $f.lbase -text "Voice"
    ttk::combobox $f.base -values [linsert [gk::voice::bit::voices] 0 "the default voice"] -textvariable gk::voiced::v(base) -state readonly
    bind $f.base <<ComboboxSelected>> {gk::voiced::apply base [expr {$gk::voiced::v(base) eq "the default voice" ? "" : $gk::voiced::v(base)}]}
    grid $f.lbase $f.base -sticky w -pady 6
    foreach {key label from to} {pitch Pitch -12 12 speed Speed 0.5 2 strength Strength 0 1} {
        ttk::label $f.l$key -text $label
        ttk::scale $f.$key -from $from -to $to -length 320 -variable gk::voiced::v($key) \
            -command [list gk::voiced::number $key]
        ttk::label $f.v$key -textvariable gk::voiced::shown($key) -width 6
        bind $f.$key <ButtonRelease-1> [list gk::voiced::apply $key]
        bind $f.$key <KeyRelease> [list gk::voiced::apply $key]
        grid $f.l$key $f.$key $f.v$key -sticky w -pady 6
    }
    ttk::label $f.lchar -text "Character"
    ttk::frame $f.chars
    foreach c $::gk::voice::bit::characters {
        ttk::radiobutton $f.chars.$c -text $c -value $c -variable gk::voiced::v(character) \
            -command [list gk::voiced::apply character $c]
        pack $f.chars.$c -side left -padx 4
    }
    grid $f.lchar $f.chars -sticky w -pady 6
    ttk::entry $f.line -textvariable gk::voiced::line -width 40
    ttk::button $f.say -text "Say it" -command {gk::talk::speak $gk::voiced::line}
    grid $f.line $f.say -sticky w -pady 6
    ttk::label $f.note -textvariable gk::voiced::note -wraplength 420
    ttk::button $f.reset -text "Back to normal" -command gk::voiced::reset
    grid $f.note - -sticky w
    grid $f.reset -sticky w -pady 6
    return $w
}

# Puts one setting in the voice (one undo step), or tells why not. The
# window then shows the voice of now, also after a value that the check
# refuses. A value with no change stays out of the undo and of the file:
# a key that only moves the focus is a release on the slider too.
proc gk::voiced::apply {key {value ""}} {
    variable note
    if {$value eq "" && $key ne "base"} {set value $::gk::voiced::v($key)}
    variable formats
    if {[dict exists $formats $key]} {set value [format [dict get $formats $key] $value]}
    if {$value == [dict get [gk::voice::bit::get] $key]} {
        refresh
        set note ""
        return 1
    }
    gk::undo::checkpoint
    if {[catch {gk::voice::bit::change [list $key $value]} m]} {
        set note $m
        refresh
        return 0
    }
    gk::undo::checkpoint
    set note ""
    return 1
}

proc gk::voiced::reset {} {
    gk::undo::checkpoint
    gk::voice::bit::change {}
    gk::undo::checkpoint
}
