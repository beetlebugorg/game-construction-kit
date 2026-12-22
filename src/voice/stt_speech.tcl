# The first STT backend: ztcl::speech, the speech models of ztcl, on the
# CPU of the computer with no network after the download. The default
# model is Cohere Transcribe 2 nano (setting `model`).
#
# The model downloads in a child process (`gamekit --fetch-speech
# MODEL`, the only process of gamekit with a network policy other than
# the loopback): its lines `progress FILE DONE TOTAL` go to Bit as a
# progress bar, and the window never waits on the network. The download
# starts in the background at the first launch, so the first word works
# when it ends. The files go to the cache folder of ztcl::speech, not
# to the project.
#
# A listen opens the microphone (`ztcl::audio listen` at 16 kHz) and
# keeps the sound of the request in memory (`tape`), for as long as the
# request lasts:
#
# 1. `block` gets each 20 ms of sound. A voice detector finds the blocks
#    with voice: the RMS is over 3 times the floor of the noise, over a
#    fixed least level, and over a part of the loudest block of this
#    listen, so a soft voice in the next room does not count. The floor
#    is the quietest block of the last 2 seconds. The tape starts 100 ms
#    before the first voice, and keeps at most 600 ms of a pause.
# 2. `pass` gives the whole tape to a new stream of the model with
#    silence after it: one decode of all of the words so far, on the
#    thread of the stream. One pass runs at a time. A pass while the
#    child talks gives the live words. A pass that starts 160 ms after
#    the last voice gives the text of the request. Each pass has the
#    whole request, so a pause in the middle of a sentence does not cut
#    a word or lose the words around it.
# 3. gk::endpoint::wait gives the silence that ends the listen for the
#    text so far: short after "undo", and long after "um" or "and". A new
#    word in that time goes on with the same listen, and the next pass
#    has it.
#
# `stop` (the release of a hold, or a second tap) ends the listen with no
# such wait: the microphone stays on for 120 ms for the last sound, then
# the last pass gives the text. The window never waits for the model.
#
# The live text of one long stream (`MODEL stream -end`) is not enough
# here: it gives the text of an utterance only after one fixed silence,
# and the end of the listen needs the words sooner.
#
# The language is the setting `language`, English by default. With
# `auto` the model takes a short "um, make the" for other languages. The
# model loads once, with the int8 weights that `ztcl::speech listen`
# uses for Cohere Transcribe 2.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::voice::stt::speech {
    variable fetch ""
    variable progress {}
    variable total 0
    variable mic ""
    variable handle ""
    # The command of the listen in progress, or "".
    variable cmd ""
    # The sound of the request, and the last blocks that are not in it:
    # before the first voice, and in a long pause.
    variable tape {}
    variable held {}
    # The count of samples of the tape at the end of the last voice.
    variable offset 0
    # The milliseconds since the last voice and since the start, whether
    # a voice came, and the count of blocks with voice in a row.
    variable quiet 0
    variable total_ms 0
    variable voiced 0
    variable run 0
    # The levels of the last blocks, and the loudest.
    variable levels {}
    variable peak 0.0
    # The pass that runs: its stream, the samples that it has, its start,
    # and the samples that the stream got. `streams` has each stream that
    # is open. The passes have numbers: the
    # end of a pass of an older listen is dropped.
    variable stream ""
    variable streams {}
    variable number 0
    variable has 0
    variable since 0
    variable fed 0
    variable poll ""
    # The text of the last pass, its samples, and its time in ms.
    variable text ""
    variable covered 0
    variable took 0
    # 1 after `stop`: the listen ends when a pass has all of the voice.
    variable ending 0
    # 1 while the child holds the button: no silence ends the listen.
    variable keep 0
    # The new sound between two live passes, at least.
    variable step 900
    # The silence after the tape that ends the utterance of a pass. It is
    # longer than each pause in a tape.
    variable silence 1200
    # No voice for this time ends a listen (a tap), and so does this
    # length of a listen.
    variable patience 7000
    variable longest 24000
    # The time of the block of the last voice, for the tests of the speed.
    variable last 0
    # Called with the fraction of the download (0 to 1), or -1 at its end.
    variable onprogress ""
}

proc gk::voice::stt::speech::model {} {
    return [gk::voice::setting model]
}

proc gk::voice::stt::speech::entry {} {
    if {[catch {package require ztcl::speech}]} {return {}}
    foreach m [ztcl::speech models] {
        if {[dict get $m name] eq [model]} {return $m}
    }
    return {}
}

proc gk::voice::stt::speech::cached {} {
    set m [entry]
    expr {[llength $m] && [dict get $m cached]}
}

proc gk::voice::stt::speech::available {} {
    variable fetch
    if {[catch {package require ztcl::speech}]} {return "this build has no ztcl::speech"}
    if {![llength [entry]]} {return "no model [model]"}
    if {[cached]} {return ""}
    if {$fetch ne ""} {return "downloading the model ([format %.0f [expr {[fraction] * 100}]]%)"}
    return "the model is not downloaded"
}

proc gk::voice::stt::speech::fraction {} {
    variable progress
    variable total
    if {$total <= 0} {return 0.0}
    set done 0
    foreach {f n} $progress {incr done $n}
    return [expr {min(1.0, double($done) / $total)}]
}

# Starts the download of the model in the background, when it is not in
# the cache. Gives 1 when a download runs.
proc gk::voice::stt::speech::fetch {} {
    variable fetch
    variable total
    variable progress {}
    if {$fetch ne ""} {return 1}
    set m [entry]
    if {![llength $m] || [dict get $m cached] || $::gk::exe eq ""} {return 0}
    set total [dict get $m bytes]
    set fetch [open |[::list $::gk::exe --fetch-speech [model] 2>@1] r]
    fconfigure $fetch -blocking 0 -buffering line -translation lf
    fileevent $fetch readable gk::voice::stt::speech::fetchLine
    return 1
}

proc gk::voice::stt::speech::fetchLine {} {
    variable fetch
    variable progress
    variable onprogress
    if {[gets $fetch line] >= 0} {
        if {[lindex $line 0] eq "progress"} {
            dict set progress [lindex $line 1] [lindex $line 2]
            if {$onprogress ne ""} {uplevel #0 [::list {*}$onprogress [fraction]]}
        } elseif {$line ne ""} {
            gk::log "speech model: $line"
        }
        return
    }
    if {![eof $fetch]} return
    catch {close $fetch}
    set fetch ""
    # The hook hears only a model that is on disk: a download that failed
    # (no network) leaves no model, and the hook would say that Bit can hear.
    if {[cached] && $onprogress ne ""} {uplevel #0 [::list {*}$onprogress -1]}
    after idle {catch gk::voice::stt::speech::warmup}
}

# Loads the model before the first word, so the first listen does not
# wait for it. Gives the command of the model.
proc gk::voice::stt::speech::warmup {} {
    variable handle
    if {$handle ne "" && [llength [::info commands $handle]]} {return $handle}
    if {![cached]} {error "the model is not downloaded"}
    set w [expr {[dict get [entry] family] eq "cohere_asr_v2" ? "int8" : "file"}]
    set handle [uplevel #0 [::list ztcl::speech load [model] -weights $w]]
    return $handle
}

# Frees the model and its streams at the end of the program (main.zig):
# the end of the interpreter closes the streams, and it does not delete
# the command of a model, which owns the weights and the tokenizer.
proc gk::voice::stt::speech::unload {} {
    variable handle
    variable streams
    variable cmd ""
    micOff
    foreach s $streams {drop $s}
    set ::gk::voice::stt::speech::stream ""
    if {$handle ne ""} {catch {uplevel #0 [::list $handle close]}}
    set handle ""
}

proc gk::voice::stt::speech::start {command} {
    variable mic
    variable cmd
    # A listen that did not end is dropped.
    set cmd ""
    micOff
    warmup
    reset
    set cmd $command
    if {[catch {ztcl::audio listen -rate 16000 -command gk::voice::stt::speech::block} got opts]} {
        set cmd ""
        return -options $opts $got
    }
    set mic $got
}

proc gk::voice::stt::speech::micOff {} {
    variable mic
    if {$mic ne ""} {catch {ztcl::audio stop $mic}}
    set mic ""
}

proc gk::voice::stt::speech::reset {} {
    variable tape {}
    variable held {}
    variable offset 0
    variable quiet 0
    variable total_ms 0
    variable voiced 0
    variable run 0
    variable levels {}
    variable peak 0.0
    variable text ""
    variable covered 0
    variable ending 0
    variable keep 0
    variable poll
    variable stream
    variable number
    variable fed
    # A pass of an older listen ends by itself: a close waits for it.
    after cancel $poll
    if {$stream ne ""} {after 20 [::list gk::voice::stt::speech::orphan $stream $fed]}
    set stream ""
    incr number
}

# The RMS of a block. Each third sample is enough for a level.
proc gk::voice::stt::speech::level {block} {
    set e 0.0
    set n 0
    foreach {v - -} $block {
        set e [expr {$e + $v * $v}]
        incr n
    }
    return [expr {$n ? sqrt($e / $n) : 0.0}]
}

# One block of the microphone.
proc gk::voice::stt::speech::block {x} {
    variable cmd
    variable tape
    variable held
    variable offset
    variable quiet
    variable total_ms
    variable voiced
    variable run
    variable levels
    variable peak
    variable last
    if {$cmd eq "" || ![llength $x]} return
    set ms [expr {[llength $x] / 16.0}]
    set total_ms [expr {$total_ms + $ms}]
    set l [level $x]
    # The floor has a top: a child who talks from the first block has no
    # quiet block yet.
    set floor [tcl::mathfunc::min 0.015 {*}$levels]
    lappend levels $l
    set levels [lrange $levels end-99 end]
    lappend held $x
    if {$l > 0.006 && $l > 3 * $floor && $l > 0.2 * $peak} {
        incr run
        # A click is loud for one block: a voice needs 2.
        if {$run >= 2} {
            set peak [expr {max($peak, $l)}]
            foreach b $held {lappend tape {*}$b}
            set held {}
            set offset [llength $tape]
            set voiced 1
            set quiet 0
            set last [clock milliseconds]
        }
    } else {
        set run 0
        set quiet [expr {$quiet + $ms}]
        if {$voiced && $quiet <= 300} {
            foreach b $held {lappend tape {*}$b}
            set held {}
        }
    }
    # 100 ms before the first word: with more silence at the start, the
    # model puts words there. A pause keeps its last 300 ms.
    set held [lrange $held end-[expr {$voiced ? 14 : 4}] end]
    if {$voiced} next
    decide
}

# Whether the last pass had all of the voice so far, with 40 ms after its
# last block, or 100 ms in a request under 1 s: the model needs the end
# of a short word.
proc gk::voice::stt::speech::covers {} {
    variable voiced
    variable covered
    variable offset
    expr {$voiced && $covered >= $offset + ($offset < 16000 ? 1600 : 640)}
}

# Starts a pass when one is due and none runs: after the voice stopped,
# or when the tape has enough new sound for new live words. A slow model
# makes fewer live passes, so it is free when the voice stops.
proc gk::voice::stt::speech::next {} {
    variable stream
    variable tape
    variable quiet
    variable covered
    variable step
    variable took
    variable ending
    if {$stream ne ""} return
    if {$quiet >= 160 || $ending} {
        if {![covers]} pass
    } elseif {$quiet == 0 && ([llength $tape] - $covered) / 16.0 >= max($step, 2.5 * $took)} {
        pass
    }
}

proc gk::voice::stt::speech::pass {} {
    variable tape
    variable stream
    variable number
    variable has
    variable since
    variable fed
    variable silence
    variable peak
    variable poll
    variable streams
    set m [warmup]
    set has [llength $tape]
    set since [clock milliseconds]
    set stream [uplevel #0 [::list $m stream -rate 16000 -language [gk::voice::setting language] \
        -silence $silence -step 10000 -final [::list gk::voice::stt::speech::got [incr number]]]]
    # The voice detector of the stream has a fixed least level: a child who
    # is far from the microphone gets louder, at most 8 times.
    set sound $tape
    if {$peak < 0.1} {
        set gain [expr {min(8.0, 0.1 / max($peak, 0.001))}]
        set sound [lmap v $tape {expr {$v * $gain}}]
    }
    # The 60 ms after the silence are read when the decode is done.
    set all [::list {*}$sound {*}[lrepeat [expr {16 * ($silence + 60)}] 0.0]]
    lappend streams $stream
    set fed [llength $all]
    $stream feed $all
    after cancel $poll
    set poll [after 20 [::list gk::voice::stt::speech::watch $number 0]]
}

# A pass over a sound with no words gives no text: when the stream has
# read all of its sound, and 60 ms later has no text, the text is "".
proc gk::voice::stt::speech::watch {n done} {
    variable number
    variable stream
    variable fed
    variable poll
    if {$n != $number || $stream eq ""} return
    if {$done >= 3} {
        got $n {text ""}
        return
    }
    if {[idle $stream $fed]} {incr done}
    set poll [after 20 [::list gk::voice::stt::speech::watch $n $done]]
}

proc gk::voice::stt::speech::idle {s samples} {
    expr {[catch {dict get [$s info] seconds} t] || $t + 0.03 >= $samples / 16000.0}
}

proc gk::voice::stt::speech::drop {s} {
    variable streams
    set streams [lsearch -all -inline -exact -not $streams $s]
    catch {uplevel #0 [::list $s close]}
}

# Closes the stream S of a listen that ended, when its pass is done.
proc gk::voice::stt::speech::orphan {s samples} {
    if {[idle $s $samples]} {
        drop $s
    } else {
        after 50 [::list gk::voice::stt::speech::orphan $s $samples]
    }
}

# The text D of pass N.
proc gk::voice::stt::speech::got {n d} {
    variable cmd
    variable number
    variable stream
    variable poll
    variable text
    variable has
    variable covered
    variable since
    variable took
    variable ending
    if {$n != $number} return
    after cancel $poll
    # This can run from the script of the stream: close it after that.
    after 0 [::list gk::voice::stt::speech::drop $stream]
    set stream ""
    set took [expr {[clock milliseconds] - $since}]
    if {$cmd eq ""} return
    set covered $has
    set text [string trim [dict get $d text]]
    # The words of the first half second are a guess, such as "Yeah": the
    # child does not see them, unless they are all.
    if {$text ne "" && ($has >= 11200 || [covers])} {uplevel #0 [::list {*}$cmd partial $text]}
    if {$cmd eq ""} return
    next
    decide
}

# ON: only `stop` ends the listen, at the release of a hold.
proc gk::voice::stt::speech::keep {on} {
    variable keep $on
    decide
}

# Ends the listen when the silence is long enough for the words so far.
proc gk::voice::stt::speech::decide {} {
    variable cmd
    variable text
    variable quiet
    variable voiced
    variable total_ms
    variable patience
    variable longest
    variable ending
    variable keep
    if {$cmd eq ""} return
    if {$ending} {
        if {!$voiced || [covers]} finish
    } elseif {$total_ms >= $longest} {
        stop
    } elseif {$keep} {
        return
    } elseif {!$voiced} {
        if {$total_ms >= $patience} finish
    } elseif {[covers] && $quiet >= [gk::endpoint::wait $text]} {
        finish
    }
}

# Ends the listen with the text of the last pass.
proc gk::voice::stt::speech::finish {} {
    variable cmd
    variable text
    set c $cmd
    set t $text
    if {![gk::endpoint::speech $t]} {set t ""}
    set cmd ""
    micOff
    reset
    if {$c ne ""} {uplevel #0 [::list {*}$c final $t]}
}

proc gk::voice::stt::speech::stop {} {
    variable cmd
    if {$cmd eq "" || $::gk::voice::stt::speech::ending} return
    after 120 [::list gk::voice::stt::speech::stopped $cmd]
}

proc gk::voice::stt::speech::stopped {c} {
    variable cmd
    variable tape
    variable held
    variable ending
    variable voiced
    if {$cmd eq "" || $cmd ne $c || $ending} return
    micOff
    set ending 1
    # The pass is short of the least sound after the last word: zeros.
    lappend tape {*}[lrepeat 1600 0.0]
    if {$voiced} next
    decide
}
