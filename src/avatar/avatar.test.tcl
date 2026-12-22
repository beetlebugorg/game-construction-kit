# Tests of Bit's look: the pack that ships with gamekit, a bad pack, a
# round trip of save and load, and the lip sync by the level of a sound.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

# A WAV file of 16-bit PCM at 1000 Hz: one value for each step of 50
# samples (1/20 s).
proc gk::test::wav {steps} {
    set data ""
    foreach v $steps {
        for {set i 0} {$i < 50} {incr i} {append data [binary format s [expr {$i % 2 ? $v : -$v}]]}
    }
    set fmt [binary format ssiiss 1 1 1000 2000 2 16]
    return RIFF[binary format i [expr {4 + 8 + 16 + 8 + [string length $data]}]]WAVEfmt\x20[binary format i 16]$fmt[string cat data [binary format i [string length $data]]]$data
}

test lipsync-levels {
    set levels [gk::lipsync::envelope [gk::test::wav {0 1000 4000 9000 20000}] 20]
    lmap v $levels {gk::lipsync::shape $v}
} {rest rest E A open}

test lipsync-extensible {
    set plain [gk::lipsync::envelope [gk::test::wav {0 1000 4000 9000 20000}] 20]
    set fmt [binary format ssiiss 65534 1 1000 2000 2 16][binary format ss 22 16][binary format i 4][binary format su 1][string repeat \x00 14]
    set w [gk::test::wav {0 1000 4000 9000 20000}]
    set data [string range $w [expr {12 + 8 + 16 + 8}] end]
    set ext RIFF[binary format i [expr {4 + 8 + 40 + 8 + [string length $data]}]]WAVEfmt\x20[binary format i 40]${fmt}data[binary format i [string length $data]]$data
    expr {[gk::lipsync::envelope $ext 20] eq $plain}
} 1

test lipsync-not-wav {
    catch {gk::lipsync::envelope "hello"} m
    set m
} {not a WAV file}

test avatar-builtin {
    set p [gk::avatar::load [gk::files::asset bit]]
    list [dict get $p name] [gk::avatar::check $p] [lsort [dict keys [dict get $p states]]] [expr {[gk::avatar::mouth $p U] eq [dict get $p mouth shapes open]}]
} {Bit {} {download idle listening sorry speaking thinking} 1}

test avatar-bad {
    set p [gk::avatar::load [gk::files::asset bit]]
    dict unset p mouth shapes open
    dict set p states sorry frames {}
    gk::avatar::check $p
} {{I need a picture for sorry} {I need my mouth to talk: the shape open is missing}}

test avatar-bad-folder {
    set dir [file join [gk::test::tempdir] badpack]
    file mkdir $dir
    set f [open [file join $dir avatar.json] w]
    puts $f {{"name":"x","size":[16,16],"states":{"idle":{"fps":1,"frames":["../secret.png"]}},"mouth":{"anchor":[0,0],"shapes":{}}}}
    close $f
    catch {gk::avatar::load $dir} m
    set m
} {the file name "../secret.png" is not a plain PNG name}

test avatar-round-trip {
    set p [gk::avatar::load [gk::files::asset bit]]
    set dir [file join [gk::test::tempdir] trip]
    gk::avatar::save $p $dir
    set q [gk::avatar::load $dir]
    set same 1
    foreach s {idle thinking sorry} {
        foreach a [dict get $p states $s frames] b [dict get $q states $s frames] {
            set ca [lmap row $a {string map [dict get $p colors] [join [split $row ""] " "]}]
            set cb [lmap row $b {string map [dict get $q colors] [join [split $row ""] " "]}]
            if {$ca ne $cb} {set same 0}
        }
    }
    list $same [dict get $q mouth anchor] [llength [dict get $q states thinking frames]]
} {1 {6 10} 8}

test avatar-save-bad-shape-keeps-files {
    set p [gk::avatar::load [gk::files::asset bit]]
    set dir [file join [gk::test::tempdir] badshape]
    gk::avatar::save $p $dir
    set before [glob -directory $dir *.png]
    dict set p mouth shapes x/y [dict get $p mouth shapes open]
    catch {gk::avatar::save $p $dir} m
    list [string match "*plain file name*" $m] [expr {[glob -directory $dir *.png] eq $before}]
} {1 1}

test avatar-reset-keeps-other-files {
    gk::avatar::edit::reset
    set own [gk::avatar::edit::own]
    file mkdir $own
    set f [open [file join $own LICENSE.txt] w]
    puts $f "a note"
    close $f
    gk::avatar::edit::change {name {Kept note}}
    gk::avatar::edit::reset
    set r [list [file exists [file join $own LICENSE.txt]] [file exists [file join $own avatar.json]]]
    file delete [file join $own LICENSE.txt]
    set r
} {1 0}

test avatar-state-needs-frame {
    catch {gk::avatar::edit::change {state idle rows {a}}} m
    set m
} {say which frame and the picture for it}

test avatar-scheme-follows-color {
    gk::avatar::edit::reset
    set p [gk::bit::pack]
    set k [lindex [dict keys [dict get $p colors]] 0]
    dict set p schemes dark [list [dict get $p colors $k] #331100]
    gk::avatar::save $p [gk::avatar::edit::own]
    gk::bit::reload
    gk::avatar::edit::change [dict create colors [dict create $k #00ff00]]
    set s [dict get [gk::bit::pack] schemes dark]
    gk::avatar::edit::reset
    set s
} {{#00ff00} #331100}

# Bit changes itself through the MCP tools: a hat on each frame, a new
# color, a refused change, the undo of a change, and the reset.
test avatar-tool-hat {
    gk::tools::avatar {action set fields {colors {z #c83a3a} paint {5 0 {zzzzzz}} name {Bit with a hat}}}
    set p [gk::bit::pack]
    set hat [string index [lindex [dict get $p states thinking frames] 3 0] 5]
    set r [list [dict get $p name] [dict get $p colors $hat] [file exists [gk::files::abs .gamekit/avatar/avatar.json]]]
    gk::undo::oops
    lappend r [dict get [gk::bit::pack] name]
    gk::tools::avatar {action reset}
    set r
} {{Bit with a hat} #c83a3a 1 Bit}

test avatar-tool-refused {
    catch {gk::tools::avatar {action set fields {shape open rows {}}}} m
    list $m [dict get [gk::bit::pack] name]
} {{I can't do that: I need my mouth to talk: the shape open is empty. I kept my look.} Bit}

# Fields with a wrong form are refused with a reason, and the look stays.
test avatar-tool-bad-fields {
    gk::avatar::edit::reset
    set open [format %c 123]
    set out {}
    foreach f [list {name {}} {anchor {x y}} {colors {}} {colors {A}} "name ${open}un" {} {colour {A #00ff00}} \
        {paint {0 0}} {paint {a b {AA}}} {shape open} {shape nope rows {A}} {rows {A}}] {
        lappend out [catch {gk::tools::avatar [list action set fields $f]} m] [regsub {[:,].*} $m ""]
    }
    lappend out [file exists [gk::files::abs .gamekit/avatar/avatar.json]]
} {1 {I need a name} 1 {the anchor is x and y of my mouth} 1 {colors is a dict of a letter and a color}\
 1 {colors is a dict of a letter and a color} 1 {fields is a dict like} 1 {fields is a dict like}\
 1 {I don't know the field "colour" of my look} 1 {paint is x} 1 {paint is x}\
 1 {say the rows of the mouth shape open} 1 {there is no mouth shape "nope"} 1 {rows needs a state and a frame} 0}

# A later row that is wider than the first is off the picture too.
test avatar-paint-wide-row {
    catch {gk::avatar::edit::change [list paint [list 0 0 [list A [string repeat A 40]]]]} m
    set m
} {the paint goes off the picture}

test voice-tool {
    gk::tools::voice {action set fields {character robot strength 0.8 pitch -3}}
    set v [gk::voice::bit::get]
    set r [list [dict get $v character] [dict get $v pitch]]
    catch {gk::tools::voice {action set fields {speed 9}}} m
    lappend r $m
    gk::undo::oops
    lappend r [dict get [gk::voice::bit::get] character]
    gk::tools::voice {action reset}
    set r
} {robot -3 {the speed goes from 0.5 to 2} none}

test voice-robot-effect {
    set w [gk::test::wav {10000 10000}]
    set out [gk::voice::bit::effect $w {character robot strength 1.0}]
    list [string length $out] [string length $w] [expr {$out ne $w}]
} [list [string length [gk::test::wav {10000 10000}]] [string length [gk::test::wav {10000 10000}]] 1]

# The views of a grown-up: a stroke in the look, a refused change (an
# empty mouth shape), and a slider of the voice.
test looked-stroke {
    gk::looked::show
    set all [gk::looked::parts]
    $gk::looked::w.left.parts selection clear 0 end
    $gk::looked::w.left.parts selection set [lsearch -exact -index 0 $all "idle 0"]
    gk::looked::pick
    set gk::looked::color [lindex [dict keys [dict get [gk::bit::pack] colors]] 0]
    gk::looked::paint 10 10
    set ok [gk::looked::commit]
    set changed [file exists [gk::files::abs .gamekit/avatar/avatar.json]]
    $gk::looked::w.left.parts selection clear 0 end
    $gk::looked::w.left.parts selection set [lsearch -exact -index 0 [gk::looked::parts] "mouth rest"]
    gk::looked::pick
    set gk::looked::grid {}
    gk::looked::commit
    set note $gk::looked::note
    gk::avatar::edit::reset
    destroy $gk::looked::w
    list $ok $changed [string match "I can't do that: *" $note]
} {1 1 1}

test voiced-slider {
    gk::voiced::show
    set gk::voiced::v(pitch) 5.04
    gk::voiced::apply pitch
    set r [dict get [gk::voice::bit::get] pitch]
    gk::voiced::reset
    lappend r [dict get [gk::voice::bit::get] pitch]
    destroy $gk::voiced::w
    set r
} {5.0 0}

# The letters of the colors stay after a save, so the swatch that is
# selected paints its own color in each stroke.
test looked-letters-stay {
    gk::avatar::edit::reset
    gk::looked::show
    set before [dict get [gk::bit::pack] colors]
    set gk::looked::color [lindex [dict keys $before] 3]
    set want [lindex [dict values $before] 3]
    gk::looked::paint 10 10
    gk::looked::commit
    gk::looked::paint 50 10
    gk::looked::commit
    set after [dict get [gk::bit::pack] colors]
    set row [lindex [gk::looked::stored] 0]
    set r [list [expr {$before eq $after}] \
        [expr {[dict get $after [string index $row 0]] eq $want}] [expr {[dict get $after [string index $row 1]] eq $want}]]
    gk::avatar::edit::reset
    destroy $gk::looked::w
    set r
} {1 1 1}

# A click outside the cells, or a paint of the same color, changes no
# file and adds no undo step.
test looked-no-change {
    gk::avatar::edit::reset
    gk::looked::show
    set n [llength $gk::undo::stack]
    gk::looked::paint 5000 5000
    set r [list [gk::looked::commit] [file exists [gk::files::abs .gamekit/avatar/avatar.json]] [expr {[llength $gk::undo::stack] - $n}]]
    destroy $gk::looked::w
    set r
} {1 0 0}

# A new color with no cell stays, with a swatch that is selected, and it
# paints. The undo removes the swatch.
test looked-new-color {
    gk::avatar::edit::reset
    gk::looked::show
    set c $gk::looked::w.main.colors
    set n [llength [lsearch -all -glob [winfo children $c] *.c?]]
    rename tk_chooseColor gk::test::chooseColor
    proc tk_chooseColor {args} {return #FF8800}
    try {
        gk::looked::newColor
        set k $gk::looked::color
        set r [list [dict get [gk::bit::pack] colors $k] [expr {[llength [lsearch -all -glob [winfo children $c] *.c?]] - $n}] [$c.c$k cget -background]]
        gk::looked::paint 10 10
        lappend r [gk::looked::commit] [expr {[string index [lindex [gk::looked::stored] 0] 0] eq $k}]
        # The same color again selects the swatch.
        set gk::looked::color .
        gk::looked::newColor
        lappend r [expr {$gk::looked::color eq $k}] [expr {[llength [lsearch -all -glob [winfo children $c] *.c?]] - $n}]
        gk::undo::oops
        gk::undo::oops
        lappend r [expr {[llength [lsearch -all -glob [winfo children $c] *.c?]] - $n}] [expr {$gk::looked::color in [dict keys [dict get [gk::bit::pack] colors]]}]
    } finally {
        rename tk_chooseColor {}
        rename gk::test::chooseColor tk_chooseColor
    }
    gk::avatar::edit::reset
    destroy $gk::looked::w
    set r
} {{#ff8800} 1 #ff8800 1 1 1 1 0 1}

# "none" stays selected after a stroke, and a look with no color selects
# it.
test looked-none {
    gk::avatar::edit::reset
    gk::looked::show
    set gk::looked::color .
    gk::looked::paint 130 10
    gk::looked::commit
    set r [list $gk::looked::color [string index [lindex [gk::looked::stored] 0] 3]]
    set gk::looked::color b
    set keep [gk::bit::pack]
    dict set gk::bit::pack colors {}
    gk::looked::colors
    lappend r $gk::looked::color
    set gk::bit::pack $keep
    # The line under the swatches shows the color that paints.
    gk::looked::colors
    set gk::looked::color c
    set c $gk::looked::w.main.colors
    foreach m {mnone mcb mcc} {
        lappend r [expr {[$c.$m cget -background] eq [gk::theme::color text]}]
    }
    gk::avatar::edit::reset
    destroy $gk::looked::w
    set r
} {. . . 0 0 1}

test looked-keys {
    gk::avatar::edit::reset
    gk::looked::show
    set gk::looked::cursor {0 0}
    set gk::looked::color [lindex [dict keys [dict get [gk::bit::pack] colors]] 1]
    update
    set c $gk::looked::w.main.c
    focus -force $c
    event generate $c <Right>
    event generate $c <Down>
    event generate $c <Left>
    event generate $c <Up>
    event generate $c <Right>
    event generate $c <Return>
    set r [list $gk::looked::cursor [expr {[string index [lindex [gk::looked::stored] 0] 1] eq $gk::looked::color}]]
    event generate $c <Delete>
    lappend r [string index [lindex [gk::looked::stored] 0] 1] [llength [$c find withtag cursor]]
    gk::avatar::edit::reset
    destroy $gk::looked::w
    set r
} {{1 0} 1 . 2}

# A look with 16 colors has room for a new one when a color has no cell.
test avatar-colors-room {
    gk::avatar::edit::reset
    set n [dict size [dict get [gk::bit::pack] colors]]
    foreach k [lrange {q r s t u v w x} 0 [expr {16 - $n}]] v {1 2 3 4 5 6 7 8} {
        if {$k ne ""} {gk::avatar::edit::change [list colors [list $k #0${v}0000]]}
    }
    set colors [dict get [gk::bit::pack] colors]
    set r [list [dict size $colors] [dict exists $colors q] [dict exists $colors r]]
    gk::avatar::edit::reset
    set r
} {16 0 1}

# PNGs of another program with new colors load, also when avatar.json
# names 16 colors.
test avatar-colors-stale {
    set p [gk::avatar::load [gk::files::asset bit]]
    set dir [file join [gk::test::tempdir] stale]
    gk::avatar::save $p $dir
    set f [open [file join $dir avatar.json]]
    set text [read $f]
    close $f
    set names {}
    foreach k [split abcdefghijklmnop ""] {lappend names "\"$k\": \"#0000[format %02x [scan $k %c]]\""}
    regsub {"colors": \{[^\}]*\}} $text "\"colors\": {[join $names ,]}" text
    set f [open [file join $dir avatar.json] w]
    puts $f $text
    close $f
    set q [gk::avatar::load $dir]
    list [expr {[dict get $q colors] eq [dict get $p colors]}] [string match *#000061* $text]
} {1 1}

# The window of the voice shows voice.json again when it opens, after a
# change of Bit, after an undo, and after a refused value.
test voiced-follows {
    gk::voice::bit::change {}
    gk::voiced::show
    gk::voice::bit::change {pitch 3}
    gk::voiced::show
    set r [list $gk::voiced::v(pitch) $gk::voiced::shown(pitch)]
    gk::voiced::apply speed 1.5
    gk::undo::oops
    lappend r $gk::voiced::shown(speed)
    lappend r [gk::voiced::apply pitch 13] $gk::voiced::shown(pitch) $gk::voiced::note
    gk::voiced::reset
    destroy $gk::voiced::w
    set r
} {3 3.0 1.00 0 3.0 {the pitch goes from -12 to 12}}

# The arrow keys change a slider and voice.json, with the number in its
# format. A key that moves nothing writes no file.
test voiced-keys {
    gk::voice::bit::change {}
    gk::voiced::show
    update
    set f $gk::voiced::w.f
    focus -force $f.strength
    event generate $f.strength <KeyRelease-Tab>
    set r [file exists [gk::files::abs .gamekit/voice.json]]
    event generate $f.strength <KeyPress-Right>
    lappend r $gk::voiced::shown(strength)
    event generate $f.strength <KeyRelease-Right>
    lappend r [dict get [gk::voice::bit::get] strength]
    focus -force $f.pitch
    event generate $f.pitch <KeyPress-Right>
    lappend r $gk::voiced::shown(pitch)
    event generate $f.pitch <KeyRelease-Right>
    lappend r [dict get [gk::voice::bit::get] pitch]
    gk::voiced::reset
    destroy $f
    destroy $gk::voiced::w
    set r
} {0 0.51 0.51 0.2 0.2}
