# Tests of the sound model: the parser and the synthesis in Zig
# (gamekit::sound), the files, and the clicks of the sound editor.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

test sound-value-defaults {
    # A file with no key reads the default that the synth uses.
    list [gk::sound::value {chip sid} release] [gk::sound::value {chip sid} gate_ms] \
        [gk::sound::value {chip apu} constant] [gk::sound::value {chip apu} envelope]
} {0 200 0 6}

test sound-check-good {
    gk::sound::check [gk::sound::load sounds/jump.sound]
} {}

test sound-check-bad-key {
    gk::sound::check {chip sid wave pulse colour 3}
} {{unknown key "colour"}}

test sound-check-range {
    gk::sound::check {chip sid attack 16}
} {{attack must be 0 to 15: "16"}}

test sound-check-chip {
    gk::sound::check {chip ay}
} {{chip must be sid or apu: "ay"}}

test sound-wav {
    set wav [gamekit::sound render {chip sid wave saw gate_ms 50 release 0} 8000]
    binary scan $wav a4ia4 riff size wave
    list $riff $wave [expr {[string length $wav] - 8 == $size}]
} {RIFF WAVE 1}

test sound-duration {
    gamekit::sound duration {chip apu duration_ms 250}
} 250.0

test sound-plot-lengths {
    set d [gk::sound::load sounds/zap.sound]
    lmap k {cycle envelope pitch filter output} {llength [gamekit::sound plot $d $k 50]}
} {50 50 50 50 50}

test sound-pitch-sweep {
    set p [gamekit::sound plot {chip sid freq 1000 freq_end 250 sweep_ms 100 gate_ms 100} pitch 10]
    list [expr {round([lindex $p 0])}] [expr {[lindex $p end] < 300}]
} {1000 1}

test sound-apu-quantized {
    # The APU plays the frequency of the nearest timer value.
    expr {round([lindex [gamekit::sound plot {chip apu channel pulse1 freq 440} pitch 4] 0])}
} 440

test sound-render-deterministic {
    set d [gk::sound::load sounds/boom.sound]
    expr {[gamekit::sound render $d 11025] eq [gamekit::sound render $d 11025]}
} 1

test sounded-envelope-click {
    gk::app::show sound
    gk::sounded::open sounds/jump.sound
    update
    lassign [lsearch -inline -index 0 [gk::sounded::layout] envelope] name x0 y0 x1 y1
    # The start of the envelope is the attack.
    gk::sounded::plotClick [expr {$x0 + 7}] [expr {($y0 + $y1) / 2}]
    set s [gk::sel::get]
    list [dict get $s plot] [dict get $s phase] [dict get $s param]
} {envelope attack attack}

test sounded-param-select {
    gk::sounded::selectParam cutoff
    gk::sel::describe [gk::sel::get]
} {sounds/jump.sound: parameters plot, parameter cutoff = 1024 (the filter cutoff, about 30 Hz to 12 kHz, range 0 to 2047)}

test sounded-set-param {
    gk::sounded::open sounds/jump.sound
    set ::gk::sounded::vals(decay) 3
    gk::sounded::setParam decay
    dict get [gk::sound::load sounds/jump.sound] decay
} 3

test sounded-set-param-bad {
    set ::gk::sounded::vals(decay) 99
    gk::sounded::setParam decay
    list [dict get [gk::sound::load sounds/jump.sound] decay] $::gk::sounded::problems
} {3 {{decay must be 0 to 15: "99"}}}

test sounded-ask {
    set ::gk::sounded::ask "a softer jump"
    gk::sounded::askAgent
    # The request goes to Bit: the log of the turns has it.
    string match "*Sound editor, sounds/jump.sound: a softer jump*" [join $gk::drawer::lines]
} 1

# The pulse width shows only with the pulse wave.
test sound-applies-pulse {
    set d {chip sid wave saw freq 440}
    list [gk::sound::applies $d pw] [gk::sound::applies [dict replace $d wave pulse] pw] \
        [gk::sound::applies [dict replace $d wave pulse] pw_end] \
        [gk::sound::applies [dict replace $d wave pulse sweep_ms 100] pw_end]
} {0 1 0 1}

# The noise values show only on the noise channel.
test sound-applies-apu {
    set d {chip apu channel pulse1 freq 440}
    list [gk::sound::applies $d noise_period] [gk::sound::applies $d duty] \
        [gk::sound::applies [dict replace $d channel noise] noise_period] \
        [gk::sound::applies [dict replace $d channel triangle] volume] \
        [gk::sound::applies $d freq] [gk::sound::applies [dict replace $d channel noise] freq]
} {0 1 1 0 1 0}

# pw_end -1 shows as an empty box.
test sound-pw-end-shown {
    list [gk::sound::shown pw_end -1] [gk::sound::shown pw_end 3000] [gk::sound::shown pw -1]
} {{} 3000 -1}

# The list shows plain names; the file keeps the raw keys.
test sounded-param-label {
    list [gk::sounded::paramLabel cutoff sid] [gk::sounded::paramLabel freq apu] [gk::sounded::paramLabel wave sid] [gk::sounded::paramLabel pw_end sid]
} {Muffle Pitch {Sound shape} {Width end}}

# The example in the empty box is not a request.
test sounded-hint {
    set ::gk::sounded::ask ""
    gk::sounded::hintShow
    set shown [expr {$::gk::sounded::ask eq $::gk::sounded::hint}]
    gk::sounded::hintClear
    list $shown $::gk::sounded::ask
} {1 {}}

# The status line says what a change of the selected parameter does.
test sounded-selected-text {
    set ::gk::sounded::d {chip sid}
    set text [gk::sounded::selectedText {editor sound file x chip sid plot parameters param cutoff value 800}]
    set ::gk::sounded::d {}
    set text
} {Muffle: 800. Lower = more muffled, higher = more buzzy.}

# A sound file that is deleted or broken leaves the editor empty, so a
# parameter edit cannot write the file back.
test sounded-deleted-file {
    gk::sound::save sounds/gone.sound [gk::sound::new sid]
    gk::sounded::open sounds/gone.sound
    file delete [gk::files::abs sounds/gone.sound]
    gk::sounded::reload sounds/gone.sound
    set ::gk::sounded::vals(decay) 3
    gk::sounded::setParam decay
    list $gk::sounded::path [file exists [gk::files::abs sounds/gone.sound]]
} {{} 0}

test sounded-broken-file {
    gk::files::write sounds/broken.sound "chip sid \{attack"
    gk::sounded::open sounds/broken.sound
    set r [list $gk::sounded::path [llength $gk::sounded::problems] [string match "*not a sound file*" [lindex $gk::sounded::problems 0]]]
    file delete [gk::files::abs sounds/broken.sound]
    set r
} {{} 1 1}

# A value out of range shows the problem on the plots, and the file value
# again clears it.
test sounded-range-plot-problem {
    gk::sounded::open sounds/jump.sound
    set c $gk::sounded::w.main.body.plots
    set ::gk::sounded::vals(gate_ms) 99999
    gk::sounded::setParam gate_ms
    set shown [string match "*The sound has a problem*" [$c itemcget [lindex [$c find all] 0] -text]]
    set ::gk::sounded::vals(gate_ms) [gk::sound::value [gk::sound::load sounds/jump.sound] gate_ms]
    gk::sounded::setParam gate_ms
    list $shown $gk::sounded::problems
} {1 {}}

# The info line of a plot click gives the level and the frequency at the
# point.
test sound-describe-level-hz {
    list [gk::sound::describe {plot envelope phase attack time_ms 1 level 0.75 param attack value 0}] \
        [gk::sound::describe {plot pitch time_ms 41 hz 435.3 param freq value 300}] \
        [gk::sound::describe {plot filter hz 632 param cutoff value 1024}]
} {{envelope plot, attack phase at 1 ms, level 75%, parameter attack = 0} {pitch plot at 41 ms, 435.3 Hz, parameter freq = 300} {filter plot at 632 Hz, parameter cutoff = 1024}}

# A click on the pitch of the noise channel points at the noise period.
test sounded-noise-pitch-click {
    gk::sound::save sounds/hiss.sound {chip apu name hiss channel noise noise_period 5 duration_ms 300}
    gk::sounded::open sounds/hiss.sound
    update
    lassign [lsearch -inline -index 0 [gk::sounded::layout] pitch] name x0 y0 x1 y1
    set s [gk::sounded::plotClick [expr {$x0 + 7}] [expr {($y0 + $y1) / 2}]]
    file delete [gk::files::abs sounds/hiss.sound]
    list [dict get $s param] [dict get $s value]
} {noise_period 5}
