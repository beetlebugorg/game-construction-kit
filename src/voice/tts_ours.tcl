# The first TTS backend: a local voice model of ztcl, as ztcl::speech is
# for STT. ztcl has none yet (a local TTS model is proposed for ztcl), so
# this slot says so and the order goes on to the voices of the system.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::voice::tts::ours {}

proc gk::voice::tts::ours::available {} {
    if {![catch {package require ztcl::voice}]} {return "ztcl::voice is not wired yet"}
    return "no local voice model in ztcl yet"
}
