# Bit, the helper of gamekit: a small pixel robot at the bottom left of
# the window, and the big button to talk. Bit shows its state at once:
#
#   idle       blinks now and then.
#   listening  green light, big eyes, and sound bars at its sides.
#   thinking   yellow light that blinks, eyes that look around.
#   speaking   pink light, a mouth that moves with the voice.
#   sorry      the eyes look down (a request that did not work).
#   download   as idle, with the bar of the download under Bit.
#
# The look of Bit is an avatar pack (src/avatar/pack.tcl): the frames of
# each state, the mouth shapes, and the blink. The pack that ships with
# gamekit is a separate work under CC BY-NC 4.0 in assets/bit/; a project
# can have its own (gk::avatar::dir). Each cell is one canvas rectangle,
# at 96 pixels for the width of the pack. A timer of 150 ms picks the
# frame of the state (its fps), draws the mouth shape of the moment over
# it (`mouth`, which the lip sync sets while Bit talks), the blink, and
# the bars.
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
    variable pack {}
    variable shape rest
}

# Reads the look of Bit: the pack of gk::avatar::dir, else the pack that
# ships with gamekit. Gives the problem of the pack of the project, or "".
proc gk::bit::loadPack {} {
    variable pack
    variable cell
    set problem ""
    if {[catch {gk::avatar::load [gk::avatar::dir]} p]} {
        set problem $p
        if {[catch {gk::avatar::load [gk::files::asset bit]} p]} {
            set p [dict create name none size {16 16} colors {} states {} mouth {anchor {0 0} on {} shapes {rest {.}}}]
        }
    }
    set pack $p
    lassign [dict get $pack size] pw ph
    set cell [expr {max(3, 96 / max($pw, $ph))}]
    return $problem
}

# The pack of Bit.
proc gk::bit::pack {} {
    variable pack
    return $pack
}

# Draws the look again after a change of the pack.
proc gk::bit::reload {} {
    variable w
    set problem [loadPack]
    if {$problem ne ""} {gk::log "Bit's look has a problem: $problem"}
    if {$w ne "" && [winfo exists $w]} {
        cells
        draw
    }
    # The window of the look shows the look of now, also after an undo,
    # so the next stroke starts from it.
    if {[info exists ::gk::looked::w] && [winfo exists $::gk::looked::w]} {catch gk::looked::pick}
    return $problem
}

# The cells of the canvas, one rectangle each.
proc gk::bit::cells {} {
    variable w
    variable cell
    variable pack
    $w delete cell
    lassign [dict get $pack size] pw ph
    set x0 [expr {$cell * 3}]
    for {set r 0} {$r < $ph} {incr r} {
        for {set c 0} {$c < $pw} {incr c} {
            set x [expr {$x0 + $c * $cell}]
            set y [expr {$r * $cell}]
            $w create rectangle $x $y [expr {$x + $cell}] [expr {$y + $cell}] -width 0 -tags [list cell c$r,$c]
        }
    }
    $w lower cell
}
proc gk::bit::build {w bubble} {
    variable cell
    loadPack
    set ::gk::bit::w $w
    set ::gk::bit::bubble $bubble
    set size 96
    canvas $w -width [expr {$size + 6 * $cell}] -height [expr {$size + 10}] \
        -highlightthickness 0 -borderwidth 0 -background [bg] -cursor hand2
    cells
    # The sound bars of the listen, at the sides.
    foreach side {l r} {
        foreach k {0 1 2} {
            $w create rectangle 0 0 0 0 -width 0 -fill [gk::theme::color spawn] -tags [list bar bar$side$k] -state hidden
        }
    }
    set x0 [expr {$cell * 3}]
    $w create rectangle $x0 [expr {$size + 3}] [expr {$x0 + $size}] [expr {$size + 9}] \
        -outline [gk::theme::color grid] -width 1 -tags pbox -state hidden
    $w create rectangle $x0 [expr {$size + 3}] $x0 [expr {$size + 9}] -width 0 \
        -fill [gk::theme::color spawn] -tags pbar -state hidden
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
    if {$s ni {idle listening thinking speaking sorry download}} {error "bad state \"$s\""}
    if {$s ne "speaking"} {set ::gk::bit::shape rest}
    set state $s
    set since [clock milliseconds]
    if {$w ne "" && [winfo exists $w]} {
        draw
        $w itemconfigure bar -state [expr {$s eq "listening" ? "normal" : "hidden"}]
    }
    return $since
}

# The grid of the state now, with the frame of the animation.
# Sets the mouth shape of the moment while Bit talks (the lip sync).
proc gk::bit::mouth {name} {
    variable shape
    variable state
    if {$shape eq $name} return
    set shape $name
    if {$state eq "speaking"} draw
}

# The grid of the moment: the frame of the state, the mouth, the blink.
proc gk::bit::grid {} {
    variable pack
    variable state
    variable tick
    variable since
    variable shape
    if {![dict exists $pack states $state frames]} {return {}}
    set frames [dict get $pack states $state frames]
    set fps [dict get $pack states $state fps]
    set i [expr {int(([clock milliseconds] - $since) * $fps / 1000.0) % [llength $frames]}]
    set g [lindex $frames $i]
    if {$state in [dict get $pack mouth on]} {
        set g [over $g [gk::avatar::mouth $pack [expr {$state eq "speaking" ? $shape : "rest"}]] {*}[dict get $pack mouth anchor]]
    }
    if {$state eq "idle" && $tick % 27 == 0 && [dict exists $pack blink]} {
        set g [over $g [lindex [dict get $pack blink frames] 0] {*}[dict get $pack blink anchor]]
    }
    return $g
}

# Grid G with grid TOP over it at X Y; "." of TOP keeps G.
proc gk::bit::over {g top x y} {
    set r $y
    foreach row $top {
        set line [lindex $g $r]
        set c $x
        foreach ch [split $row ""] {
            if {$ch ne "."} {set line [string replace $line $c $c $ch]}
            incr c
        }
        lset g $r $line
        incr r
    }
    return $g
}

proc gk::bit::draw {} {
    variable w
    variable pack
    if {$w eq "" || ![winfo exists $w]} return
    set colors [dict get $pack colors]
    set scheme [expr {$::gk::dark ? "dark" : "light"}]
    set remap [expr {[dict exists $pack schemes $scheme] ? [dict get $pack schemes $scheme] : {}}]
    set bg [bg]
    set r 0
    foreach row [grid] {
        set c 0
        foreach ch [split $row ""] {
            if {$ch eq "."} {
                set fill $bg
            } else {
                set fill [dict get $colors $ch]
                if {[dict exists $remap $fill]} {set fill [dict get $remap $fill]}
            }
            $w itemconfigure c$r,$c -fill $fill
            incr c
        }
        incr r
    }
    if {$::gk::bit::state eq "listening"} bars
}

proc gk::bit::bars {} {
    variable w
    variable cell
    variable tick
    set mid 48
    set x0 [expr {$cell * 3}]
    foreach side {l r} {
        foreach k {0 1 2} {
            set h [expr {$cell * (1 + (($tick + $k * 2) % 5))}]
            set x [expr {$side eq "l" ? $x0 - $cell * ($k + 1) * 0.9 : $x0 + 96 + $cell * $k * 0.9}]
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
    set size 96
    $w itemconfigure pbox -state normal
    $w itemconfigure pbar -state normal
    $w coords pbar $x0 [expr {$size + 3}] [expr {$x0 + $f * 96}] [expr {$size + 9}]
}

# Shows TEXT in the bubble. KIND: say (Bit talks), heard (the words of
# the person, dim), or hint. A text fades after a time for its length,
# three times as long with the setting captions long; a heard text, and
# each text with the setting captions stay, stays until the next one.
proc gk::bit::say {text {kind say}} {
    variable bubble
    variable fade
    if {$bubble eq "" || ![winfo exists $bubble]} return
    after cancel $fade
    set fg [expr {$kind eq "say" ? [gk::theme::color text] : [gk::theme::color dim]}]
    $bubble configure -text $text -foreground $fg
    set stay [gk::voice::setting captions]
    if {$kind ne "heard" && $text ne "" && $stay ne "stay"} {
        set ms [expr {max(4000, 300 * [llength [regexp -all -inline {\S+} $text]])}]
        if {$stay eq "long"} {set ms [expr {$ms * 3}]}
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
