# Tests of the voice of Bit: the order of the backends, the first words,
# the words of undo, the agent with a fake program, and the latency
# targets of docs/dev/plan.md (each measured here):
#   - Bit shows that it hears under 100 ms after the press;
#   - the text is back under 1 s after the child stops (needs the model);
#   - the first spoken word under 2 s after the request (needs a voice);
#   - the window never waits on the agent (no gap of the event loop over
#     100 ms during a turn of 1.5 s).
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

# A fake STT backend in place of ztcl::speech for one body.
proc gk::test::fakeStt {body} {
    rename ::gk::voice::stt::speech::available ::gk::test::sttAvail
    rename ::gk::voice::stt::speech::start ::gk::test::sttStart
    rename ::gk::voice::stt::speech::stop ::gk::test::sttStop
    proc ::gk::voice::stt::speech::available {} {return ""}
    proc ::gk::voice::stt::speech::start {cmd} {set ::gk::test::sttCmd $cmd}
    proc ::gk::voice::stt::speech::stop {} {
        if {$::gk::test::sttCmd ne ""} {
            set c $::gk::test::sttCmd
            set ::gk::test::sttCmd ""
            {*}$c final $::gk::test::sttText
        }
    }
    try {uplevel 1 $body} finally {
        foreach p {available start stop} {
            rename ::gk::voice::stt::speech::$p {}
        }
        rename ::gk::test::sttAvail ::gk::voice::stt::speech::available
        rename ::gk::test::sttStart ::gk::voice::stt::speech::start
        rename ::gk::test::sttStop ::gk::voice::stt::speech::stop
    }
}
set ::gk::test::sttCmd ""
set ::gk::test::sttText ""

test voice-order {
    set r [list [dict keys [gk::voice::backends stt]] [dict keys [gk::voice::backends tts]]]
    lappend r [dict get [gk::voice::backends stt] cloud]
} {{speech system cloud} {ours system cloud} {no cloud service yet}}

test voice-pick-skips-cloud {
    # The local backends are off and the cloud is on: the cloud is picked
    # only with the setting on.
    set local {speech system}
    foreach n $local {
        rename ::gk::voice::stt::${n}::available ::gk::test::avail_$n
        proc ::gk::voice::stt::${n}::available {} {return "off"}
    }
    rename ::gk::voice::stt::cloud::available ::gk::test::avail_cloud
    proc ::gk::voice::stt::cloud::available {} {return ""}
    set off [gk::voice::pick stt]
    gk::voice::setting cloud 1
    set on [gk::voice::pick stt]
    gk::voice::setting cloud 0
    foreach n [list {*}$local cloud] {
        rename ::gk::voice::stt::${n}::available {}
        rename ::gk::test::avail_$n ::gk::voice::stt::${n}::available
    }
    list [expr {$off eq ""}] [expr {$on eq "cloud"}]
} {1 1}

test ack-phrases {
    lmap t {"make this longer" "Please make my knight jump higher" "Can you add a door here?"
        "what is this" "the sky should be green" "make the big red dragon fly over all the castle walls"} {
        gk::ack::phrase $t
    }
} {{OK, making it longer!} {OK, making your knight jump higher!} {OK, adding a door here!} {Let me look!} {OK, let me try!} {OK, on it!}}

test ack-lead-words {
    lmap t {"Bit, can you add a door?" "Hey Bit, can you add a door?" "Please, can you make the sky blue"} {
        gk::ack::phrase $t
    }
} {{OK, adding a door!} {OK, adding a door!} {OK, making the sky blue!}}

test ack-polite-question {
    lmap t {"Could you tell me why?" "Can you jump?" "hey bit, what is this?" "would you please move the box"
        "Can you jump when I press up?"} {
        gk::ack::phrase $t
    }
} {{Let me look!} {OK, let me try!} {Let me look!} {OK, moving the box!} {OK, let me try!}}

test talk-words {
    lmap t {Undo "Oops!" "undo that" "stop" "make it blue"} {gk::talk::command $t}
} {undo undo undo halt {}}

test talk-quiet-words {
    lmap t {"be quiet" shh "stop talking"} {gk::talk::command $t}
} {quiet quiet quiet}

# Oops waits for a turn that still writes: no restore, and Bit says why.
test talk-oops-waits {
    set before [gk::files::read sounds/jump.sound]
    gk::undo::checkpoint
    gk::files::write sounds/jump.sound "chip sid wave noise freq 100\n"
    set ::gk::agent::busy 1
    gk::talk::oops
    set ::gk::agent::busy 0
    set kept [expr {[gk::files::read sounds/jump.sound] ne $before}]
    gk::undo::oops
    list $kept [gk::bit::text]
} {1 {Wait, I'm still changing it. Let me finish, then I'll put it back.}}

# Stop ends the agent turn and says so; it is not the quiet of the voice.
test talk-stop-ends-turn {
    set ::gk::agent::busy 1
    gk::talk::halt
    list [gk::agent::busy] [gk::bit::text]
} {0 {OK, I stopped.}}

test talk-quiet-says-so {
    gk::talk::request "be quiet"
    gk::bit::text
} {OK, I'm quiet.}

# A listen keeps its pose: an event of the agent does not change it.
test talk-listen-keeps-pose {
    set old $::gk::talk::listening
    set ::gk::talk::listening 1
    gk::bit::mood listening
    gk::talk::mood thinking
    set s [gk::bit::state]
    set ::gk::talk::listening $old
    set s
} listening

# A forced release ends the listen even when the backend sends no final.
test talk-release-force-ends {
    gk::test::fakeStt {
        gk::talk::press
        set ::gk::test::sttCmd ""
        gk::talk::release force
        set r $gk::talk::listening
    }
    set r
} 0

test talk-failure-login {
    list [gk::talk::failure "Please run /login first"] [gk::talk::failure "it broke"]
} {{A grown-up needs to log in to my helper. Run claude in a terminal, then try again.} {Oops, that did not work. Try again?}}

test talk-free-listbox {
    listbox .talk-test-list
    set r [gk::talk::free .talk-test-list]
    destroy .talk-test-list
    set r
} 0

test talk-typed-no-box {
    set old $::gk::talk::typing
    set ::gk::talk::typing ""
    gk::talk::typed
    gk::talk::untype
    set ::gk::talk::typing $old
    set ok 1
} 1

test undo-oops {
    set before [gk::files::read sounds/jump.sound]
    gk::undo::checkpoint
    gk::files::write sounds/jump.sound "chip sid wave noise freq 100\n"
    set n [gk::undo::oops]
    list $n [expr {[gk::files::read sounds/jump.sound] eq $before}]
} {1 1}

# A press shows "listening" at once: the target is under 100 ms. The
# test runs the script of the binding of a click on Bit.
test latency-listen {
    gk::test::fakeStt {
        set t0 [clock microseconds]
        uplevel #0 [bind .bar.bit <ButtonPress-1>]
        set ok [gk::test::until {[gk::bit::state] eq "listening"} 1000]
        set ms [expr {([clock microseconds] - $t0) / 1000.0}]
        uplevel #0 [bind .bar.bit <ButtonRelease-1>]
        set ::gk::test::sttText ""
        gk::talk::release force
    }
    # The 100 ms target is checked in a release build only: a Debug build
    # draws the window 5 to 10 times slower, so its time is not checked.
    set fast [expr {($::gk::optimize eq "debug" || $ms < 100) ? 1 : 0}]
    list $ok $fast [gk::bit::state]
} {1 1 idle}

# The agent with the fake program: the first words come at once, the
# answer after the turn, and the event loop never stops for long while
# the agent works on a slow request.
test agent-turn-fake {
    set old $::gk::agent
    set ::gk::agent [list $::gk::exe --script [file join [file dirname $::gk::test::root] tests fake-agent.tcl]]
    set ::gk::agent::session ""
    file delete [gk::files::abs .gamekit/session]
    set ::gk::talk::marks {}
    gk::talk::request "make this slow one longer"
    set ack [gk::bit::text]
    # The gaps of the event loop while the agent works.
    # The target is 100 ms. A Debug build draws the window 5 to 10 times
    # slower, so it gets 250 ms.
    set limit [expr {$::gk::optimize eq "debug" ? 250 : 100}]
    set ::gk::test::gap 0
    set ::gk::test::last [clock milliseconds]
    proc ::gk::test::beat {} {
        set now [clock milliseconds]
        set ::gk::test::gap [expr {max($::gk::test::gap, $now - $::gk::test::last)}]
        set ::gk::test::last $now
        if {[gk::agent::busy]} {after 10 ::gk::test::beat}
    }
    ::gk::test::beat
    set ok [gk::test::until {![gk::agent::busy]} 8000]
    set answer [gk::bit::text]
    set session [lindex [gk::files::read .gamekit/session] 0]
    gk::agent::stop
    set ::gk::agent $old
    set asked [lindex [lsearch -inline -index 0 $gk::agent::turns you] 1]
    list $ok $ack $asked $answer \
        $session [expr {$::gk::test::gap < $limit ? 1 : "gap $::gk::test::gap ms"}]
} {1 {OK, making it slow one longer!} {make this slow one longer} {It is longer now! You can try it.} fake-session-1 1}

test agent-error-plain-words {
    set old $::gk::agent
    set ::gk::agent [list $::gk::exe --script [file join [file dirname $::gk::test::root] tests fake-agent.tcl]]
    gk::talk::request "make it fail"
    gk::test::until {![gk::agent::busy]} 8000
    set text [gk::bit::text]
    gk::agent::stop
    set ::gk::agent $old
    list $text [gk::bit::state]
} {{Oops, that did not work. Try again?} sorry}

# The first spoken word: the voice of the system starts at once with the
# short answer, and says it in well under 2 s. Measured with `say -o` on
# macOS (the time to make the whole sound of the short answer), the best
# of 3 tries, so a busy host (a build at the same time) does not fail it.
test latency-first-word {
    if {[gk::voice::pick tts] ne "system" || [file tail [gk::voice::tts::system::program]] ne "say"} {
        set r skipped
    } else {
        # The file is in the project, since the project files do not reach
        # outside the project folder.
        set rel .gamekit/ack-test.wav
        file mkdir [gk::files::abs .gamekit]
        set ms 100000
        for {set i 0} {$i < 3 && $ms >= 2000} {incr i} {
            set t0 [clock milliseconds]
            exec {*}[gk::voice::tts::system::argvFile [gk::ack::phrase "make this longer"] [gk::files::abs $rel]]
            gk::lipsync::envelope [gk::files::readBytes $rel] 20
            set ms [expr {min($ms, [clock milliseconds] - $t0)}]
        }
        set r [expr {$ms < 2000 ? "ok" : "slow: $ms ms"}]
    }
    set r
} [expr {$::gk::os eq "macos" ? "ok" : "skipped"}]

# The text after the child stops: a request of `say` at 16 kHz goes into
# the stream of ztcl::speech at the speed of the audio; the final text
# must come under 1 s after the end of the voice. Needs the model in the
# cache (the first launch downloads it), `say`, and a release build: the
# kernels of a Debug build are 5 times slower.
test latency-text {
    if {![gk::voice::stt::speech::cached] || [auto_execok say] eq "" || $::gk::optimize eq "debug"} {
        set r skipped
    } else {
        set wav [file join [gk::test::tempdir] ask.wav]
        exec say -o $wav --data-format=LEI16@16000 -- "Make this platform longer."
        set f [open $wav rb]
        set data [read $f]
        close $f
        # The samples after the header of 44 bytes (say writes a plain WAV
        # with a FLLR chunk first: find the data chunk).
        set at [expr {[string first data $data] + 8}]
        binary scan [string range $data $at end] s* ints
        set samples [lmap v $ints {expr {$v / 32768.0}}]
        set m [gk::voice::stt::speech::warmup]
        set ::gk::test::final ""
        set s [$m stream {*}[gk::voice::stt::speech::options] \
            -final {apply {d {if {$::gk::test::final eq ""} {set ::gk::test::final [clock milliseconds]}; append ::gk::test::words [dict get $d text]}}}]
        set ::gk::test::words ""
        # 20 ms blocks at the speed of the audio, then silence.
        set n [llength $samples]
        set start [clock milliseconds]
        for {set i 0} {$i < $n} {incr i 320} {
            $s feed [lrange $samples $i [expr {$i + 319}]]
            set due [expr {$start + ($i + 320) / 16}]
            while {[clock milliseconds] < $due} {gk::test::until 0 [expr {$due - [clock milliseconds]}]}
        }
        set end [clock milliseconds]
        set silence [lrepeat 320 0.0]
        while {$::gk::test::final eq "" && [clock milliseconds] - $end < 3000} {
            $s feed $silence
            gk::test::until 0 20
        }
        $s close
        set ms [expr {$::gk::test::final eq "" ? 9999 : $::gk::test::final - $end}]
        set r [expr {$ms < 1000 && [string match -nocase *platform* $::gk::test::words] ? "ok" : "$ms ms: $::gk::test::words"}]
    }
    set r
} [expr {[gk::voice::stt::speech::cached] && $::gk::os eq "macos" && $::gk::optimize ne "debug" ? "ok" : "skipped"}]

# The grown-ups' menu opens only after a hold of 3 s.
test grownups-hold {
    set n $::gk::grownups::opened
    gk::grownups::press
    gk::test::until 0 500
    gk::grownups::release
    set short [expr {$::gk::grownups::opened - $n}]
    gk::grownups::press
    set t0 [clock milliseconds]
    gk::test::until {$::gk::grownups::opened > $n} 4000
    set ms [expr {[clock milliseconds] - $t0}]
    catch {.grownups unpost}
    list $short [expr {$::gk::grownups::opened - $n}] [expr {$ms >= 2900}]
} {0 1 1}

# The setting slow lowers the speed of each way to speak: the command of
# the system voice and the WAV file that gamekit plays itself (lip sync
# and the characters), for say, espeak, and Windows.
test tts-slow {
    set r {}
    foreach slow {0 1} {
        gk::voice::setting slow $slow
        lappend r [lindex [gk::voice::bit::shaped [gk::voice::bit::get]] 1]
        foreach kind {say espeak sapi} {lappend r [gk::voice::tts::system::options $kind]}
    }
    gk::voice::setting slow 0
    set normal [lrange $r 0 3]
    set slower [lrange $r 4 7]
    list [expr {[lindex $slower 0] < [lindex $normal 0]}] \
        [expr {[lindex $slower 1 end] < [lindex $normal 1 end]}] \
        [expr {$slower ne $normal}]
} {1 1 1}

# A failed listen gives its reason: the caller logs it. The stream and the
# model are fakes, and the microphone fails with "no mic".
test stt-start-error {
    rename ::gk::voice::stt::speech::warmup ::gk::test::sttWarm
    proc ::gk::voice::stt::speech::warmup {} {return ::gk::test::fakeModel}
    proc ::gk::test::fakeModel {args} {return ::gk::test::fakeListener}
    proc ::gk::test::fakeListener {args} {return ""}
    set had [llength [info commands ::ztcl::audio]]
    if {$had} {rename ::ztcl::audio ::gk::test::audioOld}
    proc ::ztcl::audio {args} {error "no mic"}
    set msg ""
    try {
        gk::voice::stt::speech::start {}
    } on error {m o} {
        set msg $m
    } finally {
        rename ::ztcl::audio {}
        if {$had} {rename ::gk::test::audioOld ::ztcl::audio}
        rename ::gk::voice::stt::speech::warmup {}
        rename ::gk::test::sttWarm ::gk::voice::stt::speech::warmup
        rename ::gk::test::fakeModel {}
        rename ::gk::test::fakeListener {}
    }
    set msg
} {no mic}

# A save that fails keeps the settings file of the last save: the temp
# file of the save is a folder here, so the write fails.
test settings-save-keeps-old {
    set saved $::gk::voice::settings
    set oldFile $::gk::voice::file
    set oldHead $::gk::headless
    set f [file join [gk::test::tempdir] settings.tcl]
    set ::gk::voice::file $f
    set ::gk::headless 0
    gk::voice::setting slow 1
    file mkdir $f.tmp
    gk::voice::setting slow 0
    gk::voice::load
    set slow [gk::voice::setting slow]
    file delete -force $f.tmp
    set ::gk::voice::file $oldFile
    set ::gk::headless $oldHead
    set ::gk::voice::settings $saved
    set slow
} 1

# A field of voice.json that the check refuses keeps its default: the
# speech of Bit still builds its command.
test voice-json-bad-field {
    set d [gk::test::tempdir]
    gk::test::in $d {
        file mkdir [file dirname [gk::files::abs [gk::voice::bit::path]]]
        gk::files::write [gk::voice::bit::path] {{"pitch": "high", "speed": 1.5}}
        set v [gk::voice::bit::get]
        set argv [expr {[catch {gk::voice::tts::system::argv hi}] ? "error" : "ok"}]
        file delete [gk::files::abs [gk::voice::bit::path]]
        list [dict get $v pitch] [dict get $v speed] $argv
    }
} {0 1.5 ok}

# NaN is no pitch: the check refuses it in plain words, and voice.json is
# not written.
test voice-bit-nan {
    set d [gk::test::tempdir]
    gk::test::in $d {
        set failed [catch {gk::voice::bit::change {pitch NaN}} m]
        list $failed $m [file exists [gk::files::abs [gk::voice::bit::path]]]
    }
} {1 {the pitch goes from -12 to 12} 0}

# A name that is no field of the voice is an error, not a silent drop.
test voice-bit-unknown-key {
    set d [gk::test::tempdir]
    gk::test::in $d {
        set failed [catch {gk::voice::bit::change {picth 3}} m]
        list $failed $m [file exists [gk::files::abs [gk::voice::bit::path]]]
    }
} {1 {I don't know the voice setting "picth"} 0}

# A settings file that does not read is kept as settings.tcl.bak before
# the next save replaces it.
test settings-bad-file-kept {
    set saved $::gk::voice::settings
    set oldFile $::gk::voice::file
    set f [file join [gk::test::tempdir] settings.tcl]
    set ::gk::voice::file $f
    set ch [open $f w]
    puts $ch "slow \{"
    close $ch
    gk::voice::load
    set bak [file exists $f.bak]
    set slow [gk::voice::setting slow]
    file delete -force $f $f.bak
    set ::gk::voice::file $oldFile
    set ::gk::voice::settings $saved
    list $bak $slow
} {1 0}

# With no agent program the reason is plain, and the tour gets the
# request as answered, so it does not wait on the talk step.
test talk-no-agent-words {
    rename ::gk::agent::available ::gk::test::agentOld
    proc ::gk::agent::available {} {return 0}
    set ::gk::test::tourSeen {}
    rename ::gk::firstrun::event ::gk::test::eventOld
    proc ::gk::firstrun::event {name} {lappend ::gk::test::tourSeen $name}
    try {
        gk::talk::request "make a cat game"
    } finally {
        rename ::gk::firstrun::event {}
        rename ::gk::test::eventOld ::gk::firstrun::event
        rename ::gk::agent::available {}
        rename ::gk::test::agentOld ::gk::agent::available
    }
    list [gk::bit::text] $::gk::test::tourSeen
} {{I can't think right now. Ask a grown-up to help.} request}

# A model download that ends with no model on disk (no network) does not
# tell the child that Bit can hear: the hook gets no -1 then.
test stt-fetch-failed-silent {
    set f [file join [gk::test::tempdir] empty.txt]
    set w [open $f w]
    close $w
    set ::gk::test::progSeen {}
    proc ::gk::test::prog {args} {lappend ::gk::test::progSeen {*}$args}
    rename ::gk::voice::stt::speech::cached ::gk::test::cachedOld
    proc ::gk::voice::stt::speech::cached {} {return $::gk::test::cachedNow}
    set old $::gk::voice::stt::speech::onprogress
    set oldFetch $::gk::voice::stt::speech::fetch
    set ::gk::voice::stt::speech::onprogress ::gk::test::prog
    set out {}
    foreach now {0 1} {
        set ::gk::test::cachedNow $now
        set ::gk::voice::stt::speech::fetch [open $f r]
        set ::gk::test::progSeen {}
        gk::voice::stt::speech::fetchLine
        lappend out $::gk::test::progSeen
    }
    rename ::gk::voice::stt::speech::cached {}
    rename ::gk::test::cachedOld ::gk::voice::stt::speech::cached
    set ::gk::voice::stt::speech::onprogress $old
    set ::gk::voice::stt::speech::fetch $oldFetch
    set out
} {{} -1}

# The PowerShell text of a voice has each single-quote character doubled,
# so a typographic quote does not end the string.
test tts-powershell-quote {
    set saved $::gk::voice::tts::system::prog
    set ::gk::voice::tts::system::prog powershell.exe
    set cmd [lindex [gk::voice::tts::system::argv "x\u2019; Write-Output pwned; \u2018"] 3]
    set ::gk::voice::tts::system::prog $saved
    expr {[string first "Speak('x\u2019\u2019; Write-Output pwned; \u2018\u2018')" $cmd] >= 0}
} 1

# One program at a time: a say while a program runs does not start a
# second one, and the queue waits.
test tts-next-one-at-a-time {
    set saved $::gk::voice::tts::system::chan
    set ::gk::voice::tts::system::chan playing
    set ::gk::voice::tts::system::queue {one {} two {}}
    gk::voice::tts::system::next
    set n [llength $::gk::voice::tts::system::queue]
    set ::gk::voice::tts::system::chan $saved
    set ::gk::voice::tts::system::queue {}
    set n
} 4

# A say that fails leaves no words for play: the WAV file of an earlier
# say is removed before the program runs. The stub of play fails on a
# missing file, as the real play does when it opens the file.
test tts-failed-say {
    set d [gk::test::tempdir]
    set prog [file join $d say]
    set f [open $prog w]
    puts $f "#!/bin/sh\nexit 1"
    close $f
    file attributes $prog -permissions 0755
    set saved [list $::gk::voice::tts::system::prog $::gk::voice::tts::system::queue \
        $::gk::voice::tts::system::chan $::gk::voice::tts::system::done]
    set hadAudio [llength [info commands ::ztcl::audio]]
    if {$hadAudio} {rename ::ztcl::audio ::gk::test::audioOld}
    proc ::ztcl::audio {args} {}
    rename gk::voice::tts::system::play ::gk::test::ttsPlay
    set ::gk::test::played 0
    proc gk::voice::tts::system::play {file} {
        if {![file exists $file]} {error "no file"}
        incr ::gk::test::played
    }
    set ::gk::voice::tts::system::prog $prog
    set ::gk::voice::tts::system::chan ""
    set ::gk::voice::tts::system::done ""
    set out [gk::test::in $d {
        set wav [file join $d .gamekit say.wav]
        file mkdir [file dirname $wav]
        set f [open $wav wb]
        puts -nonewline $f "one"
        close $f
        gk::voice::tts::system::say two {}
        gk::test::until {$::gk::voice::tts::system::chan eq "" && ![llength $::gk::voice::tts::system::queue]} 5000
        list [file exists $wav] $::gk::test::played
    }]
    rename gk::voice::tts::system::play {}
    rename ::gk::test::ttsPlay gk::voice::tts::system::play
    rename ::ztcl::audio {}
    if {$hadAudio} {rename ::gk::test::audioOld ::ztcl::audio}
    lassign $saved ::gk::voice::tts::system::prog ::gk::voice::tts::system::queue \
        ::gk::voice::tts::system::chan ::gk::voice::tts::system::done
    set out
} {0 0}

# A folder with a tiny Whisper model of zeros, which `ztcl::speech load`
# accepts: 1 layer, 16 dimensions, 8 mel bins, and 16 tokens.
proc gk::test::tinyModel {} {
    set dir [gk::test::tempdir]
    set tensors {}
    foreach side {encoder decoder} rows {1500 8} {
        lappend tensors $side.embed_positions.weight [list $rows 16]
        set l $side.layers.0
        set atts [expr {$side eq "encoder" ? "self_attn" : "self_attn encoder_attn"}]
        foreach att $atts {
            foreach p {q k v out} {lappend tensors $l.$att.${p}_proj.weight {16 16}}
            foreach p {q v out} {lappend tensors $l.$att.${p}_proj.bias 16}
            foreach p {weight bias} {lappend tensors $l.${att}_layer_norm.$p 16}
        }
        foreach fc {fc1 fc2} {lappend tensors $l.$fc.weight {16 16} $l.$fc.bias 16}
        foreach p {weight bias} {
            lappend tensors $l.final_layer_norm.$p 16 $side.layer_norm.$p 16
        }
    }
    lappend tensors encoder.conv1.weight {16 8 3} encoder.conv1.bias 16 \
        encoder.conv2.weight {16 16 3} encoder.conv2.bias 16 \
        decoder.embed_tokens.weight {16 16}
    set at 0
    set head {}
    foreach {name shape} $tensors {
        set end [expr {$at + 4 * [tcl::mathop::* {*}$shape]}]
        lappend head "\"model.$name\":{\"dtype\":\"F32\",\"shape\":\[[join $shape ,]\],\"data_offsets\":\[$at,$end\]}"
        set at $end
    }
    set head "{[join $head ,]}"
    set f [open [file join $dir model.safetensors] wb]
    puts -nonewline $f [binary format w [string length $head]]$head[string repeat \0 $at]
    close $f
    set f [open [file join $dir config.json] w]
    puts $f {{"model_type":"whisper","d_model":16,"encoder_layers":1,"decoder_layers":1,"encoder_attention_heads":1,"decoder_attention_heads":1,"encoder_ffn_dim":16,"decoder_ffn_dim":16,"num_mel_bins":8,"vocab_size":16,"max_source_positions":1500,"max_target_positions":8,"eos_token_id":1}}
    close $f
    set f [open [file join $dir tokenizer.json] w]
    puts $f {{"model":{"vocab":{"a":0,"b":2,"ab":3},"merges":["a b"]},"added_tokens":[{"id":1,"content":"<|endoftext|>","special":true},{"id":4,"content":"<|startoftranscript|>","special":true},{"id":5,"content":"<|en|>","special":true},{"id":6,"content":"<|translate|>","special":true},{"id":7,"content":"<|transcribe|>","special":true}]}}
    close $f
    return $dir
}

# The window frees the speech model and its open stream when it closes.
# A Debug build writes each leak on stderr at the exit.
test stt-model-freed-at-exit {
    set dir [gk::test::tinyModel]
    set script [file join $dir close.tcl]
    set f [open $script w]
    puts $f [string map [list @DIR@ [list $dir]] {
        namespace eval gk::voice::stt::speech {
            package require ztcl::speech
            variable handle [uplevel #0 [list ztcl::speech load @DIR@ -weights int8]]
            variable listener [uplevel #0 [list $handle stream -rate 16000]]
            puts "loaded [llength [info commands ::$handle]]"
        }
        after 50 {destroy .}
    }]
    close $f
    exec $::gk::exe --script $script 2>@1
} {loaded 1}
