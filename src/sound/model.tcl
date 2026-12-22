# The model of the sounds, with no UI.
#
# A sound file (`sounds/NAME.sound`) is a flat dict: `chip` (sid or
# apu), `name`, `description` (the words of the person that asked for
# the sound), and the parameters of the chip. The synthesis and the
# checks are in Zig (`gamekit::sound`, src/sound/). This file reads and
# writes the files, and lists the parameters of each chip for the
# editor: the name, the kind, the range, and a short text.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::sound {
    # name kind range text
    variable sid_params {
        wave choice {triangle saw pulse noise} "the waveform of the oscillator"
        freq number {1 3995} "the start frequency in Hz"
        freq_end number {0 3995} "the end frequency of the pitch sweep in Hz, 0 for none"
        sweep_ms number {0 10000} "the time of the pitch and pulse sweeps in ms"
        pw number {0 4095} "the pulse width, 2048 is a square wave"
        pw_end number {-1 4095} "the pulse width at the end of the sweep; leave it out (or -1) for no sweep"
        attack int {0 15} "the attack, 2 ms to 8 s"
        decay int {0 15} "the decay, 6 ms to 24 s"
        sustain int {0 15} "the sustain level"
        release int {0 15} "the release, 6 ms to 24 s"
        gate_ms number {0 10000} "the time from the gate on to the release in ms"
        filter choice {none low band high} "the filter mode"
        cutoff number {0 2047} "the filter cutoff, about 30 Hz to 12 kHz"
        resonance int {0 15} "the filter resonance"
        volume int {0 15} "the master volume"
        vibrato_hz number {0 50} "the vibrato rate in Hz"
        vibrato_cents number {0 1200} "the vibrato depth in cents"
    }
    variable apu_params {
        channel choice {pulse1 pulse2 triangle noise} "the channel of the APU"
        duty int {0 3} "the pulse duty: 12.5, 25, 50, or 75%"
        freq number {1 12000} "the frequency in Hz, rounded to the timer of the chip"
        noise_period int {0 15} "the noise period, 0 is the highest"
        noise_short bool {0 1} "the short (metallic) mode of the noise"
        volume int {0 15} "the volume, or the start of the decay"
        constant bool {0 1} "1: a constant volume; 0: the envelope decays"
        envelope int {0 15} "the decay period in quarter frames, minus 1"
        loop bool {0 1} "the decay starts again at 0"
        sweep bool {0 1} "the sweep of the pulse timer is on"
        sweep_period int {0 7} "the sweep period in half frames, minus 1"
        sweep_negate bool {0 1} "the sweep lowers the timer: the pitch goes up"
        sweep_shift int {0 7} "the sweep step: the timer shifted right by this"
        length_ms number {0 10000} "the time of the length counter in ms, 0 for the whole sound"
        duration_ms number {1 10000} "the length of the sound in ms"
    }
    variable text_keys {chip name description notes}
}

proc gk::sound::params {chip} {
    variable sid_params
    variable apu_params
    return [expr {$chip eq "apu" ? $apu_params : $sid_params}]
}

proc gk::sound::new {chip} {
    if {$chip eq "apu"} {
        return {chip apu name Untitled description {} channel pulse1 duty 2 freq 440 volume 15 constant 0 envelope 6 duration_ms 400}
    }
    return {chip sid name Untitled description {} wave pulse freq 440 pw 2048 attack 0 decay 9 sustain 0 release 6 gate_ms 120}
}

proc gk::sound::load {rel} {
    set d [gk::files::readDict $rel]
    if {![dict exists $d chip]} {dict set d chip sid}
    return $d
}

proc gk::sound::text {d} {
    set out {}
    foreach k {chip name description notes} {
        if {[dict exists $d $k]} {append out "[list $k] [list [dict get $d $k]]\n"}
    }
    dict for {k v} $d {
        if {$k ni {chip name description notes}} {append out "[list $k] [list $v]\n"}
    }
    return $out
}

proc gk::sound::save {rel d} {
    gk::files::write $rel [text $d]
}

# The problems of a sound: the error of the Zig parser, or none.
proc gk::sound::check {d} {
    if {[catch {gamekit::sound check $d} msg]} {return [list $msg]}
    return {}
}

# The value of a parameter: the file, else the default of the chip.
proc gk::sound::value {d key} {
    if {[dict exists $d $key]} {return [dict get $d $key]}
    set defaults {freq 440 freq_end 0 sweep_ms 0 pw 2048 pw_end -1 attack 0 decay 9 sustain 0 release 0 gate_ms 200
        filter none cutoff 1024 resonance 0 volume 15 vibrato_hz 0 vibrato_cents 0 wave pulse
        duty 2 noise_period 8 noise_short 0 constant 1 envelope 4 loop 0 sweep 0 sweep_period 0
        sweep_negate 0 sweep_shift 0 length_ms 0 duration_ms 400 channel pulse1}
    if {[dict exists $d chip] && [dict get $d chip] eq "apu"} {
        set defaults [dict merge $defaults {constant 0 envelope 6}]
    }
    if {[dict exists $defaults $key]} {return [dict get $defaults $key]}
    return ""
}

# Whether a parameter changes the sound of D: the pulse width only with
# the pulse wave, the filter values only with a filter, the noise values
# only on the noise channel, and the frequency on each channel but the
# noise channel, which plays at its noise period. The editor shows only
# these.
proc gk::sound::applies {d name} {
    set chip [dict get $d chip]
    if {$chip eq "sid"} {
        switch $name {
            pw {return [expr {[value $d wave] eq "pulse"}]}
            pw_end {return [expr {[value $d wave] eq "pulse" && [value $d sweep_ms] > 0}]}
            cutoff - resonance {return [expr {[value $d filter] ne "none"}]}
            vibrato_cents {return [expr {[value $d vibrato_hz] > 0}]}
        }
        return 1
    }
    set ch [value $d channel]
    switch $name {
        duty {return [string match pulse* $ch]}
        noise_period - noise_short {return [expr {$ch eq "noise"}]}
        freq {return [expr {$ch ne "noise"}]}
        sweep {return [string match pulse* $ch]}
        sweep_period - sweep_negate - sweep_shift {return [expr {[string match pulse* $ch] && [value $d sweep]}]}
        volume - constant - loop {return [expr {$ch ne "triangle"}]}
        envelope {return [expr {$ch ne "triangle" && ![value $d constant]}]}
    }
    return 1
}

# The text of a value for the person: -1 of pw_end is "none".
proc gk::sound::shown {name v} {
    if {$name eq "pw_end" && $v < 0} {return ""}
    return $v
}

# The WAV bytes of a sound.
proc gk::sound::wav {d} {
    gamekit::sound render $d
}

# Plays a sound: ztcl::audio when the host has a player, else a player
# program on a WAV file in .gamekit/.
proc gk::sound::play {d} {
    set bytes [wav $d]
    if {[llength [info commands ::ztcl::audio]] && ![catch {ztcl::audio play -data $bytes}]} {
        return ztcl::audio
    }
    gk::files::writeBytes .gamekit/play.wav $bytes
    set file [gk::files::abs .gamekit/play.wav]
    foreach prog {afplay aplay paplay} {
        if {[auto_execok $prog] ne ""} {
            exec $prog $file &
            return $prog
        }
    }
    return ""
}

# A one-line text of a selection of the sound editor.
proc gk::sound::describe {sel} {
    set text "[dict get $sel plot] plot"
    if {[dict exists $sel phase]} {append text ", [dict get $sel phase] phase"}
    if {[dict exists $sel time_ms]} {append text " at [dict get $sel time_ms] ms"}
    if {[dict exists $sel level]} {append text ", level [format %.0f [expr {100.0 * [dict get $sel level]}]]%"}
    if {[dict exists $sel hz]} {append text "[expr {[dict exists $sel time_ms] ? {, } : { at }}][dict get $sel hz] Hz"}
    if {[dict exists $sel param]} {append text ", parameter [dict get $sel param] = [dict get $sel value]"}
    if {[dict exists $sel meaning]} {append text " ([dict get $sel meaning], range [join [dict get $sel range] { to }])"}
    return $text
}
