# A fake agent program for the tests of src/agent/agent.tcl: it reads the
# JSON lines of `claude -p --input-format stream-json` on stdin and
# answers each one as Claude Code does, with no model. A request with
# the word "slow" waits 1.5 s first; "fail" gives an error result.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

package require ztcl::json
fconfigure stdout -buffering line
proc out {args} {puts [ztcl::json object {*}$args]}
proc s {v} {ztcl::json string $v}
out type [s system] subtype [s init] session_id [s fake-session-1]
while {[gets stdin line] >= 0} {
    set text [ztcl::json get $line message content 0 text]
    if {[string match *slow* $text]} {after 1500}
    out type [s assistant] message [ztcl::json object content [ztcl::json array \
        [ztcl::json object type [s tool_use] name [s mcp__gamekit__selection]]]]
    if {[string match *fail* $text]} {
        out type [s result] is_error [ztcl::json bool 1] result [s "API Error: 500"]
        continue
    }
    out type [s assistant] message [ztcl::json object content [ztcl::json array \
        [ztcl::json object type [s text] text [s "Working on it."]]]]
    out type [s result] is_error [ztcl::json bool 0] result [s "It is longer now! You can try it. The end."]
}
