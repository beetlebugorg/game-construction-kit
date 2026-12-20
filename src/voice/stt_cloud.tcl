# The third STT backend: a speech service on the network. It is off by
# default, and only a grown-up turns it on (setting `cloud`). No service
# is wired yet: the slot keeps its place in the order.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::voice::stt::cloud {}

proc gk::voice::stt::cloud::available {} {
    return "no cloud service yet"
}
