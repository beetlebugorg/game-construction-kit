# The voice of gamekit: the backends of speech to text (STT) and text to
# speech (TTS), their order, and the settings of the grown-ups' menu.
#
# A backend is a namespace `gk::voice::stt::NAME` or `gk::voice::tts::NAME`
# (one file of src/voice/ each) with these procs:
#
#   available        "" when the backend works now, else a short reason
#                    for the grown-ups' menu.
#   STT: start CMD   starts to listen. CMD runs with two words appended:
#                    `partial TEXT`, `final TEXT` (the end of an
#                    utterance, after a silence or a stop), or `error MSG`.
#        stop        ends the utterance: its final text comes at once.
#   TTS: say TEXT CMD  speaks TEXT, then runs CMD. A call while it speaks
#                    waits in a queue.
#        stop        stops the speech and empties the queue.
#
# `gk::voice::pick KIND` gives the first backend of the order that is
# available, with the backends of the cloud only when the setting
# `cloud` is on. The setting `stt` or `tts` names one backend, or `auto`
# for the order. The settings are a dict in `settings.tcl` of the data
# folder of gamekit, not in the project.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::voice {
    variable order {stt {speech system cloud} tts {ours system cloud}}
    variable cloud {stt cloud tts cloud}
    variable defaults {stt auto tts auto cloud 0 model cohere-transcribe-2.0-nano language en c64roms {} firstrun {} detail simple big 0 slow 0 captions short mute 0 window {} colors {}}
    variable settings {}
    variable file ""
}

proc gk::voice::settingsFile {} {
    variable file
    if {$file eq "" && [llength [info commands ::ztcl::appdata]]} {
        set file [file join [ztcl::appdata gamekit] settings.tcl]
    }
    return $file
}

proc gk::voice::load {} {
    variable defaults
    variable settings $defaults
    set f [settingsFile]
    if {$f eq "" || ![file exists $f]} return
    if {[catch {
        set ch [open $f r]
        set d [::read $ch]
        close $ch
        # A text that is no dict fails here (dict exists would read it as no key).
        dict size $d
        foreach k [dict keys $defaults] {
            if {[dict exists $d $k]} {dict set settings $k [dict get $d $k]}
        }
    } err]} {
        # The next save replaces the file: keep the bad copy, and log why.
        gk::log "voice: the settings are not read: $err"
        catch {file copy -force $f $f.bak}
    }
}

proc gk::voice::setting {key args} {
    variable settings
    if {![llength $settings]} load
    if {[llength $args]} {
        dict set settings $key [lindex $args 0]
        save
    }
    return [dict get $settings $key]
}

proc gk::voice::save {} {
    variable settings
    set f [settingsFile]
    if {$f eq "" || $::gk::headless} return
    file mkdir [file dirname $f]
    # The settings go to a temp file that then replaces the old one, so a
    # failed write keeps the old settings.
    set tmp $f.tmp
    if {[catch {
        set ch [open $tmp w]
        try {
            puts $ch $settings
        } finally {
            close $ch
        }
        file rename -force $tmp $f
    } err]} {
        catch {file delete -force $tmp}
        gk::log "voice: the settings are not saved: $err"
    }
}

# The backends of KIND (stt or tts) in their order, each with its reason
# ("" when it works): a list of name reason pairs.
proc gk::voice::backends {kind} {
    variable order
    set out {}
    foreach name [dict get $order $kind] {
        set ns gk::voice::${kind}::$name
        if {![llength [info commands ${ns}::available]]} {
            lappend out $name "not in this build"
        } else {
            lappend out $name [${ns}::available]
        }
    }
    return $out
}

# The backend of KIND to use now, or "" when none works.
proc gk::voice::pick {kind} {
    variable cloud
    set want [setting $kind]
    foreach {name why} [backends $kind] {
        if {$why ne ""} continue
        if {$name eq [dict get $cloud $kind] && ![setting cloud]} continue
        if {$want ne "auto" && $want ne $name} continue
        return $name
    }
    if {$want ne "auto"} {
        # The chosen backend does not work: fall back to the order.
        foreach {name why} [backends $kind] {
            if {$why eq "" && ($name ne [dict get $cloud $kind] || [setting cloud])} {return $name}
        }
    }
    return ""
}

# Calls PROC of the backend of KIND with ARGS. Gives an error when no
# backend works.
proc gk::voice::call {kind proc args} {
    set name [pick $kind]
    if {$name eq ""} {error "no $kind backend"}
    return [gk::voice::${kind}::${name}::$proc {*}$args]
}
