# The short commands of the voice: the words that the window does itself,
# at once and with no agent.
#
#   undo          "undo", "oops", "put it back"
#   halt          "stop": Bit's work, or the game when Bit does nothing
#   quiet         "be quiet": the voice of Bit
#   play          "play", "play the game", "let's play"
#   pause         "pause", "pause the game"
#   tab NAME      "go to the sprites", "show me the levels"
#
# `of TEXT` gives the command, or "" for a request of the agent. A
# command is the whole text: a polite word or the name of Bit at its
# start and its end drops off, and the rest must be equal to a phrase of
# the table. A text with one more word goes to the agent, so "stop the
# monster" and "play a happy song" are never taken for a command.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::command {
    variable phrases {
        undo {undo oops {oops undo} {undo that} {undo it} {undo this} {go back} {put it back} {put that back} {take it back}}
        halt {stop {stop it} {stop that} {stop stop} {stop stop stop} {stop now}}
        quiet {{be quiet} quiet shh hush {stop talking} {shush}}
        play {play {play it} {play game} {play the game} {play my game} {play our game} {lets play} {lets play it} {lets play the game}
            {start the game} {run the game} {i want to play} {i want to play the game} {i want to play my game}}
        pause {pause {pause it} {pause the game} {pause game}}
    }
    variable leads {{hey bit} {ok bit} {okay bit} bit please {can you} {could you} {can we} ok okay um uh oh now but bet then}
    variable tails {please now bit}
    variable show {{go to} {show me} show open {open up} {take me to} {switch to} {i want to see} {go back to} {can i see} {let me see}}
    variable tabs {
        sprites {sprite sprites}
        levels {level levels}
        sound {sound sounds}
        music {music {music tab} songs tunes}
        game game
    }
}

# TEXT in lower case with letters, digits, and single spaces only.
proc gk::command::plain {text} {
    set t [string map {' "" \u2019 ""} [string tolower $text]]
    return [join [regexp -all -inline {[a-z0-9]+} $t] " "]
}

# TEXT without the leads and the tails.
proc gk::command::bare {text} {
    variable leads
    variable tails
    set t [plain $text]
    set again 1
    while {$again} {
        set again 0
        foreach l $leads {
            if {[string match "$l *" $t]} {
                set t [string range $t [string length $l]+1 end]
                set again 1
            }
        }
        foreach l $tails {
            if {[string match "* $l" $t]} {
                set t [string range $t 0 end-[expr {[string length $l] + 1}]]
                set again 1
            }
        }
    }
    return $t
}

proc gk::command::of {text} {
    variable phrases
    variable show
    variable tabs
    set t [bare $text]
    # "OK, stop now" has its phrase with and without the tail.
    dict for {name list} $phrases {
        if {$t in $list} {return $name}
    }
    foreach s $show {
        if {![string match "$s *" $t]} continue
        set noun [regsub {^(the|my|our|all the|all my) } [string range $t [string length $s]+1 end] ""]
        set noun [regsub { (tab|page|editor)$} $noun ""]
        dict for {tab names} $tabs {
            # "Go to the sprides": the model misses one letter.
            if {$noun in $names || ([string length $noun] >= 6 && [gk::names::distance $noun [lindex $names end]] <= 1)} {
                return [list tab $tab]
            }
        }
    }
    return ""
}
