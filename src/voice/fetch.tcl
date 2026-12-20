# The script of `gamekit --fetch-speech MODEL`: downloads the files of a
# model of ztcl::speech into its cache, and writes a line
# `progress FILE DONE TOTAL` for each step, then `done`. The window
# reads the lines (src/voice/stt_speech.tcl).
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

package require ztcl::speech
ztcl::speech fetch $::gk::model -progress {apply {d {
    puts [list progress [dict get $d file] [dict get $d done] [dict get $d total]]
    flush stdout
}}}
puts done
