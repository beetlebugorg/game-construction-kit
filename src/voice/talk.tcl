# The talk with Bit: one way in, push to talk, and the turn of the agent.
#
# A press of the space bar or of Bit starts a listen at once, and Bit
# shows it in the same event (the bar: under 100 ms). A tap listens
# until the child stops talking (the endpoint of the STT backend), and a
# hold listens until the release. With no STT backend, a press opens the
# box to type a line instead; Return in the window opens it too.
#
# The final text goes to `request`: the words "undo" and "oops" undo at
# once, "stop" and "be quiet" stop the voice, and the rest goes to the
# agent with the selection. Bit says a short "OK, making it longer!"
# (gk::ack) at once while the agent works, then the answer of the agent.
# Bit says no error code: a turn that fails says "Oops, that did not
# work. Try again?", and the error goes to the log.
#
# Each step writes its time in `marks` (ms), for the tests of the
# latency: press, listening, final, ack, request, answer.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::talk {
    variable listening 0
    variable pressed 0
    variable hold 350
    variable timeout ""
    variable marks {}
    variable typing ""
    variable words {
        undo {undo oops {oops undo} {undo that} {undo it} {go back}}
        quiet {stop {be quiet} quiet shh hush {stop talking}}
    }
}

proc gk::talk::mark {name} {
    variable marks
    dict set marks $name [clock milliseconds]
}

# The start of a press: the space bar or a click on Bit.
proc gk::talk::press {} {
    variable listening
    variable pressed
    variable timeout
    if {$listening} return
    mark press
    set pressed [clock milliseconds]
    catch {gk::voice::call tts stop}
    if {[gk::voice::pick stt] eq ""} {
        gk::bit::mood idle
        type
        return
    }
    set listening 1
    gk::bit::mood listening
    mark listening
    gk::bit::say "I'm listening..." heard
    if {[catch {gk::voice::call stt start gk::talk::heard} m]} {
        set listening 0
        gk::log "voice: $m"
        gk::bit::mood sorry
        gk::bit::say "I can't hear right now. You can type instead: press Return."
        return
    }
    after cancel $timeout
    set timeout [after 10000 gk::talk::release force]
}

# The end of a press. A short press (a tap) keeps the listen until the
# child stops talking.
proc gk::talk::release {{how ""}} {
    variable listening
    variable pressed
    variable hold
    variable timeout
    if {!$listening} return
    if {$how ne "force" && [clock milliseconds] - $pressed < $hold} return
    after cancel $timeout
    catch {gk::voice::call stt stop}
}

proc gk::talk::heard {kind text} {
    variable listening
    variable timeout
    switch $kind {
        partial {
            if {$text ne ""} {gk::bit::say $text heard}
        }
        final {
            set listening 0
            after cancel $timeout
            mark final
            if {$text eq ""} {
                gk::bit::mood idle
                gk::bit::say "I didn't hear anything. Hold the space bar and talk to me!"
                return
            }
            request $text
        }
        error {
            set listening 0
            gk::log "voice: $text"
            gk::bit::mood sorry
            gk::bit::say "I can't hear right now. You can type instead: press Return."
        }
    }
}

# Which list of `words` TEXT is: undo, quiet, or "".
proc gk::talk::command {text} {
    variable words
    set t [string trim [regsub -all {[^a-z ]} [string tolower $text] ""]]
    dict for {name list} $words {
        if {$t in $list} {return $name}
    }
    return ""
}

proc gk::talk::request {text} {
    gk::log "you: $text"
    gk::drawer::add you $text
    if {[gk::firstrun::heard $text]} return
    switch [command $text] {
        undo {
            oops
            return
        }
        quiet {
            catch {gk::voice::call tts stop}
            gk::bit::mood idle
            gk::bit::say ""
            return
        }
    }
    if {![gk::agent::available]} {
        speak "I can't think right now. Ask a grown-up to start me with my helper."
        gk::bit::mood sorry
        return
    }
    gk::undo::checkpoint
    set ack [gk::ack::phrase $text]
    mark ack
    speak $ack
    gk::bit::mood thinking
    set sel [gk::sel::get]
    gk::agent::ask $text [expr {[dict size $sel] ? [gk::sel::describe $sel] : ""}]
    mark request
    gk::firstrun::event request
}

# The events of the agent (gk::agent listener).
proc gk::talk::agent {kind text} {
    switch $kind {
        tool {
            gk::drawer::add tool $text
            if {[gk::bit::state] ni {speaking}} {gk::bit::mood thinking}
        }
        text {gk::drawer::add bit $text}
        done {
            mark answer
            gk::drawer::add done $text
            if {[string trim $text] eq ""} {set text "Done!"}
            speak [short $text]
        }
        error {
            gk::log "agent: $text"
            gk::drawer::add error $text
            speak "Oops, that did not work. Try again?"
            gk::bit::mood sorry
        }
    }
}

# The first two sentences of TEXT, with no marks of Markdown.
proc gk::talk::short {text} {
    set t [string map {` "" * "" # "" _ " "} $text]
    set t [regsub -all {\s+} [string trim $t] " "]
    set parts [regexp -all -inline {[^.!?]+[.!?]*} $t]
    return [string trim [join [lrange $parts 0 1] ""]]
}

# Bit says TEXT: in the bubble and with the TTS backend, if one works.
proc gk::talk::speak {text} {
    gk::bit::say $text
    if {[gk::voice::setting mute] || [gk::voice::pick tts] eq ""} {
        if {![gk::agent::busy]} {gk::bit::mood idle}
        return
    }
    gk::bit::mood speaking
    if {[catch {gk::voice::call tts say $text gk::talk::spoken} m]} {
        gk::log "voice: $m"
        gk::bit::mood idle
    }
}

proc gk::talk::spoken {} {
    if {[gk::bit::state] ne "speaking"} return
    gk::bit::mood [expr {[gk::agent::busy] ? "thinking" : "idle"}]
}

proc gk::talk::oops {} {
    set n [gk::undo::oops]
    gk::files::poll
    gk::firstrun::event undo
    if {$n} {
        gk::drawer::add bit "(undo)"
        speak "OK, I put it back."
    } else {
        speak "There is nothing to undo."
    }
}

# The box to type a line, for a computer with no microphone.
proc gk::talk::type {} {
    variable typing
    if {$typing eq "" || ![winfo exists $typing]} return
    $typing delete 0 end
    pack $typing -in [winfo parent $typing] -side left -fill x -expand 1 -padx 8 -before [winfo parent $typing].bubble
    pack forget [winfo parent $typing].bubble
    focus $typing
}

proc gk::talk::typed {} {
    variable typing
    set text [string trim [$typing get]]
    untype
    if {$text ne ""} {
        mark final
        request $text
    }
}

proc gk::talk::untype {} {
    variable typing
    set p [winfo parent $typing]
    pack forget $typing
    pack $p.bubble -side left -fill x -expand 1 -padx 8 -after $p.bit
    focus .
}

# The keys of the window. The space bar talks, unless the focus is in a
# box of text. Return opens the box to type.
proc gk::talk::bind {} {
    ::bind all <KeyPress-space> {if {[gk::talk::free %W]} {gk::talk::press; break}}
    ::bind all <KeyRelease-space> {if {[gk::talk::free %W]} {gk::talk::release; break}}
    ::bind all <KeyPress-Return> {if {[gk::talk::free %W] && ![string match *.screen %W]} {gk::talk::type; break}}
}

proc gk::talk::free {w} {
    if {$w eq "" || ![winfo exists $w]} {return 1}
    expr {[winfo class $w] ni {Entry TEntry Text Spinbox TSpinbox TCombobox}}
}
