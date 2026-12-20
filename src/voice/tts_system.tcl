# The second TTS backend: the voices of the system, through a program of
# the system, not a linked library. macOS: `say` (the voices of the
# system speech synthesizer, the same as AVSpeechSynthesizer). Windows:
# PowerShell with System.Speech (SAPI). Linux: `espeak-ng` when it is on
# the PATH.
#
# Each `say` starts the program at once with the text as one argument
# (no shell) and waits for its end on the event loop, so the window does
# not wait. A text that comes while one speaks waits in a queue.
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

proc gk::voice::tts::system::argv {text} {
    set p [program]
    switch -glob -- [file tail $p] {
        say {return [::list $p -r 190 -- $text]}
        powershell* {
            set q [string map {' ''} $text]
            return [::list $p -NoProfile -Command "Add-Type -AssemblyName System.Speech; (New-Object System.Speech.Synthesis.SpeechSynthesizer).Speak('$q')"]
        }
        default {return [::list $p -s 165 -- $text]}
    }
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
    if {![llength $queue]} return
    lassign $queue text done
    set queue [lrange $queue 2 end]
    set started [clock milliseconds]
    if {[catch {open |[concat [argv $text] [::list 2>@1]] r} chan]} {
        gk::log "voice: $chan"
        set chan ""
        finish
        return
    }
    fconfigure $chan -blocking 0
    fileevent $chan readable gk::voice::tts::system::readable
}

proc gk::voice::tts::system::readable {} {
    variable chan
    ::read $chan
    if {![eof $chan]} return
    catch {::close $chan}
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
    if {$chan eq ""} return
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
