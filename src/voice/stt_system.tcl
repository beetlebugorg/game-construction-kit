# The second STT backend: the recognizer of the system, on the device
# (macOS: the Speech framework with `requiresOnDeviceRecognition`;
# Windows: Windows.Media.SpeechRecognition). Neither ztk nor ztcl has a
# binding yet, so this slot says so; docs/voice.md has the plan.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::voice::stt::system {}

proc gk::voice::stt::system::available {} {
    return "not in this build yet"
}
