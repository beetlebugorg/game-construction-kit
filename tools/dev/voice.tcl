# `./dev voice`: the speed and the accuracy of the voice of Bit.
#
# Each line of tests/voice/requests.txt is a request. `say` of macOS
# writes it to a WAV file (no sound from the speakers), a resample gives
# it the pitch and the mouth of a smaller speaker, and `-noise` mixes in
# noise: a soft hiss for one half of the requests, and other voices for
# the other half, 15 dB under the words. The files stay in the data
# folder of gamekit, and the tool makes them again when a line changes.
#
# `-set held-out` reads tests/voice/held-out.txt in place of
# requests.txt: requests that no rule was tuned to.
#
# A run presses Bit, and a stand-in for `ztcl::audio listen` gives the
# sound in blocks of 20 ms at the speed of the sound, through the real
# listen, the real model, and the real talk. No microphone opens, and
# the headless app plays no sound. The agent is a stand-in that keeps
# the request. The times count from the end of the voice in the clean
# sound (the last 20 ms with an RMS over 0.01):
#
#   live    from the start of the voice to the first live words
#   text    to the final text
#   sent    to the request in the agent
#   spoken  to the first sound of the answer (the words "OK, ...")
#
# A request is cut when its listen ended before the end of the voice.
# A success is the right command, or a request with each word of KEYS,
# with no cut, and no action for a line with no words. The accuracy is 1
# less the word errors over the words, with no fillers and no case.
#
# These voices are made by a program: the numbers compare two versions
# of gamekit, and the voice of a real child can give other numbers.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval dev::voice {
    variable events {}
    variable sound {}
    variable at 0
    variable t0 0
    variable feeding 0
    variable command ""
    variable tick ""
    variable usage "usage: voice ?-noise? ?-hold? ?-set NAME? ?-out FILE? ?NAME ...?"
}

# The requests of tests/voice/SET.txt: a list of dicts name, say (voice rate size), want, keys,
# and words.
proc dev::voice::requests {{set requests}} {
    set out {}
    foreach line [split [dev::eval::slurp [file join $::dev::root tests voice $set.txt]] \n] {
        set line [string trim $line]
        if {$line eq "" || [string index $line 0] eq "#"} continue
        lassign [lmap f [split $line |] {string trim $f}] name say want keys words
        lappend out [dict create name $name file $set-$name say $say want $want keys $keys words $words]
    }
    return $out
}

# The samples of the request R as a list from -1 to 1 at 16 kHz.
proc dev::voice::samples {r} {
    lassign [dict get $r say] voice rate size
    set text [regsub -all {\((\d+)\)} [dict get $r words] {[[slnc \1]]}]
    if {[string trim [regsub -all {\[\[slnc \d+\]\]} $text ""]] eq ""} {return [lrepeat 40000 0.0]}
    set base [file join [ztcl::appdata gamekit] voice-eval]
    file mkdir $base
    set key [list $voice $rate $size $text]
    set wav [file join $base [dict get $r file].wav]
    set note $wav.txt
    if {![file exists $wav] || ![file exists $note] || [dev::eval::slurp $note] ne $key} {
        # A resample by SIZE makes the words shorter, so they start slower.
        exec say -v $voice -r [expr {int($rate / $size)}] -o $wav --file-format=WAVE --data-format=LEI16@16000 -- $text
        set ch [open $note w]
        puts -nonewline $ch $key
        close $ch
    }
    set ch [open $wav rb]
    set d [gk::lipsync::wav [read $ch]]
    close $ch
    binary scan [dict get $d data] s* ints
    set n [expr {int([llength $ints] / $size) - 1}]
    set out {}
    for {set i 0} {$i < $n} {incr i} {
        set x [expr {$i * $size}]
        set j [expr {int($x)}]
        set f [expr {$x - $j}]
        lappend out [expr {([lindex $ints $j] * (1 - $f) + [lindex $ints [expr {$j + 1}]] * $f) / 32768.0}]
    }
    return $out
}

proc dev::voice::rms {x} {
    if {![llength $x]} {return 0.0}
    set e 0.0
    foreach v $x {set e [expr {$e + $v * $v}]}
    return [expr {sqrt($e / [llength $x])}]
}

# The first and the last 20 ms block of X with voice, or {}.
proc dev::voice::ends {x} {
    set first ""
    set last ""
    for {set i 0} {$i * 320 < [llength $x]} {incr i} {
        if {[rms [lrange $x [expr {$i * 320}] [expr {$i * 320 + 319}]]] > 0.01} {
            if {$first eq ""} {set first $i}
            set last $i
        }
    }
    if {$first eq ""} {return {}}
    return [list $first $last]
}

# A soft hiss of 3 s, the same on each run.
proc dev::voice::hiss {} {
    expr {srand(7)}
    set y 0.0
    set out {}
    for {set i 0} {$i < 48000} {incr i} {
        set w [expr {rand() * 2 - 1}]
        set y [expr {0.95 * $y + 0.05 * $w}]
        lappend out [expr {$y + 0.05 * $w}]
    }
    return $out
}

# The stand-in for the commands of the microphone.
proc dev::voice::audio {sub args} {
    variable feeding
    variable command
    variable at
    variable t0
    switch $sub {
        listen {
            set command [dict get $args -command]
            set feeding 1
            set at 0
            set t0 [clock milliseconds]
            after 0 dev::voice::feed
            return mic
        }
        stop {if {[lindex $args 0] eq "mic"} {set feeding 0}}
    }
    return ""
}

# Gives each block that is due.
proc dev::voice::feed {} {
    variable sound
    variable at
    variable t0
    variable feeding
    variable command
    if {!$feeding} return
    while {$feeding && $t0 + ($at / 16) + 20 <= [clock milliseconds] && $at < [llength $sound]} {
        set block [lrange $sound $at [expr {$at + 319}]]
        incr at 320
        if {[catch {uplevel #0 [list {*}$command $block]} m]} {
            dev::say "listen: $m"
            set feeding 0
        }
    }
    if {$feeding} {after 20 dev::voice::feed}
}

proc dev::voice::event {kind text} {
    variable events
    lappend events [list [clock milliseconds] $kind $text]
}

# The stand-ins: the microphone, the agent, and the actions of the
# local commands. The play of a sound is noted, then runs.
proc dev::voice::stubs {} {
    catch {rename ::ztcl::audio ::dev::voice::audio0}
    proc ::ztcl::audio {args} {dev::voice::audio {*}$args}
    proc ::gk::agent::available {} {return 1}
    proc ::gk::agent::ask {text {selection ""}} {dev::voice::event ask $text}
    proc ::gk::talk::oops {} {dev::voice::event undo ""; gk::talk::speak "OK, I put it back."}
    proc ::gk::talk::halt {} {dev::voice::event stop ""; gk::talk::speak "OK, I stopped."}
    proc ::gk::game::action {what} {dev::voice::event $what ""}
    proc ::gk::app::show {which} {dev::voice::event tab:$which ""}
    rename ::gk::voice::tts::system::play ::gk::voice::tts::system::playReal
    proc ::gk::voice::tts::system::play {args} {
        dev::voice::event sound ""
        ::gk::voice::tts::system::playReal {*}$args
    }
    rename ::gk::talk::heard ::gk::talk::heardReal
    proc ::gk::talk::heard {kind text} {
        dev::voice::event $kind $text
        ::gk::talk::heardReal $kind $text
    }
}

# The words of TEXT for the accuracy: lower case, digits for the small
# numbers, no fillers, and one form for the names of the machines.
proc dev::voice::words {text} {
    set t [string tolower [regsub -all {\(\d+\)} $text " "]]
    regsub -all {[^a-z0-9' ]} $t " " t
    regsub -all {\s+} $t " " t
    set t " [string trim $t] "
    set t [string map {" n e s " " nes " " c 64 " " c64 " " commodore 64 " " c64 " " night time " " nighttime "} $t]
    set out {}
    foreach w $t {
        if {$w in {um uh uhm hm hmm mm er ah}} continue
        lappend out [string map {' ""} [dict getdef {one 1 two 2 three 3 four 4 five 5 ten 10} $w $w]]
    }
    return $out
}

# The count of word errors from the words A to the words B.
proc dev::voice::errors {a b} {
    set row {}
    for {set j 0} {$j <= [llength $b]} {incr j} {lappend row $j}
    foreach x $a {
        set prev $row
        set row [list [expr {[lindex $prev 0] + 1}]]
        set j 0
        foreach y $b {
            incr j
            lappend row [expr {min([lindex $prev $j] + 1, [lindex $row end] + 1, [lindex $prev [expr {$j - 1}]] + ($x ne $y))}]
        }
    }
    return [lindex $row end]
}

# Runs the request R with the samples X. Gives a dict of the result.
proc dev::voice::one {r x how} {
    variable events {}
    variable sound
    variable t0
    set clean [dict get $r clean]
    set span [ends $clean]
    # 300 ms before the words and 8 s after them, with the noise.
    set sound $x
    gk::talk::press
    if {[llength $span]} {
        set start [expr {$t0 + 300 + [lindex $span 0] * 20}]
        set stop [expr {$t0 + 300 + [lindex $span 1] * 20 + 20}]
    } else {
        set start $t0
        set stop [expr {$t0 + 2500}]
    }
    set released 0
    set end [expr {$stop + 14000}]
    while {[clock milliseconds] < $end} {
        after 15 {set ::dev::voice::tick 1}
        vwait ::dev::voice::tick
        set now [clock milliseconds]
        if {!$released && $how eq "tap"} {gk::talk::release; set released 1}
        if {!$released && $now >= $stop + 100} {gk::talk::release; set released 1}
        set kinds [lmap e $events {lindex $e 1}]
        # The first sound comes after the final text; a request with no
        # sound ends 2 s after its text.
        if {"final" in $kinds} {
            set tf [lindex [lsearch -inline -index 1 $events final] 0]
            if {[lsearch -start [lsearch $kinds final] $kinds sound] >= 0 && $now > $tf + 200} break
            if {$now > $tf + 2000} break
        }
    }
    catch {gk::talk::release force}
    catch {gk::voice::call tts stop}
    set ::gk::talk::listening 0
    return [score $r $start $stop $events]
}

proc dev::voice::score {r start stop events} {
    set out [dict create name [dict get $r name] text "" got "" live "" textms "" sent "" spoken "" cut 0]
    set seen 0
    set want [dict get $r want]
    set acts {}
    foreach e $events {
        lassign $e t kind text
        switch -glob $kind {
            partial {if {$text ne "" && [dict get $out live] eq ""} {dict set out live [expr {$t - $start}]}}
            final {
                if {!$seen} {
                    set seen 1
                    dict set out text $text
                    dict set out textms [expr {$t - $stop}]
                    if {$want ne "none" && $t < $stop - 100} {dict set out cut 1}
                }
            }
            sound {if {$seen && [dict get $out spoken] eq ""} {dict set out spoken [expr {$t - $stop}]}}
            default {
                lappend acts $kind
                if {$kind eq "ask"} {dict set out sent [expr {$t - $stop}]}
            }
        }
    }
    # Play shows its tab too: the play is the action.
    if {"play" in $acts} {set acts play}
    if {![llength $acts] && [gk::bit::text] eq "OK, I'm quiet."} {set acts quiet}
    dict set out got $acts
    set heard [words [dict get $out text]]
    set ok [expr {![dict get $out cut]}]
    if {$want eq "none"} {
        set ok [expr {![llength $acts]}]
    } elseif {$want eq "ask"} {
        if {$acts ne "ask"} {set ok 0}
        foreach k [dict get $r keys] {
            set hit 0
            foreach a [split $k /] {if {[words $a] in $heard} {set hit 1}}
            if {!$hit} {set ok 0}
        }
    } elseif {$acts eq "ask"} {
        # The agent does a command with the right words too, in seconds.
        if {[errors [words [dict get $r words]] $heard] > 0} {set ok 0}
    } elseif {$acts ne $want} {
        set ok 0
    }
    dict set out ok $ok
    dict set out local [expr {$want ni {ask none} && $acts eq $want}]
    set expect [words [dict get $r words]]
    dict set out n [expr {$want eq "none" ? 0 : [llength $expect]}]
    dict set out bad [expr {$want eq "none" ? 0 : min([errors $expect $heard], [llength $expect])}]
    return $out
}

# The value at the part P of the sorted list of numbers.
proc dev::voice::part {list p} {
    if {![llength $list]} {return -}
    set s [lsort -integer $list]
    return [lindex $s [expr {min([llength $s] - 1, int(ceil($p * [llength $s])) - 1)}]]
}

proc dev::voice::summary {results} {
    foreach {key label} {live "live words" textms "final text" sent "request sent" spoken "first spoken word"} {
        set v [lmap r $results {expr {[dict get $r $key] eq "" || [dict get $r cut] || [dict get $r n] == 0 ? [continue] : [dict get $r $key]}}]
        dev::say [format "  %-18s median %5s ms   p95 %5s ms   (%d)" $label [part $v 0.5] [part $v 0.95] [llength $v]]
    }
    set n 0; set bad 0; set ok 0; set cut 0; set local 0; set commands 0
    foreach r $results {
        incr n [dict get $r n]
        incr bad [dict get $r bad]
        incr ok [dict get $r ok]
        incr cut [dict get $r cut]
        incr local [dict get $r local]
    }
    dev::say [format "  %-18s %.1f%% of %d words" "word accuracy" [expr {100.0 * ($n - $bad) / max(1, $n)}] $n]
    dev::say [format "  %-18s %d of %d (%.0f%%)" "success" $ok [llength $results] [expr {100.0 * $ok / [llength $results]}]]
    dev::say [format "  %-18s %d of %d" "cut off" $cut [llength $results]]
    dev::say [format "  %-18s %d" "local commands" $local]
}

proc dev::cmd::voice {args} {
    set noise 0
    set how tap
    set which requests
    set names {}
    set outfile ""
    for {set i 0} {$i < [llength $args]} {incr i} {
        set a [lindex $args $i]
        switch -glob -- $a {
            -noise {set noise 1}
            -hold {set how hold}
            -set {set which [lindex $args [incr i]]}
            -out {set outfile [lindex $args [incr i]]}
            -* {error $::dev::voice::usage}
            default {lappend names $a}
        }
    }
    if {[auto_execok say] eq ""} {error "the voices need \"say\" of macOS"}
    if {![gk::voice::stt::speech::cached]} {error "the speech model is not in the cache: start gamekit once"}
    if {$::gk::optimize eq "debug"} {dev::say "This is a Debug build: its times are 5 to 10 times too long."}
    set dir [file join [ztcl::appdata gamekit] voice-eval project]
    file delete -force $dir
    file mkdir $dir
    set ::gk::project [file normalize $dir]
    set ::gk::headless 1
    gk::app::start c64
    set reqs [dev::voice::requests $which]
    if {[llength $names]} {set reqs [lmap r $reqs {expr {[dict get $r name] in $names ? $r : [continue]}}]}
    set sounds [lmap r $reqs {dev::voice::samples $r}]
    set hiss [dev::voice::hiss]
    dev::voice::stubs
    set t [clock milliseconds]
    gk::voice::stt::speech::warmup
    set load [expr {[clock milliseconds] - $t}]
    # The window makes the common words of Bit after its start.
    if {[llength [info commands ::gk::voice::tts::system::warm]]} {
        gk::voice::tts::system::warm
        while {[dict size $::gk::voice::tts::system::making]} {
            after 50 {set ::dev::voice::tick 1}
            vwait ::dev::voice::tick
        }
    }
    dev::say "model: $load ms to load, build: $::gk::optimize, load of the host: [lindex [regexp -inline {averages?: (.*)$} [exec uptime]] 1]"
    set results {}
    set k 0
    foreach r $reqs x $sounds {
        set padded [concat [lrepeat 4800 0.0] $x [lrepeat 160000 0.0]]
        if {$noise} {
            set other [expr {$k % 2 ? $hiss : [lindex $sounds [expr {($k + 7) % [llength $sounds]}]]}]
            set gain [expr {max(0.02, [dev::voice::rms $x]) * 0.178 / max(1e-6, [dev::voice::rms $other])}]
            set m [llength $other]
            set j -1
            set padded [lmap v $padded {expr {$v + $gain * [lindex $other [expr {[incr j] % $m}]]}}]
        }
        dict set r clean $x
        set d [dev::voice::one $r $padded $how]
        lappend results $d
        incr k
        dev::say [format "%s %-9s live %5s text %5s sent %5s spoken %5s  %-11s %s" \
            [expr {[dict get $d ok] ? "ok  " : ([dict get $d cut] ? "CUT " : "FAIL")}] [dict get $d name] \
            [dict get $d live] [dict get $d textms] [dict get $d sent] [dict get $d spoken] [dict get $d got] [dict get $d text]]
        after 400 {set ::dev::voice::tick 1}
        vwait ::dev::voice::tick
    }
    dev::voice::summary $results
    if {$outfile ne ""} {
        set ch [open $outfile w]
        puts $ch $results
        close $ch
    }
    return 0
}
