# The talk with Bit: one way in, push to talk, and the turn of the agent.
#
# A press of the space bar or of Bit starts a listen at once, and Bit
# shows it in the same event (the bar: under 100 ms). A tap listens
# until the child is done (the endpoint of the STT backend, by the words
# so far), or until a second tap. A hold listens until the release. The
# words show in the bubble while the child talks. With no STT backend, a
# press opens the box to type a line instead; Return in the window opens
# it too.
#
# A press while Bit talks stops the voice of Bit at once, with the words
# that wait, and the game is silent while the child talks. An answer of
# the agent that comes in a listen waits: Bit says it after a listen
# with no request, and a new request drops its sound (the drawer keeps
# its text).
#
# The final text goes to `request`. A short command (gk::command: undo,
# stop, be quiet, play, pause, a tab) runs here with no agent, and the
# rest goes to the agent with the selection. Bit says a short "OK,
# making it longer!" (gk::ack) at once while the agent works. The sound
# of these words is made while the child still talks (`foresee`). The
# answer of the agent starts at its first whole sentence, while the rest
# comes. Bit says no error code: a turn that fails says "Oops, that did
# not work. Try again?", and the error goes to the log. An auth failure
# says that a grown-up needs to log in.
#
# A listen with no words does nothing: Bit says that it did not hear,
# and how to try again.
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
    # 1 while the space bar or the button is down.
    variable down 0
    # The words of Bit that wait for the end of a listen, and the count
    # of the listens with no words, one after the other.
    variable later ""
    variable missed 0
    # The sentences of the answer in progress that Bit said already.
    variable said {}
    # 1 when the last press stopped the voice of Bit.
    variable hushed 0
    # The game was silent for a listen.
    variable ducked 0
}

proc gk::talk::mark {name} {
    variable marks
    dict set marks $name [clock milliseconds]
}

# The start of a press: the space bar or a click on Bit. The repeats of
# a key that is down do nothing. A second tap ends the listen; a double
# click is one tap.
proc gk::talk::press {} {
    variable listening
    variable pressed
    variable timeout
    variable down
    if {$listening} {
        if {!$down && [clock milliseconds] - $pressed > 600} finish
        return
    }
    set down 1
    mark press
    set pressed [clock milliseconds]
    variable hushed [expr {[gk::bit::state] eq "speaking"}]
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
    duck 1
    if {[catch {gk::voice::call stt start gk::talk::heard} m]} {
        set listening 0
        duck 0
        gk::log "voice: $m"
        gk::bit::mood sorry
        gk::bit::say "I can't hear right now. You can type instead: press Return."
        return
    }
    # While the press lasts, a silence does not end the listen.
    catch {gk::voice::call stt keep 1}
    # The backend ends a listen itself. This is for one that does not.
    after cancel $timeout
    set timeout [after 32000 gk::talk::release force]
}

# The end of a press. A short press (a tap) keeps the listen until the
# child stops talking.
proc gk::talk::release {{how ""}} {
    variable listening
    variable pressed
    variable hold
    variable down 0
    if {!$listening} return
    if {$how ne "force" && [clock milliseconds] - $pressed < $hold} {
        catch {gk::voice::call stt keep 0}
        return
    }
    finish
    # A forced release ends the listen even when the backend sends no final text.
    if {$how eq "force"} {
        set listening 0
        duck 0
    }
}

# Asks the backend for its final text now.
proc gk::talk::finish {} {
    variable timeout
    after cancel $timeout
    # A backend that gives no final text in 15 s ends the listen too.
    set timeout [after 15000 {if {$::gk::talk::listening} {gk::talk::heard final ""}}]
    catch {gk::voice::call stt stop}
}

# The sound of the game is off while the child talks, so the microphone
# hears the child.
proc gk::talk::duck {on} {
    variable ducked
    if {$on} {
        if {!$::gk::play::running || !$::gk::play::sound || $::gk::headless} return
        set ducked 1
        catch {gamekit::machine sound off}
    } elseif {$ducked} {
        set ducked 0
        if {$::gk::play::running && $::gk::play::sound} {catch {gamekit::machine sound on}}
    }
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
    variable missed
    variable later
    # A text that comes after the end of its listen is dropped.
    if {!$listening} return
    switch $kind {
        partial {
            if {$text ne ""} {
                gk::bit::say $text heard
                foresee $text
            }
        }
        final {
            set listening 0
            duck 0
            after cancel $timeout
            mark final
            if {$text eq ""} {
                gk::bit::mood idle
                if {$later ne ""} {
                    set t $later
                    set later ""
                    speak $t
                    return
                }
                incr missed
                speak [missed $missed]
                return
            }
            set missed 0
            set later ""
            catch {set text [gk::names::fix $text]}
            request $text
        }
        error {
            set listening 0
            duck 0
            after cancel $timeout
            gk::log "voice: $text"
            gk::bit::mood sorry
            gk::bit::say "I can't hear right now. You can type instead: press Return."
        }
    }
}

# What Bit says when no words came: the first time to say it again, then
# what helps.
proc gk::talk::missed {n} {
    if {$n <= 1} {return "I didn't hear that. Tell me again?"}
    if {$n == 2} {return "I still can't hear you. Hold the space bar, and talk close to me."}
    return "I can't hear you. Is the microphone on? You can type too: press Return."
}

# Makes the sound of the first words of Bit before the child is done, so
# they start at once after the final text. A text that cannot be the end
# of a request, and a command, need no sound yet.
proc gk::talk::foresee {text} {
    if {[command $text] ne "" || [gk::voice::setting mute]} return
    if {[gk::endpoint::kind $text] in {open short}} return
    catch {gk::voice::call tts prepare [gk::ack::phrase $text]}
}

# The short command of TEXT, or "" (gk::command).
proc gk::talk::command {text} {
    return [gk::command::of $text]
}

proc gk::talk::request {text} {
    variable said {}
    gk::log "you: $text"
    gk::drawer::add you $text
    if {[gk::firstrun::heard $text]} return
    if {[local [command $text]]} return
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

# Runs a short command. Gives 0 when CMD is none, or cannot run now: then
# the words go to the agent.
proc gk::talk::local {cmd} {
    switch [lindex $cmd 0] {
        undo {oops}
        halt {halt}
        quiet {
            catch {gk::voice::call tts stop}
            gk::bit::mood idle
            gk::bit::say "OK, I'm quiet."
        }
        play {
            # In the Sound tab and the Music tab, "play" can be the sound:
            # the agent asks or finds out.
            if {[gk::app::currentTab] in {sound music}} {return 0}
            speak "OK, let's play!"
            gk::app::show game
            after 1 gk::talk::play
        }
        pause {
            if {!$::gk::play::running} {return 0}
            gk::game::pause
            speak "OK, the game waits."
        }
        tab {
            set tab [lindex $cmd 1]
            gk::app::show $tab
            speak "Here [dict get {sprites {are the sprites} levels {are the levels} sound {are the sounds} music {is the music} game {is the game}} $tab]!"
        }
        default {return 0}
    }
    return 1
}

# Plays the game. The Game tab has the reason of a failure, such as
# missing ROMs, and Bit says where to look.
proc gk::talk::play {} {
    set text [gk::game::action play]
    if {[string match Error:* $text]} {speak "I can't play it yet. Ask a grown-up to read the Game tab."}
}

# The events of the agent (gk::agent listener).
proc gk::talk::agent {kind text} {
    variable said
    switch $kind {
        sentence {
            # One whole sentence of an answer that still comes. Bit says
            # at most two, as `short` does.
            if {[gk::agent::pending] || [llength $said] >= 2} return
            set t [short $text]
            if {$t eq ""} return
            lappend said $t
            speak $t [expr {[llength $said] > 1}]
        }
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
            set all [short $text]
            # The sentences that Bit said while they came are not said
            # again. A text that differs from them is said whole.
            set before [join $said " "]
            set said {}
            if {$before eq ""} {
                speak $all
            } elseif {$before ne $all} {
                if {[string first $before $all] == 0} {
                    speak [string trim [string range $all [string length $before] end]] 1
                } else {
                    speak $all
                }
            }
        }
        error {
            gk::log "agent: $text"
            gk::drawer::add error $text
            set said {}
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
        # The program starts again now, not at the next request.
        # (No program in a test: AGENTS.md, rule 7.)
        if {!$::gk::headless} {after 500 {catch gk::agent::warm}}
    } elseif {$::gk::play::running} {
        gk::game::pause
        speak "OK, I stopped the game."
    } elseif {$::gk::talk::hushed} {
        # The press stopped the voice of Bit already.
        speak "OK."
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
# While the child talks, the text waits (the last one only). MORE adds
# the text to the words in the bubble: the next sentence of an answer.
proc gk::talk::speak {text {more 0}} {
    variable listening
    variable later
    if {$text eq ""} return
    if {$listening} {
        set later [string trim [expr {$more ? "$later $text" : $text}]]
        return
    }
    gk::bit::say [expr {$more ? "[gk::bit::text] $text" : $text}]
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
    variable hushed 0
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
