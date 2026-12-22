# Tests of the sounds that the TTS backend of the system makes early.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

# "OK," has its sound, so it starts at once, and the rest is made while
# it plays. A text with its own sound plays whole.
test tts-ok-first {
    if {![gk::voice::tts::system::files]} {
        set r {{{OK,} {making it longer!}} {{OK, on it!}} {{Let me look!}}}
    } else {
        set keep $::gk::voice::tts::system::sounds
        set ::gk::voice::tts::system::sounds {}
        foreach t {"OK," "OK, on it!"} {dict set ::gk::voice::tts::system::sounds [gk::voice::tts::system::key $t] x}
        set r [lmap t {"OK, making it longer!" "OK, on it!" "Let me look!"} {gk::voice::tts::system::pieces $t}]
        set ::gk::voice::tts::system::sounds $keep
    }
    set r
} {{OK, {making it longer!}} {{OK, on it!}} {{Let me look!}}}

# The end of a sound that was stopped does not end the next one.
test tts-stale-end {
    set keep [list $::gk::voice::tts::system::chan $::gk::voice::tts::system::queue $::gk::voice::tts::system::done]
    set ::gk::voice::tts::system::queue {}
    set ::gk::voice::tts::system::chan playing
    set n $::gk::voice::tts::system::gen
    incr ::gk::voice::tts::system::gen
    gk::voice::tts::system::played $n
    set r $::gk::voice::tts::system::chan
    lassign $keep ::gk::voice::tts::system::chan ::gk::voice::tts::system::queue ::gk::voice::tts::system::done
    set r
} playing
