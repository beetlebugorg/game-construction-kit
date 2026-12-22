# The drawer of the log: the turns of the talk with the agent (what the
# child said, the tools that the agent used, its answers, and the
# errors), hidden by default. The grown-ups' menu and Ctrl+L open it.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::drawer {
    variable w ""
    variable shown 0
    variable lines {}
}

proc gk::drawer::build {w} {
    set ::gk::drawer::w $w
    ttk::frame $w
    ttk::label $w.title -text "What Bit did" -font [gk::theme::font title]
    text $w.text -width 40 -wrap word -font [gk::theme::font mono] -relief flat -borderwidth 0 -state disabled
    pack $w.title -side top -anchor w -padx 8 -pady {8 4}
    pack $w.text -side top -fill both -expand 1 -padx 8 -pady {0 8}
    variable lines
    foreach {kind text} $lines {put $kind $text}
    return $w
}

proc gk::drawer::add {kind text} {
    variable lines
    if {$kind ni {you bit done tool error}} {error "no kind of line \"$kind\""}
    lappend lines $kind $text
    if {[llength $lines] > 800} {set lines [lrange $lines end-599 end]}
    put $kind $text
}

proc gk::drawer::put {kind text} {
    variable w
    if {$w eq "" || ![winfo exists $w.text]} return
    set label [dict get {you "You:" bit "Bit:" done "Bit:" tool "  (tool)" error "  (error)"} $kind]
    $w.text configure -state normal
    $w.text insert end "$label $text\n"
    # The text keeps the last 400 lines, as the list keeps its last 300
    # turns.
    set n [expr {int([$w.text index end]) - 1}]
    if {$n > 400} {$w.text delete 1.0 [expr {$n - 400 + 1}].0}
    $w.text see end
    $w.text configure -state disabled
}

proc gk::drawer::toggle {} {
    variable shown
    variable w
    set shown [expr {!$shown}]
    if {$shown} {
        pack $w -in .main -side right -fill y -before .main.tabs
    } else {
        pack forget $w
    }
}
