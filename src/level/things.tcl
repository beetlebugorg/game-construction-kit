# The types of the objects of a level and their settings.
#
# Four kinds of object have settings with plain names, a few values
# each, and a default:
#
#   enemy     speed 1 to 5, moves walk, fly, or stay, range 1 to 12
#   coin      points 1 to 100
#   door      to (the name of a level), locked no or yes
#   platform  moves still, left-right, or up-down, speed 1 to 5,
#             range 1 to 12
#
# The range is in tiles on each side of the place of the object. The
# settings live in the props of the object. `settings` reads them with
# the defaults filled in; it also reads the props of older levels
# (walk 1, fly 1, wander 1, radius N, range {A B}). `change` sets one
# setting of one object, of a list of objects, or of each object of a
# kind: to a value, or one step `more` or `less` (for a list of words:
# the next or the one before). `word` turns the words of a child into a
# setting and a step: "faster" is speed more, "farther" is range more.
# `pick` finds the objects that words name: an id, a list of ids, a kind
# ("coin" or "coins"), or all.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::things {
    # For each kind, its settings: name, then {low high default} for a
    # number or {words default} for a choice; door to is any text.
    variable types {
        enemy {speed {1 5 2} moves {{walk fly stay} walk} range {1 12 4}}
        coin {points {1 100 10}}
        door {to {text ""} locked {{no yes} no}}
        platform {moves {{still left-right up-down} left-right} speed {1 5 2} range {1 12 3}}
    }
    variable words {
        faster {speed more} quicker {speed more} slower {speed less}
        farther {range more} further {range more} wider {range more} longer {range more}
        closer {range less} shorter {range less} narrower {range less}
        richer {points more} poorer {points less} bigger {points more} smaller {points less}
        locked {locked yes} lock {locked yes} unlocked {locked no} unlock {locked no} open {locked no}
        walk {moves walk} fly {moves fly} stay {moves stay} still {moves still}
        stop {moves still} sideways {moves left-right} up {moves up-down} down {moves up-down}
    }
    # The plurals that `pick` knows, beside the kind with an s.
    variable plurals {enemies enemy monsters enemy monster enemy bad enemy baddies enemy money coin}
}

proc gk::things::kinds {} {
    variable types
    dict keys $types
}

# The settings of kind KIND, in order, or {} for a kind with none.
proc gk::things::names {kind} {
    variable types
    if {![dict exists $types $kind]} {return {}}
    dict keys [dict get $types $kind]
}

# The rule of setting KEY of KIND: {number LOW HIGH DEFAULT},
# {choice WORDS DEFAULT}, or {text DEFAULT}.
proc gk::things::rule {kind key} {
    variable types
    if {![dict exists $types $kind $key]} {error "this $kind has no setting \"$key\": it has [join [names $kind] {, }]"}
    set r [dict get $types $kind $key]
    if {[lindex $r 0] eq "text"} {return $r}
    if {[llength $r] == 2} {return [list choice {*}$r]}
    return [list number {*}$r]
}

# The settings of object O, from its props, with the defaults.
proc gk::things::settings {o} {
    set kind [dict get $o kind]
    set p [expr {[dict exists $o props] ? [dict get $o props] : {}}]
    set out {}
    foreach key [names $kind] {
        set r [rule $kind $key]
        set v [lindex $r end]
        if {[dict exists $p $key]} {
            set v [dict get $p $key]
        } elseif {$key eq "moves" && $kind eq "enemy"} {
            if {[dict exists $p fly]} {set v fly} elseif {[dict exists $p walk] || [dict exists $p wander]} {set v walk}
        } elseif {$key eq "range" && [dict exists $p radius]} {
            set v [dict get $p radius]
        }
        # An older range {A B} is the columns of its ends.
        if {$key eq "range" && [llength $v] == 2 && [string is integer -strict [lindex $v 0]] && [string is integer -strict [lindex $v 1]]} {
            set v [expr {max(1, ([lindex $v 1] - [lindex $v 0]) / 2)}]
        }
        switch [lindex $r 0] {
            number {
                if {![string is integer -strict $v]} {set v [lindex $r 3]}
                set v [expr {min([lindex $r 2], max([lindex $r 1], $v))}]
            }
            choice {if {$v ni [lindex $r 1]} {set v [lindex $r 2]}}
        }
        dict set out $key $v
    }
    return $out
}

# The settings of O in plain words, for the level and for Bit.
proc gk::things::describe {o} {
    set s [settings $o]
    set out {}
    switch [dict get $o kind] {
        enemy {
            if {[dict get $s moves] eq "stay"} {
                lappend out "stays put"
            } else {
                lappend out "[dict get {walk walks fly flies} [dict get $s moves]] [dict get $s range] tiles each way" "speed [dict get $s speed] of 5"
            }
        }
        coin {lappend out "[dict get $s points] points"}
        door {
            lappend out [expr {[dict get $s to] eq "" ? "goes nowhere yet" : "goes to [dict get $s to]"}]
            if {[dict get $s locked] eq "yes"} {lappend out locked}
        }
        platform {
            if {[dict get $s moves] eq "still"} {
                lappend out "stays still"
            } else {
                lappend out "moves [dict get $s moves] [dict get $s range] tiles" "speed [dict get $s speed] of 5"
            }
        }
    }
    join $out ", "
}

# Setting KEY of object O to VALUE: a value, more, or less. Gives the
# new object.
proc gk::things::set1 {o key value} {
    set kind [dict get $o kind]
    set r [rule $kind $key]
    set v [dict get [settings $o] $key]
    switch [lindex $r 0] {
        number {
            switch $value {
                more {incr v [expr {$key eq "points" ? 10 : 1}]}
                less {incr v [expr {$key eq "points" ? -10 : -1}]}
                default {
                    if {![string is integer -strict $value]} {error "the $key of this $kind is a number from [lindex $r 1] to [lindex $r 2]"}
                    set v $value
                }
            }
            set v [expr {min([lindex $r 2], max([lindex $r 1], $v))}]
        }
        choice {
            set all [lindex $r 1]
            set i [lsearch -exact $all $v]
            switch $value {
                more {set v [lindex $all [expr {min($i + 1, [llength $all] - 1)}]]}
                less {set v [lindex $all [expr {max($i - 1, 0)}]]}
                default {
                    if {$value ni $all} {error "the $key of this $kind is [join $all { or }]"}
                    set v $value
                }
            }
        }
        text {set v $value}
    }
    # The props keep each setting in its own words; the older props of
    # the same things go.
    set p [expr {[dict exists $o props] ? [dict get $o props] : {}}]
    set p [dict merge [dict remove $p walk fly wander radius] [settings $o]]
    dict set p $key $v
    dict set o props $p
    return $o
}

# The ids of the objects of D that WHICH names: an id, a list of ids, a
# kind (one or more), or all.
proc gk::things::pick {d which} {
    variable plurals
    set objs [dict get $d objects]
    set w [string tolower [string trim $which]]
    if {$w in {"the thing" "the object" thing object}} {error "Which object? Give an id, a kind like coins, or all."}
    regsub {^(all( of)? the |all |the |every |each )} $w "" w
    if {$w in {all everything "" things objects thing object}} {return [lmap o $objs {dict get $o id}]}
    if {[string is list $w] && [llength $w] && [llength [lmap n $w {if {[string is integer -strict $n]} {set n} continue}]] == [llength $w]} {
        set ids [lmap o $objs {dict get $o id}]
        foreach n $w {if {$n ni $ids} {error "no object #$n in this level"}}
        return $w
    }
    if {[dict exists $plurals $w]} {
        set w [dict get $plurals $w]
    } elseif {[string match *s $w] && ![dict exists [kindsHere $objs] $w]} {
        set w [string range $w 0 end-1]
    }
    set out {}
    foreach o $objs {
        if {[dict get $o kind] eq $w || ([dict exists $o type] && [dict get $o type] eq $w)} {lappend out [dict get $o id]}
    }
    set what [string trim $which]
    regsub {^an? } $what "" what
    if {![llength $out]} {error "this level has no $what"}
    return $out
}

proc gk::things::kindsHere {objs} {
    set out {}
    foreach o $objs {dict set out [dict get $o kind] 1}
    return $out
}

# The words of a child for a change, like "faster", as {key value}, or
# {} when they name no change. A word with a negation in the three words
# before it ("not faster", "don't make it faster") is skipped. So is one
# direction after "move", "put", or "push" ("move the platform up"),
# which names a new place. "move up and down" is a setting.
proc gk::things::word {text} {
    variable words
    set toks [regexp -all -inline {[a-z-]+} [string map {' {}} [string tolower $text]]]
    set negations {not dont doesnt isnt never no}
    for {set i 0} {$i < [llength $toks]} {incr i} {
        set w [lindex $toks $i]
        if {![dict exists $words $w]} continue
        set before [lrange $toks [expr {max(0, $i - 3)}] [expr {$i - 1}]]
        set negated 0
        foreach b $before {if {$b in $negations} {set negated 1}}
        if {$negated} continue
        if {$w in {up down} && [regexp {(^| )(move|put|push) } "[lrange $toks 0 $i] "]
                && [expr {$w eq "up" ? "down" : "up"}] ni $toks} continue
        return [dict get $words $w]
    }
    return {}
}

# Changes setting KEY to VALUE in each object of D that WHICH names.
# Objects of a kind with no such setting stay as they are. Gives
# {d ids}: the new level and the ids that changed.
proc gk::things::change {d which key value} {
    set ids [pick $d $which]
    if {![llength $ids]} {error "this level has no things"}
    set objs {}
    set done {}
    foreach o [dict get $d objects] {
        if {[dict get $o id] in $ids && $key in [names [dict get $o kind]]} {
            set o [set1 $o $key $value]
            lappend done [dict get $o id]
        }
        lappend objs $o
    }
    if {![llength $done]} {error "no [join [lsort -unique [lmap o [dict get $d objects] {if {[dict get $o id] in $ids} {dict get $o kind} else continue}]] { or }] here has a setting \"$key\""}
    dict set d objects $objs
    return [list $d $done]
}

# The problems of the settings of the objects of D.
proc gk::things::check {d} {
    variable types
    set out {}
    foreach o [dict get $d objects] {
        set kind [dict get $o kind]
        if {![dict exists $types $kind] || ![dict exists $o props]} continue
        foreach key [names $kind] {
            if {![dict exists $o props $key]} continue
            set v [dict get $o props $key]
            set r [rule $kind $key]
            switch [lindex $r 0] {
                number {
                    if {$key eq "range" && [llength $v] == 2} continue
                    if {![string is integer -strict $v] || $v < [lindex $r 1] || $v > [lindex $r 2]} {
                        lappend out "$kind #[dict get $o id]: $key is a number from [lindex $r 1] to [lindex $r 2]"
                    }
                }
                choice {
                    if {$v ni [lindex $r 1]} {lappend out "$kind #[dict get $o id]: $key is [join [lindex $r 1] { or }]"}
                }
            }
        }
    }
    return $out
}

# The path of a moving object: {x0 y0 x1 y1} in tiles, the ends of its
# trip, or {} for an object that stays.
proc gk::things::path {o} {
    set kind [dict get $o kind]
    if {$kind ni {enemy platform}} {return {}}
    set s [settings $o]
    set x [dict get $o x]
    set y [dict get $o y]
    set r [dict get $s range]
    switch [dict get $s moves] {
        walk - left-right {return [list [expr {$x - $r}] $y [expr {$x + $r}] $y]}
        fly - up-down {return [list $x [expr {$y - $r}] $x [expr {$y + $r}]]}
    }
    return {}
}
