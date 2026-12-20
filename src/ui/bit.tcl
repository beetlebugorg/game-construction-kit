# Bit, the helper of gamekit: a small pixel robot at the bottom left of
# the window, and the big button to talk. Bit shows its state at once:
#
#   idle       blinks now and then.
#   listening  green light, big eyes, and sound bars at its sides.
#   thinking   yellow light that blinks, eyes that look around.
#   speaking   pink light, a mouth that opens and shuts.
#   sorry      the eyes look down (a request that did not work).
#
# The picture is a grid of 16 x 16 cells, one canvas rectangle each, at
# 6 pixels a cell. The art (the grid and its colors) is a separate work
# under CC BY-NC 4.0 in assets/bit/bit.txt (licenses/game-assets.txt);
# this file reads it at the build of Bit. A state recolors the cells; a timer of 150 ms moves
# the eyes, the mouth, and the bars. Under Bit, a bar shows the download
# of the speech model.
#
# The bubble next to Bit shows the words: what Bit heard (dim, while the
# child talks) and what Bit says. A text fades after a time that grows
# with its length.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::bit {
    variable w ""
    variable bubble ""
    variable state idle
    variable tick 0
    variable timer ""
    variable fade ""
    variable cell 6
    variable progress -1
    variable since 0
    variable art {}
    variable colors {}
    variable lights {}
}

# Reads the art of assets/bit/bit.txt. With no file, Bit is an empty
# grid.
proc gk::bit::loadArt {} {
    variable art
    variable colors
    variable lights
    set file [gk::files::asset bit/bit.txt]
    if {$file eq ""} {
        set art [lrepeat 16 [string repeat . 16]]
        return
    }
    set ch [open $file r]
    set d [read $ch]
    close $ch
    regsub -all -line {^#.*$} $d {} d
    set art [dict get $d art]
    set colors [dict get $d colors]
    set lights [dict get $d lights]
    if {!$::gk::dark && [dict exists $d lightsLight]} {set lights [dict get $d lightsLight]}
}

proc gk::bit::build {w bubble} {
    variable cell
    variable art
    loadArt
    set ::gk::bit::w $w
    set ::gk::bit::bubble $bubble
    set size [expr {16 * $cell}]
    canvas $w -width [expr {$size + 2 * $cell * 3}] -height [expr {$size + 10}] \
        -highlightthickness 0 -borderwidth 0 -background [bg] -cursor hand2
    set x0 [expr {$cell * 3}]
    set r 0
    foreach row $art {
        for {set c 0} {$c < 16} {incr c} {
            set x [expr {$x0 + $c * $cell}]
            set y [expr {$r * $cell}]
            $w create rectangle $x $y [expr {$x + $cell}] [expr {$y + $cell}] -width 0 -tags [list cell c$r,$c]
        }
        incr r
    }
    # The sound bars of the listen, at the sides.
    foreach {side x} [list l [expr {$cell}] r [expr {$x0 + 16 * $cell + $cell}]] {
        foreach k {0 1 2} {
            $w create rectangle 0 0 0 0 -width 0 -fill [dict get $::gk::bit::lights listening] -tags [list bar bar$side$k] -state hidden
        }
    }
    $w create rectangle $x0 [expr {$size + 3}] [expr {$x0 + 16 * $cell}] [expr {$size + 9}] \
        -outline [gk::theme::color grid] -width 1 -tags pbox -state hidden
    $w create rectangle $x0 [expr {$size + 3}] $x0 [expr {$size + 9}] -width 0 \
        -fill [dict get $::gk::bit::lights listening] -tags pbar -state hidden
    draw
    animate
    return $w
}

# The background of the window (--bg of the pixel theme), so Bit stands
# on the bar with no box.
proc gk::bit::bg {} {
    return [gk::theme::color bg]
}

proc gk::bit::state {} {
    variable state
    return $state
}

# Sets the state. Gives the time of the change in ms, for the tests of
# the latency.
proc gk::bit::mood {s} {
    variable state
    variable since
    variable w
    if {$s ni {idle listening thinking speaking sorry}} {error "bad state \"$s\""}
    set state $s
    set since [clock milliseconds]
    if {$w ne "" && [winfo exists $w]} {
        draw
        $w itemconfigure bar -state [expr {$s eq "listening" ? "normal" : "hidden"}]
    }
    return $since
}

# The grid of the state now, with the frame of the animation.
proc gk::bit::grid {} {
    variable art
    variable state
    variable tick
    set g {}
    foreach row $art {lappend g [split $row ""]}
    set eyes {7 8}
    set dx 0
    switch $state {
        idle {
            if {$tick % 27 == 0} {set eyes {8}}
        }
        listening {set eyes {6 7 8}}
        thinking {
            set eyes {6 7}
            set dx [lindex {0 1 0 -1} [expr {($tick / 4) % 4}]]
        }
        sorry {set eyes {8 9}}
    }
    # Clear the eyes of the art, then draw them.
    foreach r {6 7 8 9} {
        foreach c {5 6 9 10} {
            if {[lindex $g $r $c] eq "e"} {lset g $r $c b}
        }
    }
    foreach r $eyes {
        foreach c {5 6 9 10} {lset g $r [expr {$c + $dx}] e}
    }
    if {$state eq "speaking" && $tick % 2} {
        foreach c {6 7 8 9} {lset g 11 $c r}
        foreach c {6 9} {lset g 11 $c m}
    }
    if {$state eq "sorry"} {
        foreach c {6 7 8 9} {lset g 10 $c b}
        foreach c {7 8} {lset g 10 $c m}
        foreach c {6 9} {lset g 11 $c m}
    }
    return $g
}

proc gk::bit::draw {} {
    variable w
    variable colors
    variable lights
    variable state
    variable tick
    if {$w eq "" || ![winfo exists $w]} return
    set light [dict get $lights $state]
    if {$state eq "thinking" && ($tick / 3) % 2} {set light #8a6d1a}
    set bg [bg]
    set r 0
    foreach row [grid] {
        set c 0
        foreach ch $row {
            switch $ch {
                . {set fill $bg}
                a {set fill $light}
                d {set fill [gk::theme::color grid]}
                o - s {set fill [expr {$::gk::dark ? "#e8eefc" : [dict get $colors $ch]}]}
                default {set fill [dict get $colors $ch]}
            }
            $w itemconfigure c$r,$c -fill $fill
            incr c
        }
        incr r
    }
    if {$state eq "listening"} bars
}

proc gk::bit::bars {} {
    variable w
    variable cell
    variable tick
    set mid [expr {8 * $cell}]
    set x0 [expr {$cell * 3}]
    foreach side {l r} {
        foreach k {0 1 2} {
            set h [expr {$cell * (1 + (($tick + $k * 2) % 5))}]
            set x [expr {$side eq "l" ? $x0 - $cell * ($k + 1) * 0.9 : $x0 + 16 * $cell + $cell * $k * 0.9}]
            $w coords bar$side$k $x [expr {$mid - $h / 2}] [expr {$x + $cell * 0.6}] [expr {$mid + $h / 2}]
        }
    }
}

proc gk::bit::animate {} {
    variable tick
    variable timer
    variable state
    incr tick
    if {$state ne "idle" || $tick % 27 < 2} draw
    set timer [after 150 gk::bit::animate]
}

# The bar of the download: F from 0 to 1, or -1 to hide it.
proc gk::bit::progress {f} {
    variable w
    variable cell
    variable progress $f
    if {$w eq "" || ![winfo exists $w]} return
    if {$f < 0} {
        $w itemconfigure pbox -state hidden
        $w itemconfigure pbar -state hidden
        return
    }
    set x0 [expr {$cell * 3}]
    set size [expr {16 * $cell}]
    $w itemconfigure pbox -state normal
    $w itemconfigure pbar -state normal
    $w coords pbar $x0 [expr {$size + 3}] [expr {$x0 + $f * 16 * $cell}] [expr {$size + 9}]
}

# Shows TEXT in the bubble. KIND: say (Bit talks), heard (the words of
# the child, dim), or hint. A text fades after a time for its length;
# a heard text stays until the next one.
proc gk::bit::say {text {kind say}} {
    variable bubble
    variable fade
    if {$bubble eq "" || ![winfo exists $bubble]} return
    after cancel $fade
    set fg [expr {$kind eq "say" ? [gk::theme::color text] : [gk::theme::color dim]}]
    $bubble configure -text $text -foreground $fg
    if {$kind ne "heard" && $text ne ""} {
        set ms [expr {max(4000, 300 * [llength $text])}]
        set fade [after $ms [list gk::bit::fade 0]]
    }
}

proc gk::bit::text {} {
    variable bubble
    if {$bubble eq "" || ![winfo exists $bubble]} {return ""}
    return [$bubble cget -text]
}

proc gk::bit::fade {step} {
    variable bubble
    variable fade
    if {![winfo exists $bubble]} return
    if {$step == 0} {
        $bubble configure -foreground [gk::theme::color dim]
        set fade [after 600 [list gk::bit::fade 1]]
    } else {
        $bubble configure -text ""
    }
}
