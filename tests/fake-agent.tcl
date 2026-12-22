# A fake agent program for the tests of src/agent/agent.tcl: it reads the
# JSON lines of `claude -p --input-format stream-json` on stdin and
# answers each one as Claude Code does, with no model. A request with
# the word "slow" waits 1.5 s first; "fail" gives an error result;
# "stream" gives the answer in pieces first, as --include-partial-messages
# does, 300 ms before the result; "huge" reports a context of 70000 tokens. With the variable
# GAMEKIT_FAKE_LOG, it appends its arguments and the text of each
# request to that file, for the tests and the eval of the prompts.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

package require ztcl::json
fconfigure stdout -buffering line
# Each line has a null, as the lines of Claude Code do.
proc out {args} {puts [string map {"\{\"type\"" "\{\"stop_sequence\":null,\"type\""} [ztcl::json object {*}$args]]}
proc s {v} {ztcl::json string $v}
proc record {kind text} {
    if {![info exists ::env(GAMEKIT_FAKE_LOG)]} return
    set ch [open $::env(GAMEKIT_FAKE_LOG) a]
    puts $ch [list $kind $text]
    close $ch
}
record argv $argv
out type [s system] subtype [s init] session_id [s fake-session-1]
while {[gets stdin line] >= 0} {
    set text [ztcl::json get $line message content 0 text]
    record message $text
    if {[string match *slow* $text]} {after 1500}
    out type [s assistant] message [ztcl::json object content [ztcl::json array \
        [ztcl::json object type [s tool_use] name [s mcp__gamekit__selection]]]]
    if {[string match *fail* $text]} {
        out type [s result] is_error [ztcl::json bool 1] result [s "API Error: 500"]
        continue
    }
    out type [s assistant] message [ztcl::json object content [ztcl::json array \
        [ztcl::json object type [s text] text [s "Working on it."]]]]
    if {[string match *stream* $text]} {
        out type [s stream_event] event [ztcl::json object type [s content_block_start]]
        foreach piece {"It is lon" "ger now! You" " can try it."} {
            out type [s stream_event] event [ztcl::json object type [s content_block_delta] \
                delta [ztcl::json object type [s text_delta] text [s $piece]]]
        }
        after 300
    }
    set used [expr {[string match *huge* $text] ? 70000 : 5000}]
    out type [s result] is_error [ztcl::json bool 0] result [s "It is longer now! You can try it. The end."] \
        usage [ztcl::json object input_tokens [ztcl::json number 3] cache_read_input_tokens [ztcl::json number $used]]
}
