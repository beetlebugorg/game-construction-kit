# Tests of a listen: the end of a turn by the words, the live words, the
# short commands, the first words of Bit, and a press while Bit talks.
#
# A fake decoder stands in for the model, so each time here is a time of
# the sound, the same on a slow and a fast computer: `hear` gives blocks
# of 20 ms of a tone or of a quiet room to the listen. The decoder counts
# the parts with voice in the sound of a pass, and gives the text for
# that many parts at once.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::test::ear {
    variable texts {}
    variable final ""
    variable fed 0
    variable passes 0
    variable heard {}
    variable clock 0
    variable lastvoice 0
    variable audio {}
    # 1: a pass gives its text only with `answer`.
    variable slow 0
    variable waits {}
}

# The fake model and its stream: one pass over the sound of `feed`.
proc gk::test::ear::model {sub args} {
    variable final [dict get $args -final]
    variable fed 0
    return gk::test::ear::stream
}

proc gk::test::ear::stream {sub args} {
    variable final
    variable fed
    variable passes
    variable texts
    variable slow
    variable waits
    switch $sub {
        info {return [list seconds [expr {$slow ? 0 : $fed / 16000.0}]]}
        close {return ""}
    }
    set x [lindex $args 0]
    set fed [llength $x]
    incr passes
    set parts 0
    set zeros 1000
    for {set i 7} {$i < $fed} {incr i 320} {
        if {abs([lindex $x $i]) > 0.05} {
            if {$zeros >= 200} {incr parts}
            set zeros 0
        } else {
            incr zeros 20
        }
    }
    set t [lindex $texts $parts-1]
    set script [list {*}$final [list text $t start 0 end 1]]
    if {$slow} {
        set waits $script
    } elseif {$t ne ""} {
        uplevel #0 $script
    }
}

# The end of a slow pass.
proc gk::test::ear::answer {} {
    variable waits
    set w $waits
    set waits {}
    if {[llength $w]} {uplevel #0 $w}
}

proc gk::test::ear::got {kind text} {
    variable heard
    variable clock
    variable lastvoice
    lappend heard [list $kind $text [expr {$clock - $lastvoice}]]
}

# Runs a listen on SOUND, a list of `voice MS` and `quiet MS` (a room
# with the noise ROOM). TEXTS has the text of the first part, of the
# first 2 parts, and so on. Gives the final text
# and the milliseconds from the last voice to it, or "open" when the
# listen goes on. SCRIPT runs after the sound.
proc gk::test::hear {texts sound {room 0.001} {script {}}} {
    set ns ::gk::voice::stt::speech
    rename ${ns}::warmup ::gk::test::warmKeep
    proc ${ns}::warmup {} {return ::gk::test::ear::model}
    set had [llength [info commands ::ztcl::audio]]
    if {$had} {rename ::ztcl::audio ::gk::test::audioKeep}
    proc ::ztcl::audio {args} {lappend ::gk::test::ear::audio [lrange $args 0 1]; return mic}
    set ::gk::test::ear::audio {}
    set ::gk::test::ear::texts $texts
    set ::gk::test::ear::heard {}
    set ::gk::test::ear::clock 0
    set ::gk::test::ear::lastvoice 0
    set block(voice) [lrepeat 40 0.2 0.15 -0.1 -0.2 -0.15 0.1 0.18 0.2]
    set block(soft) [lmap v $block(voice) {expr {$v * 0.08}}]
    set block(quiet) [lrepeat 160 $room [expr {-$room}]]
    set ::gk::test::ear::voice $block(voice)
    set ::gk::test::ear::quiet $block(quiet)
    try {
        ${ns}::start gk::test::ear::got
        foreach {kind ms} $sound {
            for {set i 0} {$i < $ms / 20} {incr i} {
                incr ::gk::test::ear::clock 20
                if {$kind ne "quiet"} {set ::gk::test::ear::lastvoice $::gk::test::ear::clock}
                if {[set ${ns}::cmd] eq ""} break
                ${ns}::block $block($kind)
            }
        }
        uplevel 1 $script
        set f [lsearch -inline -index 0 $::gk::test::ear::heard final]
        set r [expr {$f eq "" ? "open" : [lrange $f 1 2]}]
    } finally {
        set ${ns}::cmd ""
        ${ns}::reset
        gk::test::until 0 30
        rename ::ztcl::audio {}
        if {$had} {rename ::gk::test::audioKeep ::ztcl::audio}
        rename ${ns}::warmup {}
        rename ::gk::test::warmKeep ${ns}::warmup
    }
    return $r
}

# "Undo" ends the listen at the end of its part; a whole sentence after a
# short wait.
test endpoint-command-at-once {
    gk::test::hear {"Undo."} {quiet 200 voice 400 quiet 3000}
} {Undo. 300}
test endpoint-whole-sentence {
    gk::test::hear {"Make this longer."} {quiet 200 voice 1000 quiet 3000}
} {{Make this longer.} 700}

# The microphone is off after the end of the listen.
test listen-microphone-off {
    gk::test::hear {"Undo."} {quiet 200 voice 400 quiet 3000}
    set ::gk::test::ear::audio
} {{listen -rate} {stop mic}}

# A pause after "um", "and", or a thing with no change does not cut the
# child off, and the last pass has the whole request.
test endpoint-patient {
    set r {}
    foreach {a b} {"Um." "Um, make the platform longer." "Make him red and" "Make him red and make him jump."
        "Make the platform." "Make the platform longer." "Put a coin, um," "Put a coin, um, on the tree."} {
        lappend r [gk::test::hear [list $a $b] {quiet 200 voice 600 quiet 1600 voice 800 quiet 3000}]
    }
    set r
} {{{Um, make the platform longer.} 700} {{Make him red and make him jump.} 700} {{Make the platform longer.} 700} {{Put a coin, um, on the tree.} 700}}

# A new word just before the end of the wait goes on with the listen.
test endpoint-late-word {
    gk::test::hear {"Draw a cat." "Draw a cat with a hat."} {quiet 200 voice 600 quiet 560 voice 500 quiet 3000}
} {{Draw a cat with a hat.} 700}

test endpoint-kinds {
    lmap t {"Undo." "Play." "Go to the sprites." "Make this longer." "Make the platform." "Make this" "Put a coin" "I want"
        "Draw a ghost." "What is this?" "I'm making up." "The red one, um" "" "Put a coin on." "Turn the sky blue."} {gk::endpoint::kind $t}
} {now play command done open open open open done done told open open open done}

# An unfinished sentence ends too, after the long wait.
test endpoint-open-ends {
    gk::test::hear {"Make the"} {quiet 200 voice 600 quiet 4000}
} {{Make the} 1900}

test endpoint-speech {
    lmap t {"Um." "And." "Oh!" "" "No." "Red." "Yes"} {gk::endpoint::speech $t}
} {0 0 0 0 1 1 1}

# Only a filler, a cough with no words, and a silence give no text.
test listen-nothing-heard {
    list [gk::test::hear {"Um."} {quiet 200 voice 300 quiet 4000}] \
        [gk::test::hear {""} {quiet 200 voice 100 quiet 400} 0.001 {
            # The stream gives no text: the end of its sound is the end.
            gk::test::until {$::gk::voice::stt::speech::stream eq ""} 2000
            for {set i 0} {$i < 100} {incr i} {
                incr ::gk::test::ear::clock 20
                gk::voice::stt::speech::block [lrepeat 320 0.0]
            }
        }] \
        [lindex [gk::test::hear {} {quiet 9000}] 0]
} {{{} 1900} {{} 1900} {}}

# A steady noise in the room does not hold the listen open.
test listen-noisy-room {
    gk::test::hear {"Draw a ghost."} {quiet 1000 voice 800 quiet 4000} 0.018
} {{Draw a ghost.} 700}

# Another person who talks softer does not hold it open.
test listen-other-voice {
    lindex [gk::test::hear {"Draw a ghost."} {quiet 1000 voice 800 soft 300 quiet 200 soft 900}] 0
} {Draw a ghost.}

# A child who talks from the first block, before a quiet one.
test listen-starts-at-once {
    gk::test::hear {"Draw a ghost."} {voice 900 quiet 60 voice 200 quiet 4000}
} {{Draw a ghost.} 700}

# The words show while the child talks: a pass over all of the sound for
# each 900 ms of new sound. The guess of the first sound is not shown.
test listen-live-words {
    set ::gk::test::ear::passes 0
    set r [gk::test::hear {"Draw a ghost."} {quiet 200 voice 2000 quiet 60}]
    list $r [lindex $::gk::test::ear::heard 0] [expr {$::gk::test::ear::passes in {2 3}}]
} {open {partial {Draw a ghost.} 0} 1}

# A slow model: one pass at a time, and the listen ends when the pass
# with all of the voice is done, not with the text of an older pass.
test listen-slow-model {
    set ::gk::test::ear::slow 1
    set ::gk::test::ear::passes 0
    set r [gk::test::hear {"Draw a"} {quiet 200 voice 1200 quiet 900} 0.001 {
        set n $::gk::test::ear::passes
        gk::test::ear::answer
        set open [expr {[lsearch -index 0 $::gk::test::ear::heard final] < 0}]
        set ::gk::test::ear::texts {"Draw a ghost."}
        # The next pass started with the answer of the first.
        set m $::gk::test::ear::passes
        lset ::gk::test::ear::waits end [list text "Draw a ghost."]
        gk::test::ear::answer
    }]
    set ::gk::test::ear::slow 0
    list $n $open $m [lindex $r 0]
} {1 1 2 {Draw a ghost.}}

# The end of a pass of a listen that ended does nothing in the next one.
test listen-old-pass {
    set ::gk::test::ear::slow 1
    gk::test::hear {"Old words"} {quiet 200 voice 1200}
    set old $::gk::test::ear::waits
    set ::gk::test::ear::slow 0
    set r [gk::test::hear {"Undo."} {quiet 200 voice 400 quiet 100} 0.001 {uplevel #0 $old}]
    list $r [lsearch -index 1 $::gk::test::ear::heard "Old words"]
} {open -1}

# A child far from the microphone: the pass gets a louder sound.
test listen-far-child {
    gk::test::hear {"Draw a ghost."} {quiet 1000 soft 800 quiet 3000}
} {{Draw a ghost.} 700}

# A stop (the release of a hold) gives the text with no wait for the
# endpoint and with no block of the window.
test listen-stop-async {
    set r [gk::test::hear {"Make the platform"} {quiet 200 voice 600} 0.001 {
        set t [clock milliseconds]
        gk::voice::stt::speech::stop
        set ::gk::test::blocked [expr {[clock milliseconds] - $t}]
        gk::test::until {[lsearch -index 0 $::gk::test::ear::heard final] >= 0} 3000
    }]
    list [lindex $r 0] [expr {$::gk::test::blocked < 50}]
} {{Make the platform} 1}

# While the child holds the button, no silence ends the listen.
test listen-hold-keeps {
    set r [gk::test::hear {"Undo." "Undo the red one."} {quiet 200} 0.001 {
        gk::voice::stt::speech::keep 1
        foreach {kind ms} {voice 400 quiet 5000 voice 600 quiet 3000} {
            for {set i 0} {$i < $ms / 20} {incr i} {gk::voice::stt::speech::block [set ::gk::test::ear::$kind]}
        }
        set during [lsearch -index 0 $::gk::test::ear::heard final]
        gk::voice::stt::speech::stop
        gk::test::until {[lsearch -index 0 $::gk::test::ear::heard final] >= 0} 3000
    }]
    list $during [lindex $r 0]
} {-1 {Undo the red one.}}

# A stop with no words gives an empty text.
test listen-stop-empty {
    lindex [gk::test::hear {} {quiet 400} 0.001 {
        gk::voice::stt::speech::stop
        gk::test::until {[lsearch -index 0 $::gk::test::ear::heard final] >= 0} 3000
    }] 0
} {}

test command-table {
    lmap t {"Undo." "Put it back!" "Bit, stop." "But stop." "Stop it now please" "Be quiet." "Let's play!" "Please play the game."
        "Go to the sprites." "Show me the sounds" "Can you open the levels?" "Go to Sprides." "Pause the game."} {gk::command::of $t}
} {undo undo halt halt halt quiet play play {tab sprites} {tab sound} {tab levels} {tab sprites} pause}

# One more word makes a request: a command never runs on a guess.
test command-never-guesses {
    lmap t {"Stop the monster." "Play a happy song." "Undo the red one." "Go to the castle." "Show me the big sprite"
        "Don't stop." "Quiet the zap sound." "I want to play with a dragon." "Go back to the blue one" ""} {gk::command::of $t}
} {{} {} {} {} {} {} {} {} {} {}}

# A name that the child made up comes back from a word with its sounds. A
# common word, a word that fits two names, and another word stay.
test names-sure-fix {
    set names {zorp blixa knight moth mogla mogli}
    lmap t {"Make Sorp jump." "Two sorps, please!" "Draw blicksa red" "Make my night jump." "Mothra is big" "Put a mogle here"
        "The smurf's hat" "Make it for the N E S." "I want a C 64 game" "Sharp corners"} {gk::names::fix $t $names}
} {{Make Zorp jump.} {Two zorps, please!} {Draw blicksa red} {Make my night jump.} {Mothra is big} {Put a mogle here} {The smurf's hat} {Make it for the NES.} {I want a C64 game} {Sharp corners}}

# A press while Bit talks: the voice stops in the same event, its queue
# is empty, and an answer that comes in the listen is not said over the
# child. After a new request the old answer stays silent.
test talk-barge-in {
    rename ::gk::voice::call ::gk::test::callKeep
    set ::gk::test::calls {}
    proc ::gk::voice::call {kind what args} {lappend ::gk::test::calls "$kind $what"; return ""}
    rename ::gk::voice::pick ::gk::test::pickKeep
    proc ::gk::voice::pick {kind} {return fake}
    rename ::gk::agent::ask ::gk::test::askKeep
    proc ::gk::agent::ask {args} {lappend ::gk::test::calls "ask [lindex $args 0]"}
    set old $::gk::agent
    set ::gk::agent fake
    try {
        gk::talk::speak "The platform is longer now."
        gk::talk::press
        gk::talk::release
        set pose [gk::bit::state]
        gk::talk::agent done "It is red now."
        set during [list $pose [gk::bit::state] $::gk::talk::later]
        gk::talk::heard final "Make it blue."
        set r [list $during $::gk::test::calls $::gk::talk::later]
    } finally {
        set ::gk::agent $old
        rename ::gk::voice::call {}
        rename ::gk::test::callKeep ::gk::voice::call
        rename ::gk::voice::pick {}
        rename ::gk::test::pickKeep ::gk::voice::pick
        rename ::gk::agent::ask {}
        rename ::gk::test::askKeep ::gk::agent::ask
        gk::bit::mood idle
    }
    set r
} {{listening listening {It is red now.}} {{tts say} {tts stop} {stt start} {stt keep} {stt keep} {tts say} {ask Make it blue.}} {}}

# No words: Bit says so, sends nothing, and gives more help each time.
test talk-not-heard {
    set r {}
    rename ::gk::agent::ask ::gk::test::askKeep
    proc ::gk::agent::ask {args} {set ::gk::test::asked 1}
    set ::gk::test::asked 0
    set ::gk::talk::missed 0
    gk::test::fakeStt {
        set ::gk::test::sttText ""
        foreach i {1 2} {
            gk::talk::press
            gk::talk::release force
            lappend r [gk::bit::text]
        }
    }
    rename ::gk::agent::ask {}
    rename ::gk::test::askKeep ::gk::agent::ask
    set ::gk::talk::missed 0
    list $r $::gk::test::asked
} {{{I didn't hear that. Tell me again?} {I still can't hear you. Hold the space bar, and talk close to me.}} 0}

# A second tap ends the listen; the repeats of a held key and a double
# click do not.
test talk-second-tap {
    gk::test::fakeStt {
        set ::gk::test::sttText ""
        set r {}
        gk::talk::press
        gk::talk::press
        lappend r $::gk::talk::listening
        gk::talk::release
        gk::talk::press
        gk::talk::release
        lappend r $::gk::talk::listening
        incr ::gk::talk::pressed -1000
        set ::gk::talk::down 0
        gk::talk::press
        lappend r $::gk::talk::listening
    }
    set ::gk::talk::missed 0
    set r
} {1 1 0}

# The tabs change at once, with no agent.
test talk-tab-local {
    gk::talk::request "Go to the sprites."
    set a [gk::app::currentTab]
    gk::talk::request "Show me the levels."
    list $a [gk::app::currentTab] [gk::bit::text]
} {sprites levels {Here are the levels!}}

# "Play" plays with no agent, and a game that does not start has its
# reason in plain words. In the Music tab the words go to the agent.
test talk-play-local {
    rename ::gk::game::action ::gk::test::actionKeep
    set ::gk::test::acts {}
    proc ::gk::game::action {what} {lappend ::gk::test::acts $what; return "Error: no ROMs"}
    gk::app::show levels
    try {
        set r [gk::talk::local play]
        gk::test::until {[llength $::gk::test::acts]} 2000
        gk::app::show music
        lappend r $::gk::test::acts [gk::bit::text] [gk::talk::local play]
    } finally {
        rename ::gk::game::action {}
        rename ::gk::test::actionKeep ::gk::game::action
        gk::app::show levels
    }
    set r
} {1 play {I can't play it yet. Ask a grown-up to read the Game tab.} 0}

# "Stop" after a press that stopped the voice of Bit: it did stop.
test talk-stop-after-voice {
    # The game of an earlier test does not count.
    set running $::gk::play::running
    set ::gk::play::running 0
    set ::gk::talk::hushed 1
    gk::talk::halt
    set a [gk::bit::text]
    set ::gk::talk::hushed 0
    gk::talk::halt
    set ::gk::play::running $running
    list $a [gk::bit::text]
} {OK. {I'm not doing anything.}}

# The answer of the agent: Bit says the first whole sentence while the
# rest comes, then only what is new.
test talk-answer-by-sentence {
    rename ::gk::talk::speak ::gk::test::speakKeep
    set ::gk::test::spoken {}
    proc ::gk::talk::speak {text {more 0}} {if {$text ne ""} {lappend ::gk::test::spoken $text}}
    set ::gk::talk::said {}
    try {
        gk::talk::agent sentence "It is longer now!"
        gk::talk::agent done "It is longer now! You can try it. The end."
        gk::talk::agent done "All red."
        # A line before a tool call is not the answer.
        gk::talk::agent sentence "Let me look."
        gk::talk::agent done "It is blue."
    } finally {
        rename ::gk::talk::speak {}
        rename ::gk::test::speakKeep ::gk::talk::speak
    }
    set ::gk::test::spoken
} {{It is longer now!} {You can try it.} {All red.} {Let me look.} {It is blue.}}
