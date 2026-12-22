# Tests of the sentences of an answer that the agent still writes.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

# The sentences of the stream of the agent: one when the next starts.
test agent-sentences {
    set old $::gk::agent::listener
    set ::gk::test::seen {}
    set ::gk::agent::listener {apply {{kind text} {lappend ::gk::test::seen $text}}}
    set ::gk::agent::growing ""
    foreach t {"It is 3" ".5 times long" "er now" "! You" " can jump on it." " Try"} {gk::agent::grow $t}
    set ::gk::agent::listener $old
    set ::gk::agent::growing ""
    set ::gk::test::seen
} {{It is 3.5 times longer now!} {You can jump on it.}}

# With the fake program, the first sentence is out before the result.
test agent-sentence-early {
    set old $::gk::agent
    set ::gk::agent [list $::gk::exe --script [file join [file dirname $::gk::test::root] tests fake-agent.tcl]]
    set keep $::gk::agent::listener
    set ::gk::test::seen {}
    set ::gk::agent::listener {apply {{kind text} {lappend ::gk::test::seen $kind [clock milliseconds]}}}
    gk::agent::stop
    # The program is there before the request, and sends nothing.
    gk::agent::warm
    set warm [expr {$::gk::agent::chan ne ""}]
    gk::agent::ask "stream it"
    gk::test::until {"done" in $::gk::test::seen} 8000
    set ms [expr {[dict get $::gk::test::seen done] - [dict get $::gk::test::seen sentence]}]
    gk::agent::stop
    set ::gk::agent::turns {}
    set ::gk::agent::listener $keep
    set ::gk::agent $old
    list $warm [expr {$ms >= 200 ? 1 : $ms}]
} {1 1}
