# The first words of Bit after a request, said at once while the agent
# works: "make this longer" gives "OK, making it longer!". The rules: drop
# "please" and "can you"; a verb of a known list goes to its -ing form;
# this and that go to "it", me and my to "you" and "your". A question
# gives "Let me look!", a long request "OK, on it!", and the rest "OK,
# let me try!".
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::ack {
    variable verbs {
        make making change changing add adding put putting give giving
        move moving paint painting draw drawing turn turning remove removing
        delete deleting take taking set setting fix fixing play playing
        build building color coloring colour colouring swap swapping
        flip flipping slow slowing speed speeding open opening show showing
        try trying use using let letting copy copying erase erasing
        mirror mirroring shrink shrinking grow growing stretch stretching
    }
    variable swaps {this it that it me you my your i you mine yours}
    variable questions {what why how where who which when is are does do can could will}
}

proc gk::ack::phrase {text} {
    variable verbs
    variable swaps
    variable questions
    set t [string tolower [string trim $text]]
    set q [expr {[string index $t end] eq "?"}]
    regsub -all {[^a-z0-9' ]} $t " " t
    set words [regexp -all -inline {\S+} $t]
    # Each pass strips the leads that match the first words. A pass
    # repeats until no lead matches, so "Bit, can you" strips both.
    set polite 0
    set again 1
    while {$again} {
        set again 0
        foreach lead {{please} {can you} {could you} {will you} {would you} {hey bit} {bit}} {
            set n [llength $lead]
            if {[lrange $words 0 [expr {$n - 1}]] eq $lead} {
                set words [lrange $words $n end]
                set again 1
                set polite 1
            }
        }
    }
    # "Can you jump?" is a request. With a question word after the lead,
    # as in "could you tell me why?", it stays a question. "When" is not in
    # the list: "can you jump when I press up?" is a request.
    if {$polite} {
        set asks 0
        foreach w $words {if {$w in {what why how where who which}} {set asks 1}}
        set q [expr {$q && $asks}]
    }
    if {[lindex $words end] eq "please"} {set words [lrange $words 0 end-1]}
    if {![llength $words]} {return "OK!"}
    set first [lindex $words 0]
    if {[dict exists $verbs $first]} {
        set rest {}
        foreach w [lrange $words 1 end] {
            lappend rest [expr {[dict exists $swaps $w] ? [dict get $swaps $w] : $w}]
        }
        if {[llength $rest] > 5} {return "OK, on it!"}
        return [string trim "OK, [dict get $verbs $first] [join $rest " "]"]!
    }
    if {$q || $first in $questions} {return "Let me look!"}
    return "OK, let me try!"
}
