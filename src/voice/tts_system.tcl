# The second TTS backend: the voices of the system, through a program of
# the system, not a linked library. macOS: `say` (the voices of the
# system speech synthesizer, the same as AVSpeechSynthesizer). Windows:
# PowerShell with System.Speech (SAPI). Linux: `espeak-ng` when it is on
# the PATH.
#
# With ztcl::audio, the program writes a WAV file (`argvFile`) and gamekit
# plays it, with the mouth of Bit on the levels of the sound (lip sync,
# src/avatar/lipsync.tcl); else the program speaks itself. The program
# gets the text as one argument (no shell), and gamekit waits for its end
# on the event loop, so the window does not wait.
#
# The program needs about a second to start, also for one word. So the
# sound of a text is made early (`prepare`), and kept in memory by its
# text and its voice (`sounds`):
#   - each text of the queue is made while the text before it plays;
#   - the first words of Bit are made while the child still talks;
#   - the words that Bit says often (`common`) are made when nothing else
#     is (`warm`), and "OK," alone too. A text "OK, making it longer!"
#     plays "OK," at once, and the rest is made meanwhile.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::voice::tts::system {
    variable chan ""
    variable queue {}
    variable done ""
    # The program of each system, found once.
    variable prog ""
    # The time of the start of the last program, for the tests.
    variable started 0
    # The sounds: a dict of KEY and the bytes of a WAV file, the newest
    # last. The programs that make one: a dict of channel and {KEY FILE}.
    # `todo` has the texts of `warm` that wait, and `failed` the keys
    # that gave no sound.
    variable sounds {}
    variable making {}
    variable todo {}
    variable failed {}
    variable serial 0
    variable common {
        "OK," "OK, let me try!" "OK, on it!" "Let me look!" "OK, I put it back." "OK, I stopped."
        "OK, let's play!" "I didn't hear that. Tell me again?" "Got it. I will do that next."
        "Oops, that did not work. Try again?" "There is nothing to undo."
        "Here are the sprites!" "Here are the levels!" "Here are the sounds!" "Here is the music!" "Here is the game!"
    }
    variable lip {}
    variable liptimer ""
    # The number of the sound that plays: the end of an older one, which
    # comes after a stop, does nothing.
    variable gen 0
}

proc gk::voice::tts::system::program {} {
    variable prog
    if {$prog ne ""} {return $prog}
    switch $::gk::os {
        macos {set names {say}}
        windows {set names {powershell.exe}}
        default {set names {espeak-ng espeak}}
    }
    foreach n $names {
        set p [auto_execok $n]
        if {$p ne ""} {return [set prog [lindex $p 0]]}
    }
    return ""
}

proc gk::voice::tts::system::available {} {
    if {[program] eq ""} {
        if {$::gk::os eq "linux"} {return "install espeak-ng for a voice"}
        return "no voice program"
    }
    return ""
}

# The options of the program for the voice of Bit (gk::voice::bit): the
# voice, the rate, and the pitch. Windows: the voice and the rate only.
proc gk::voice::tts::system::options {kind} {
    set v [gk::voice::bit::get]
    lassign [gk::voice::bit::shaped $v] pitch speed
    set base [dict get $v base]
    set out {}
    switch $kind {
        say {
            if {$base ne ""} {lappend out -v $base}
            lappend out -r [expr {int(190 * $speed)}]
        }
        espeak {
            if {$base ne ""} {lappend out -v $base}
            lappend out -s [expr {int(165 * $speed)}] -p [expr {max(0, min(99, int(50 + 4 * $pitch)))}]
        }
        sapi {
            set q [psquote $base]
            if {$base ne ""} {append out "\$s.SelectVoice('$q'); "}
            append out "\$s.Rate = [expr {max(-10, min(10, int(round(($speed - 1) * 10))))}]; "
        }
    }
    return $out
}

# The text for `say` with the pitch of the voice of Bit: the embedded
# command [[pbas +N]] of the speech synthesizer of macOS.
proc gk::voice::tts::system::pitched {text} {
    lassign [gk::voice::bit::shaped [gk::voice::bit::get]] pitch
    if {$pitch == 0} {return $text}
    return "\[\[pbas [format %+.0f $pitch]\]\] $text"
}

# TEXT for a single-quoted string of PowerShell. PowerShell ends such a
# string at each single-quote character: U+0027, and the typographic
# quotes U+2018, U+2019, U+201A, and U+201B. Each one is doubled, which
# PowerShell reads as that character.
proc gk::voice::tts::system::psquote {text} {
    string map [list ' '' \u2018 \u2018\u2018 \u2019 \u2019\u2019 \u201a \u201a\u201a \u201b \u201b\u201b] $text
}

proc gk::voice::tts::system::argv {text} {
    set p [program]
    switch -glob -- [file tail $p] {
        say {return [::list $p {*}[options say] -- [pitched $text]]}
        powershell* {
            set q [psquote $text]
            return [::list $p -NoProfile -Command "Add-Type -AssemblyName System.Speech; \$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; [options sapi]\$s.Speak('$q')"]
        }
        default {return [::list $p {*}[options espeak] -- $text]}
    }
}

# The command that writes TEXT as a WAV file of 16-bit PCM at PATH, or
# "" when the program cannot. With it, gamekit plays the file itself
# (ztcl::audio), so the mouth of Bit follows the loudness (lip sync) and
# the character of the voice changes the samples.
proc gk::voice::tts::system::argvFile {text path} {
    set p [program]
    switch -glob -- [file tail $p] {
        say {return [::list $p {*}[options say] -o $path --file-format=WAVE --data-format=LEI16@22050 -- [pitched $text]]}
        powershell* {
            set q [psquote $text]
            set f [psquote [file nativename $path]]
            return [::list $p -NoProfile -Command "Add-Type -AssemblyName System.Speech; \$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; [options sapi]\$s.SetOutputToWaveFile('$f'); \$s.Speak('$q'); \$s.Dispose()"]
        }
        espeak* {return [::list $p {*}[options espeak] -w $path -- $text]}
    }
    return ""
}

# The key of the sound of TEXT: the text and the options of the voice.
proc gk::voice::tts::system::key {text} {
    return [argvFile $text ""]
}

# Whether gamekit plays the sounds itself.
proc gk::voice::tts::system::files {} {
    expr {[llength [info commands ::ztcl::audio]] && [llength [argvFile x ""]]}
}

proc gk::voice::tts::system::ready {text} {
    variable sounds
    return [dict exists $sounds [key $text]]
}

# TEXT as the texts that are said one after the other: "OK," alone and
# the rest, when "OK," has its sound and TEXT has none.
proc gk::voice::tts::system::pieces {text} {
    if {[files] && [regexp {^OK, (\S.*)$} $text -> rest] && ![ready $text] && [ready "OK,"]} {
        return [::list "OK," $rest]
    }
    return [::list $text]
}

# Starts to make the sound of TEXT, for a `say` that comes soon.
proc gk::voice::tts::system::prepare {text} {
    if {![files]} return
    foreach p [pieces $text] {make $p}
}

# Makes the sounds of `common` that the voice of now does not have, one
# at a time.
proc gk::voice::tts::system::warm {} {
    variable common
    variable todo
    if {![files]} return
    set todo [lmap t $common {expr {[ready $t] ? [continue] : $t}}]
    warmNext
}

proc gk::voice::tts::system::warmNext {} {
    variable todo
    variable making
    if {[dict size $making] || ![llength $todo]} return
    set todo [lassign $todo t]
    make $t
}

# Starts the program for the sound of TEXT, unless it has one or is on
# its way.
proc gk::voice::tts::system::make {text} {
    variable making
    variable serial
    variable failed
    set k [key $text]
    if {[ready $text]} return
    dict for {ch m} $making {if {[lindex $m 0] eq $k} return}
    set wav [file join [file dirname [gk::files::abs .gamekit/x]] say-[incr serial].wav]
    file mkdir [file dirname $wav]
    file delete -force $wav
    if {[catch {open |[concat [argvFile $text $wav] [::list 2>@1]] r} ch]} {
        gk::log "voice: $ch"
        dict set failed $k 1
        return
    }
    dict set making $ch [::list $k $wav]
    fconfigure $ch -blocking 0
    fileevent $ch readable [::list gk::voice::tts::system::made $ch]
}

# The output of a program that makes a sound; at its end the sound goes
# in `sounds`, which keeps the last 48.
proc gk::voice::tts::system::made {ch} {
    variable making
    variable sounds
    variable failed
    ::read $ch
    if {![eof $ch]} return
    if {![dict exists $making $ch]} {
        catch {::close $ch}
        return
    }
    lassign [dict get $making $ch] k wav
    dict unset making $ch
    # A close of a channel that does not block gives no exit status.
    fconfigure $ch -blocking 1
    set bad [catch {::close $ch}]
    if {!$bad} {
        set bad [catch {
            set f [open $wav rb]
            set bytes [::read $f]
            ::close $f
            if {[string length $bytes] < 100} {error "an empty sound"}
        }]
    }
    catch {file delete -force $wav}
    if {$bad} {
        dict set failed $k 1
    } else {
        dict unset failed $k
        dict set sounds $k $bytes
        while {[dict size $sounds] > 48} {dict unset sounds [lindex [dict keys $sounds] 0]}
    }
    next
    warmNext
}

proc gk::voice::tts::system::say {text command} {
    variable queue
    set all [pieces $text]
    foreach p [lrange $all 0 end-1] {lappend queue $p ""}
    lappend queue [lindex $all end] $command
    next
}

proc gk::voice::tts::system::speaking {} {
    variable chan
    variable queue
    expr {$chan ne "" || [llength $queue]}
}

proc gk::voice::tts::system::next {} {
    variable chan
    variable queue
    variable done
    variable started
    variable sounds
    variable failed
    if {![llength $queue]} return
    set own [files]
    # The sounds of the first texts of the queue are made side by side.
    if {$own} {
        foreach {text -} [lrange $queue 0 5] {
            if {![dict exists $failed [key $text]]} {make $text}
        }
    }
    # One text at a time: a text that is said keeps its done command
    # until finish.
    if {$chan ne ""} return
    set text [lindex $queue 0]
    if {$own} {
        set k [key $text]
        if {[dict exists $sounds $k]} {
            set done [lindex $queue 1]
            set queue [lrange $queue 2 end]
            set started [clock milliseconds]
            # A sound that is used again is the newest one.
            set bytes [dict get $sounds $k]
            dict unset sounds $k
            dict set sounds $k $bytes
            if {[catch {play $bytes} err]} {
                gk::log "voice: $err"
                set chan ""
                finish
            }
            return
        }
        # Not made yet: `made` comes back here.
        if {![dict exists $failed $k]} return
        # The program gave no sound: go on with the next text, and try
        # again the next time.
        dict unset failed $k
        set done [lindex $queue 1]
        set queue [lrange $queue 2 end]
        finish
        return
    }
    set done [lindex $queue 1]
    set queue [lrange $queue 2 end]
    set started [clock milliseconds]
    if {[catch {open |[concat [argv $text] [::list 2>@1]] r} chan]} {
        gk::log "voice: $chan"
        set chan ""
        finish
        return
    }
    fconfigure $chan -blocking 0
    fileevent $chan readable [::list gk::voice::tts::system::readable $chan]
}

# The output of a program that speaks itself, on channel CH. A call for a
# channel that closed (an event that was on its way) does nothing.
proc gk::voice::tts::system::readable {ch} {
    variable chan
    if {$ch ne $chan} return
    ::read $chan
    if {![eof $chan]} return
    catch {::close $chan}
    set chan ""
    finish
}

# Plays the BYTES of a WAV file with ztcl::audio, with the mouth of Bit
# on the levels of the sound (gk::lipsync), and finishes at its end.
proc gk::voice::tts::system::play {bytes} {
    variable chan
    variable gen
    variable lip
    catch {set bytes [gk::voice::bit::effect $bytes [gk::voice::bit::get]]}
    set levels [gk::lipsync::envelope $bytes 20]
    set chan playing
    incr gen
    if {$::gk::headless} {
        # No sound from a headless app (the tests): the mouth moves for
        # the time of the words.
        after [expr {50 * max(1, [llength $levels])}] [::list gk::voice::tts::system::played $gen]
    } else {
        ztcl::audio play -data $bytes -command [::list gk::voice::tts::system::played $gen]
    }
    set lip [list [clock milliseconds] $levels]
    lipStep
}

proc gk::voice::tts::system::lipStep {} {
    variable lip
    variable liptimer
    lassign $lip t0 levels
    set i [expr {([clock milliseconds] - $t0) / 50}]
    if {$i >= [llength $levels]} {
        gk::bit::mouth rest
        return
    }
    gk::bit::mouth [gk::lipsync::shape [lindex $levels $i]]
    set liptimer [after 50 gk::voice::tts::system::lipStep]
}

proc gk::voice::tts::system::played {n args} {
    variable gen
    if {$n != $gen} return
    variable chan
    variable liptimer
    after cancel $liptimer
    catch {gk::bit::mouth rest}
    set chan ""
    finish
}

proc gk::voice::tts::system::finish {} {
    variable done
    set c $done
    set done ""
    if {$c ne ""} {uplevel #0 $c}
    after idle gk::voice::tts::system::next
}

proc gk::voice::tts::system::stop {} {
    variable chan
    variable queue {}
    variable done ""
    variable liptimer
    # A program that makes a sound goes on: the sound stays for later.
    if {$chan eq ""} return
    if {$chan eq "playing"} {
        variable gen
        incr gen
        catch {ztcl::audio stop}
        after cancel $liptimer
        catch {gk::bit::mouth rest}
        set chan ""
        return
    }
    set pids [pid $chan]
    foreach p $pids {
        if {$::gk::os eq "windows"} {
            catch {exec taskkill /F /PID $p}
        } else {
            catch {exec kill $p}
        }
    }
    catch {::close $chan}
    set chan ""
}
