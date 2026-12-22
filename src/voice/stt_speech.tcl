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
# A listen opens the microphone (`ztcl::audio listen` at 16 kHz) into a
# stream of the model. The stream ends the utterance after a silence of
# 400 ms, so a tap needs no stop, and its pass of the endpoint starts
# after 200 ms of silence. The stream makes a partial pass only each
# 10 s (`-step`, the most): partial passes give final words in the
# middle of an utterance (local agreement needs two of them), so an
# utterance under 20 s gives one final text, at its endpoint. ztcl#2566
# asks for a mark of the endpoint, which ends this workaround. One utterance for each start. The model loads once, with the
# int8 weights that `ztcl::speech listen` uses for Cohere Transcribe 2.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::voice::stt::speech {
    variable fetch ""
    variable progress {}
    variable total 0
    variable listener ""
    variable mic ""
    variable handle ""
    variable cmd ""
    variable heard 0
    variable warm 0
    variable silence 400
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

# Frees the model and the stream at the end of the program (main.zig):
# the end of the interpreter closes the streams, and it does not delete
# the command of a model, which owns the weights and the tokenizer. The
# stream closes with no flush, because no window is left for its text.
proc gk::voice::stt::speech::unload {} {
    variable handle
    variable listener
    variable mic
    variable cmd ""
    if {$mic ne ""} {catch {ztcl::audio stop $mic}}
    if {$listener ne ""} {catch {uplevel #0 [::list $listener close]}}
    if {$handle ne ""} {catch {uplevel #0 [::list $handle close]}}
    set mic ""
    set listener ""
    set handle ""
}

# The options of the stream of a listen and of the test of the latency.
proc gk::voice::stt::speech::options {} {
    variable silence
    return [::list -rate 16000 -language auto -silence $silence -step 10000]
}

proc gk::voice::stt::speech::start {command} {
    variable listener
    variable mic
    variable cmd $command
    if {$listener ne ""} quit
    set m [warmup]
    set listener [uplevel #0 [::list $m stream {*}[options] -final {gk::voice::stt::speech::got final}]]
    if {[catch {ztcl::audio listen -rate 16000 -command [::list $listener feed]} err opts]} {
        set mic ""
        quit
        return -options $opts $err
    }
}

proc gk::voice::stt::speech::got {kind d} {
    variable cmd
    variable heard
    variable listener
    if {$cmd eq ""} return
    set text [string trim [dict get $d text]]
    if {$kind eq "partial"} {
        uplevel #0 [::list {*}$cmd partial $text]
        return
    }
    if {$text eq ""} return
    set heard 1
    set c $cmd
    set cmd ""
    # One utterance for each start.
    after idle gk::voice::stt::speech::quit
    uplevel #0 [::list {*}$c final $text]
}

proc gk::voice::stt::speech::quit {} {
    variable listener
    variable mic
    if {$mic ne ""} {catch {ztcl::audio stop $mic}}
    set mic ""
    if {$listener eq ""} return
    set l $listener
    set listener ""
    catch {$l flush}
    catch {$l close}
}

proc gk::voice::stt::speech::stop {} {
    variable cmd
    variable listener
    set c $cmd
    # The stop flushes the stream: its final text comes in `got`.
    quit
    if {$cmd ne ""} {
        set cmd ""
        uplevel #0 [::list {*}$c final ""]
    }
}
