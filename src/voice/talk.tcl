# The talk with Bit: one way in, push to talk, and the turn of the agent.
#
# A press of the space bar or of Bit starts a listen at once, and Bit
# shows it in the same event (the bar: under 100 ms). A tap listens
# until the child stops talking (the endpoint of the STT backend), and a
# hold listens until the release. With no STT backend, a press opens the
# box to type a line instead; Return in the window opens it too.
#
# The final text goes to `request`: the words "undo" and "oops" undo at
# once, "stop" stops the agent, "be quiet" stops the voice, and the rest
# goes to the agent with the selection. Bit says a short "OK, making it
# longer!" (gk::ack) at once while the agent works, then the answer of
# the agent. Bit says no error code: a turn that fails says "Oops, that
# did not work. Try again?", and the error goes to the log. An auth
# failure says that a grown-up needs to log in.
#
# A listen keeps its pose: the events of the agent and the speech do not
# change the mood while the child talks (gk::talk::mood).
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
        halt {stop {stop it} {stop that}}
        quiet {{be quiet} quiet shh hush {stop talking}}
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
        speak "I can't hear yet. Type to me here, then press Return."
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
    # A forced release ends the listen even when the backend sends no final text.
    if {$how eq "force"} {set listening 0}
}

# Bit's mood, unless a listen has the pose: the agent and the speech do
# not change it while the child talks.
proc gk::talk::mood {m} {
    variable listening
    if {$listening} return
    gk::bit::mood $m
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
        halt {
            halt
            return
        }
        quiet {
            catch {gk::voice::call tts stop}
            gk::bit::mood idle
            gk::bit::say "OK, I'm quiet."
            return
        }
    }
    if {![gk::agent::available]} {
        gk::log "agent: claude not found. Searched: $::gk::agent_searched"
        gk::drawer::add error "Bit needs Claude Code, and it was not found. Install Claude Code, run claude once in a terminal to log in, then open gamekit again."
        speak "I can't think right now. Ask a grown-up to help."
        gk::bit::mood sorry
        # The tour goes on: the request is answered, with no answer of Bit.
        gk::firstrun::event request
        return
    }
    # The snapshot is taken when no turn runs: while the agent writes, the
    # files are mid-edit, and an undo to that snapshot is not the state before.
    # A request during a turn waits in the agent queue, after the turn.
    if {[gk::agent::busy]} {
        set ack "Got it. I will do that next."
    } else {
        gk::undo::checkpoint
        set ack [gk::ack::phrase $text]
    }
    mark ack
    speak $ack
    if {[gk::bit::state] ne "speaking"} {gk::bit::mood thinking}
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
            if {[gk::bit::state] ni {speaking}} {mood thinking}
        }
        text {gk::drawer::add bit $text}
        done {
            mark answer
            gk::drawer::add done $text
            # The answer to a turn that the person went past is not said.
            if {[gk::agent::pending]} return
            if {[string trim $text] eq ""} {set text "Done!"}
            speak [short $text]
        }
        error {
            gk::log "agent: $text"
            gk::drawer::add error $text
            speak [failure $text]
            mood sorry
        }
    }
}

# What Bit says for a failed turn with the error TEXT. An error about the
# login says what the grown-up does; the other errors give no reason.
proc gk::talk::failure {text} {
    if {[regexp -nocase {log ?in|not logged|logged out|authenticat|api key|unauthori[sz]ed|credential} $text]} {
        return "A grown-up needs to log in to my helper. Run claude in a terminal, then try again."
    }
    return "Oops, that did not work. Try again?"
}

# Stops the agent when it works, with a word to the child. The stop of
# the agent drops the turns that wait in its queue.
proc gk::talk::halt {} {
    if {[gk::agent::busy]} {
        gk::agent::stop
        speak "OK, I stopped."
    } else {
        speak "I'm not doing anything."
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
        if {![gk::agent::busy]} {mood idle}
        return
    }
    mood speaking
    if {[catch {gk::voice::call tts say $text gk::talk::spoken} m]} {
        gk::log "voice: $m"
        mood idle
    }
}

proc gk::talk::spoken {} {
    if {[gk::bit::state] ne "speaking"} return
    mood [expr {[gk::agent::busy] ? "thinking" : "idle"}]
}

proc gk::talk::oops {} {
    # The undo of a turn that still writes would restore files that the
    # turn changes after the restore, so Oops waits for the turn.
    if {[gk::agent::busy]} {
        speak "Wait, I'm still changing it. Let me finish, then I'll put it back."
        return
    }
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
    # The box is open already: a second click on Bit keeps its text.
    if {[winfo manager $typing] ne ""} {
        focus $typing
        return
    }
    $typing delete 0 end
    pack $typing -in [winfo parent $typing] -side left -fill x -expand 1 -padx 8 -before [winfo parent $typing].bubble
    pack forget [winfo parent $typing].bubble
    focus $typing
}

proc gk::talk::typed {} {
    variable typing
    if {$typing eq "" || ![winfo exists $typing]} return
    set text [string trim [$typing get]]
    untype
    if {$text ne ""} {
        mark final
        request $text
    }
}

proc gk::talk::untype {} {
    variable typing
    if {$typing eq "" || ![winfo exists $typing]} return
    set p [winfo parent $typing]
    $typing delete 0 end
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
    # A list and a box of text keep their own keys: Return in the list of
    # the levels picks nothing for Bit.
    expr {[winfo class $w] ni {Entry TEntry Text Spinbox TSpinbox TCombobox Listbox}}
}
