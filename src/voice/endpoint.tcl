# When is the child done? The silence that ends a listen depends on the
# words so far, not on one fixed time:
#
#   now       words that are a whole command: undo, stop, be quiet.
#   command   another short command ("go to the sprites"). "Play" waits a
#             little more: "play ... a happy song" is a request.
#   done      a whole request: it starts with a verb or a question.
#   told      another sentence, such as "I want a ghost": it can go on.
#   short     one or two words that can go on.
#   open      the words cannot end here: a filler ("um"), a joining word
#             ("and", "with", "the"), a verb with no thing ("make"), or a
#             thing with no change ("make the platform").
#
# `wait TEXT` gives the silence in milliseconds, counted from the end of
# the voice. The rules look at the last word and at the first verb. They
# need no model, and a wrong "open" costs a second, while a wrong "done"
# cuts the child off, so a doubt goes to "open".
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::endpoint {
    variable times {now 300 command 450 play 750 done 700 told 1300 short 1300 open 1900}
    variable fillers {um uh uhm umm er erm hm hmm mm ah oh ooh}
    # The words that no sentence of a request ends with.
    variable joins {
        and or but so because cause cuz then if when while where than as like
        to with of for from into onto by under over behind between near above below about at inside
        a an the my your his her their our its some another every each
        is are was were am be should could would must gonna wanna
        i want wants need needs have has had get gets got
        very really no wait actually maybe also just
    }
    variable verbs {make let put add give draw paint turn change set move build create delete remove take color colour}
    # The other first words of a request.
    variable starts {
        what why how where who which when is are do does can play show open go jump tell talk say try stop start
        copy erase mirror flip fix slow speed swap shrink grow stretch use look help fill pick lock bring hide close
    }
    # The verbs that need a thing and then a change or a place.
    variable two {make turn change set put give move color colour paint}
}

proc gk::endpoint::words {text} {
    return [regexp -all -inline {[a-z0-9']+} [string map {\u2019 '} [string tolower $text]]]
}

proc gk::endpoint::kind {text} {
    variable fillers
    variable joins
    variable verbs
    variable starts
    variable two
    set words [words $text]
    if {![llength $words]} {return open}
    set last [lindex $words end]
    if {$last in $fillers || $last in $joins || [regexp {(,|-|\.\.\.|\u2026)\s*$} $text]} {return open}
    switch -- [lindex [gk::command::of $text] 0] {
        undo - halt - quiet {return now}
        play {return play}
        "" {}
        default {return command}
    }
    # The request starts at its first verb: "can you make the enemy".
    set i 0
    while {$i < [llength $words] && [lindex $words $i] ni $verbs} {incr i}
    set rest [lrange $words $i end]
    if {[llength $rest] == 1} {return open}
    if {[lindex $rest 0] in $two} {
        set second [lindex $rest 1]
        if {$second in {the this that these those my your his her it him them me} && [llength $rest] <= ($second in {it him them me this that} ? 2 : 3)} {return open}
        if {[lindex $rest 0] in {put give} && [llength $rest] <= 3} {return open}
        # "Put a coin on": a place comes. "Turn it on" is whole.
        if {[lindex $rest 0] eq "put" && $last in {on in up}} {return open}
    }
    if {[llength $words] <= 2} {return short}
    # The first word after "please", "can you", and the like.
    set first [lindex [split [gk::command::bare $text] " "] 0]
    if {$first ni $verbs && $first ni $starts} {return told}
    return done
}

proc gk::endpoint::wait {text} {
    variable times
    return [dict get $times [kind $text]]
}

# Whether TEXT has the words of a request at all: a sigh, "um", or "and"
# alone is none. "No" can be an answer to Bit.
proc gk::endpoint::speech {text} {
    variable fillers
    variable joins
    foreach w [words $text] {
        if {$w in {no wait really} || ($w ni $fillers && $w ni $joins)} {return 1}
    }
    return 0
}
