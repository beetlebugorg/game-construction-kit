# A column that scrolls up and down when the window is too short for it:
# a canvas with the frame of the column as a window item, and a scroll
# bar that shows only when the frame is taller than the canvas. The
# canvas asks for the width of the frame and for a small height, so the
# column never makes the window taller.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::scroll {}

# Makes the column W and gives the frame to fill: W.c.f.
proc gk::scroll::column {w} {
    ttk::frame $w
    canvas $w.c -highlightthickness 0 -borderwidth 0 -height 80 -width 10 \
        -background [gk::theme::color bg] -yscrollcommand [list $w.sb set]
    ttk::scrollbar $w.sb -orient vertical -command [list $w.c yview]
    ttk::frame $w.c.f
    $w.c create window 0 0 -anchor nw -window $w.c.f -tags f
    pack $w.c -side left -fill both -expand 1
    bind $w.c.f <Configure> [list gk::scroll::refit $w]
    bind $w.c <Configure> [list gk::scroll::refit $w]
    bind $w.c <MouseWheel> [list gk::scroll::wheel $w %D]
    # The wheel over each widget of the column scrolls it: each one gets
    # the bind tag GkScroll (in refit, as the editors fill the column).
    bind GkScroll <MouseWheel> {gk::scroll::wheelAt %W %D}
    bind GkScroll <Button-4> {gk::scroll::wheelAt %W 1}
    bind GkScroll <Button-5> {gk::scroll::wheelAt %W -1}
    return $w.c.f
}

# The wheel over widget W of a column.
proc gk::scroll::wheelAt {w delta} {
    while {$w ne "." && ![string match *.c.f $w]} {set w [winfo parent $w]}
    if {$w eq "."} return
    wheel [winfo parent [winfo parent $w]] $delta
}

# Gives each widget in F the bind tag GkScroll.
proc gk::scroll::tag {f} {
    set todo [list $f]
    while {[llength $todo]} {
        set todo [lassign $todo x]
        if {"GkScroll" ni [bindtags $x]} {bindtags $x [linsert [bindtags $x] 1 GkScroll]}
        lappend todo {*}[winfo children $x]
    }
}

proc gk::scroll::refit {w} {
    if {![winfo exists $w.c.f]} return
    set fw [winfo reqwidth $w.c.f]
    set fh [winfo reqheight $w.c.f]
    tag $w.c.f
    $w.c configure -width $fw -scrollregion [list 0 0 $fw $fh]
    if {$fh > [winfo height $w.c] + 1} {
        if {[winfo manager $w.sb] eq ""} {pack $w.sb -side right -fill y -before $w.c}
    } elseif {[winfo manager $w.sb] ne ""} {
        pack forget $w.sb
        $w.c yview moveto 0
    }
}

proc gk::scroll::wheel {w delta} {
    if {[winfo manager $w.sb] eq ""} return
    $w.c yview scroll [expr {$delta > 0 ? -1 : 1}] units
}
