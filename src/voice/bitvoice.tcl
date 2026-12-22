# The voice of Bit (docs/avatars.md): a base voice and its settings, in
# .gamekit/voice.json of the project.
#
#   base       "" for the default voice of the backend, or the name of a
#              voice of the system (`voices`)
#   pitch      -12 to 12 semitones
#   speed      0.5 to 2.0
#   character  none, robot (a ring modulator), echo, tiny (higher and
#              faster), or giant (lower and slower)
#   strength   0 to 1: how much of the character
#
# The TTS backend maps base, pitch, and speed to the options of its
# program (src/voice/tts_system.tcl). tiny and giant move the pitch and
# the speed; robot and echo change the samples of the WAV file that
# gamekit plays (`effect`).
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

package require ztcl::json

namespace eval gk::voice::bit {
    variable defaults {base "" pitch 0 speed 1.0 character none strength 0.5}
    variable characters {none robot echo tiny giant}
    variable cache {}
    # The count of the changes, for the window of the voice: it follows
    # this variable with a trace.
    variable changes 0
}

proc gk::voice::bit::path {} {
    return .gamekit/voice.json
}

# The voice of Bit: the defaults with the fields of voice.json.
proc gk::voice::bit::get {} {
    variable defaults
    set v $defaults
    if {[file exists [gk::files::abs [path]]]} {
        catch {
            set d [ztcl::json parse [gk::files::read [path]]]
            # A field that the check refuses keeps its default, so a bad
            # value in the file does not reach the speech.
            dict for {k x} $d {
                if {![dict exists $defaults $k]} continue
                dict set v $k $x
                if {[llength [check $v]]} {dict set v $k [dict get $defaults $k]}
            }
        }
    }
    return $v
}

# Whether X is a number from LO to HI. NaN fails both comparisons, so it
# is refused: the JSON writer has no form for it.
proc gk::voice::bit::inRange {x lo hi} {
    expr {[string is double -strict $x] && $x >= $lo && $x <= $hi}
}

# Checks the fields of V. Gives the problems in plain words.
proc gk::voice::bit::check {v} {
    variable characters
    set out {}
    if {![inRange [dict get $v pitch] -12 12]} {lappend out "the pitch goes from -12 to 12"}
    if {![inRange [dict get $v speed] 0.5 2]} {lappend out "the speed goes from 0.5 to 2"}
    if {[dict get $v character] ni $characters} {lappend out "a voice can be [join $characters {, }]"}
    if {![inRange [dict get $v strength] 0 1]} {lappend out "the strength goes from 0 to 1"}
    return $out
}

# Changes fields of the voice of Bit (a dict of the fields to change), after
# the check. An empty dict of a reset goes back to the defaults.
proc gk::voice::bit::change {fields} {
    variable defaults
    variable changes
    if {![dict size $fields]} {
        catch {file delete [gk::files::abs [path]]}
        incr changes
        return $defaults
    }
    # A name that is no field would be dropped by the write: refuse it, so
    # the caller sees the typo.
    foreach k [dict keys $fields] {
        if {![dict exists $defaults $k]} {error "I don't know the voice setting \"$k\""}
    }
    set v [dict merge [get] $fields]
    set problems [check $v]
    if {[llength $problems]} {error [join $problems "; "]}
    set J ztcl::json
    set text [$J pretty [$J object base [$J string [dict get $v base]] pitch [$J number [dict get $v pitch]] \
        speed [$J number [dict get $v speed]] character [$J string [dict get $v character]] strength [$J number [dict get $v strength]]]]
    gk::files::write [path] $text
    incr changes
    return $v
}

# The text of voice.json now, for the undo ("" with no file).
proc gk::voice::bit::text {} {
    if {![file exists [gk::files::abs [path]]]} {return ""}
    return [gk::files::read [path]]
}

proc gk::voice::bit::restore {text} {
    variable changes
    if {$text eq ""} {
        catch {file delete [gk::files::abs [path]]}
    } else {
        gk::files::write [path] $text
    }
    incr changes
}

# The pitch and the speed after the character: tiny is higher and
# faster, giant lower and slower.
proc gk::voice::bit::shaped {v} {
    set k [dict get $v strength]
    set p [dict get $v pitch]
    set s [dict get $v speed]
    switch [dict get $v character] {
        tiny {set p [expr {$p + 7 * $k}]; set s [expr {$s * (1 + 0.25 * $k)}]}
        giant {set p [expr {$p - 7 * $k}]; set s [expr {$s * (1 - 0.2 * $k)}]}
    }
    if {[gk::voice::setting slow]} {set s [expr {$s * 0.8}]}
    return [list [expr {max(-12, min(12, $p))}] [expr {max(0.5, min(2.0, $s))}]]
}

# The WAV BYTES with the character of V on its samples: robot multiplies
# the voice by a wave of 50 Hz, echo adds the voice again after 120 ms.
# Other characters give BYTES as they are.
proc gk::voice::bit::effect {bytes v} {
    set c [dict get $v character]
    if {$c ni {robot echo}} {return $bytes}
    set w [gk::lipsync::wav $bytes]
    binary scan [dict get $w data] s* xs
    set rate [dict get $w rate]
    set k [dict get $v strength]
    set out {}
    if {$c eq "robot"} {
        set step [expr {2 * 3.14159265 * 50.0 / $rate}]
        set i 0
        foreach x $xs {
            set m [expr {(1 - $k) + $k * sin($i * $step)}]
            lappend out [expr {int($x * $m)}]
            incr i
        }
    } else {
        set d [expr {int(0.12 * $rate) * [dict get $w channels]}]
        set i 0
        foreach x $xs {
            set y [expr {$i >= $d ? $x + int(0.5 * $k * [lindex $xs [expr {$i - $d}]]) : $x}]
            lappend out [expr {max(-32768, min(32767, $y))}]
            incr i
        }
    }
    set data [binary format s* $out]
    set head [string range $bytes 0 [expr {[string first data $bytes] + 3}]]
    set head [string replace $head 4 7 [binary format i [expr {[string length $head] - 8 + 4 + [string length $data]}]]]
    return $head[binary format i [string length $data]]$data
}

# The voices of the system: a list of names. `say -v ?` on macOS,
# `espeak-ng --voices` on Linux; none on Windows yet.
proc gk::voice::bit::voices {} {
    variable cache
    if {[llength $cache]} {return $cache}
    set prog [gk::voice::tts::system::program]
    set out {}
    switch -glob -- [file tail $prog] {
        say {
            catch {
                foreach line [split [exec $prog -v ?] \n] {
                    if {[regexp {^(.+?)\s{2,}[a-z]{2}[_-]} $line -> name]} {lappend out [string trim $name]}
                }
            }
        }
        espeak* {
            catch {
                foreach line [lrange [split [exec $prog --voices] \n] 1 end] {
                    set f [regexp -all -inline {\S+} $line]
                    if {[llength $f] >= 4} {lappend out [lindex $f 3]}
                }
            }
        }
    }
    set cache $out
    return $out
}
