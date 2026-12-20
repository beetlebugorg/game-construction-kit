# The third TTS backend: a voice service on the network. It is off by
# default, and only a grown-up turns it on (setting `cloud`). No service
# is wired yet: the slot keeps its place in the order.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::voice::tts::cloud {}

proc gk::voice::tts::cloud::available {} {
    return "no cloud service yet"
}
