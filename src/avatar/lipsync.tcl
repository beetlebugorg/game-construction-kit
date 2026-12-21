# Lip sync: the mouth shape of Bit for each moment of the sound that it
# says (docs/avatars.md).
#
# With no phoneme timing from the voice backend, the mouth follows the
# loudness: `envelope` reads a WAV file (16-bit PCM) and gives the level
# of each step of 1/FPS s, from 0 to 1 (the mean of the absolute values
# of the samples, over the loudest step). `shape` maps a level to a
# shape: rest under 0.08, E under 0.3, A under 0.6, else open. A pack
# with fewer shapes uses the nearest one (gk::avatar::mouth).
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::lipsync {
    variable steps {0.08 rest 0.3 E 0.6 A}
}

# The fields of a WAV file: a dict of rate, channels, bits, and data
# (the bytes of the samples). An error for a file that is not PCM.
proc gk::lipsync::wav {bytes} {
    if {[string range $bytes 0 3] ne "RIFF" || [string range $bytes 8 11] ne "WAVE"} {
        error "not a WAV file"
    }
    set at 12
    set fmt {}
    while {$at + 8 <= [string length $bytes]} {
        set id [string range $bytes $at [expr {$at + 3}]]
        binary scan $bytes @[expr {$at + 4}]iu size
        set body [string range $bytes [expr {$at + 8}] [expr {$at + 7 + $size}]]
        if {$id eq "fmt "} {
            binary scan $body susuiuiusus format channels rate - - bits
            # WAVE_FORMAT_EXTENSIBLE (0xFFFE) keeps the format in the
            # sub-format GUID: its first 2 bytes, after the 24 bytes of
            # the cbSize, validBits, channelMask fields and the 16 base bytes.
            if {[expr {$format & 0xFFFF}] == 0xFFFE && [string length $body] >= 26} {
                binary scan $body @24su format
            }
            set fmt [dict create format $format channels $channels rate $rate bits $bits]
        } elseif {$id eq "data"} {
            if {![dict size $fmt]} {error "a WAV file with no format"}
            if {[dict get $fmt format] != 1 || [dict get $fmt bits] != 16} {error "not a WAV file of 16-bit PCM"}
            return [dict replace $fmt data $body]
        }
        set at [expr {$at + 8 + $size + ($size & 1)}]
    }
    error "a WAV file with no data"
}

# The levels of the WAV BYTES, one for each step of 1/FPS s.
proc gk::lipsync::envelope {bytes {fps 60}} {
    set w [wav $bytes]
    set levels [gamekit::sound levels [dict get $w data] [dict get $w channels] [dict get $w rate] $fps]
    set top [tcl::mathfunc::max 1.0 {*}$levels]
    return [lmap v $levels {expr {$v / $top}}]
}

# The mouth shape for a LEVEL from 0 to 1.
proc gk::lipsync::shape {level} {
    variable steps
    foreach {below name} $steps {
        if {$level < $below} {return $name}
    }
    return open
}
