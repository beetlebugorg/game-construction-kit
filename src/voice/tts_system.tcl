# The second TTS backend: the voices of the system, through a program of
# the system, not a linked library. macOS: `say` (the voices of the
# system speech synthesizer, the same as AVSpeechSynthesizer). Windows:
# PowerShell with System.Speech (SAPI). Linux: `espeak-ng` when it is on
# the PATH.
#
# Each `say` starts the program at once with the text as one argument
# (no shell) and waits for its end on the event loop, so the window does
# not wait. A text that comes while one speaks waits in a queue. With
# ztcl::audio, the program writes a WAV file (`argvFile`) and gamekit
# plays it, with the mouth of Bit on the levels of the sound (lip sync,
# src/avatar/lipsync.tcl); else the program speaks itself.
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
    # The WAV file of the text that is spoken, and the lip sync.
    variable file ""
    variable lip {}
    variable liptimer ""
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

proc gk::voice::tts::system::say {text command} {
    variable chan
    variable queue
    lappend queue $text $command
    if {$chan eq ""} next
}

proc gk::voice::tts::system::speaking {} {
    variable chan
    expr {$chan ne ""}
}

proc gk::voice::tts::system::next {} {
    variable chan
    variable queue
    variable done
    variable started
    # One program at a time: a program that runs keeps its channel and
    # its done command until finish.
    if {$chan ne "" || ![llength $queue]} return
    lassign $queue text done
    set queue [lrange $queue 2 end]
    set started [clock milliseconds]
    variable file ""
    set cmd [argv $text]
    if {[llength [info commands ::ztcl::audio]]} {
        set file [file join [file dirname [gk::files::abs .gamekit/x]] say.wav]
        file mkdir [file dirname $file]
        # A WAV file of an earlier say is not the words of this one.
        file delete -force $file
        set fcmd [argvFile $text $file]
        if {[llength $fcmd]} {set cmd $fcmd} else {set file ""}
    }
    if {[catch {open |[concat $cmd [::list 2>@1]] r} chan]} {
        gk::log "voice: $chan"
        set chan ""
        finish
        return
    }
    fconfigure $chan -blocking 0
    fileevent $chan readable [list gk::voice::tts::system::readable $chan]
}

# The output of the program of the voice on channel CH. A call for a
# channel that closed (an event that was on its way) does nothing.
proc gk::voice::tts::system::readable {ch} {
    variable chan
    variable file
    if {$ch ne $chan} return
    ::read $chan
    if {![eof $chan]} return
    # A program that fails (a closed pipe with an error status) has no
    # words in its file.
    set failed [catch {::close $chan}]
    if {!$failed && $file ne "" && ![catch {play $file}]} return
    set chan ""
    finish
}

# Plays the WAV FILE with ztcl::audio, with the mouth of Bit on the
# levels of the sound (gk::lipsync), and finishes at its end.
proc gk::voice::tts::system::play {file} {
    variable chan
    variable lip
    set f [open $file rb]
    set bytes [::read $f]
    ::close $f
    catch {set bytes [gk::voice::bit::effect $bytes [gk::voice::bit::get]]}
    set levels [gk::lipsync::envelope $bytes 20]
    set chan playing
    if {$::gk::headless} {
        # No sound from a headless app (the tests): the mouth moves for
        # the time of the words.
        after [expr {50 * max(1, [llength $levels])}] gk::voice::tts::system::played
    } else {
        ztcl::audio play -data $bytes -command gk::voice::tts::system::played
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

proc gk::voice::tts::system::played {args} {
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
    if {$chan eq ""} return
    if {$chan eq "playing"} {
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
