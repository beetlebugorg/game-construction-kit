# Tests of the MCP server and the bridge, end to end: the test starts
# `gamekit --mcp` on the project as a child process with pipes, sends
# JSON-RPC lines, and reads the answers while the event loop of this
# window serves the bridge.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

package require ztcl::json

namespace eval gk::test::mcp {
    variable answers {}
    variable ch ""
}

proc gk::test::mcp::start {} {
    variable ch
    set ch [open |[list $::gk::exe --mcp $::gk::project 2>@1] r+]
    fconfigure $ch -blocking 0 -buffering line -encoding utf-8
    fileevent $ch readable gk::test::mcp::readable
}

proc gk::test::mcp::readable {} {
    variable ch
    variable answers
    while {[gets $ch line] >= 0} {lappend answers $line}
    if {[eof $ch]} {fileevent $ch readable {}}
    set ::gk::test::mcp::tick 1
}

# Sends a request and waits for its answer: the parsed dict.
proc gk::test::mcp::call {id method {params "{}"}} {
    variable ch
    variable answers
    puts $ch "{\"jsonrpc\":\"2.0\",\"id\":$id,\"method\":\"$method\",\"params\":$params}"
    flush $ch
    set timer [after 20000 {set ::gk::test::mcp::tick timeout}]
    while {![llength $answers]} {
        vwait ::gk::test::mcp::tick
        if {$::gk::test::mcp::tick eq "timeout"} {error "no answer to $method"}
    }
    after cancel $timer
    set line [lindex $answers 0]
    set answers [lrange $answers 1 end]
    return [ztcl::json parse $line]
}

proc gk::test::mcp::tool {id name {arguments "{}"}} {
    call $id tools/call "{\"name\":\"$name\",\"arguments\":$arguments}"
}

proc gk::test::mcp::text {answer} {
    dict get [lindex [dict get $answer result content] 0] text
}

gk::test::mcp::start

test mcp-initialize {
    set a [gk::test::mcp::call 1 initialize {{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}]
    list [dict get $a id] [dict get $a result serverInfo name] [dict get $a result protocolVersion]
} {1 gamekit 2025-06-18}

test mcp-tools-list {
    set a [gk::test::mcp::call 2 tools/list]
    lmap t [dict get $a result tools] {dict get $t name}
} {selection project check screenshot open select play build game level tune avatar voice detail undo preview log}

test mcp-select-then-selection {
    gk::test::mcp::tool 3 select {{"path":"levels/garden-1.level","x":5,"y":11}}
    set a [gk::test::mcp::tool 4 selection]
    lindex [split [gk::test::mcp::text $a] \n] 0
} {levels/garden-1.level: tile 'G' grass, solid on layer ground at (5,11), run x 0 to 17}

test mcp-click-then-selection {
    # The person clicks the moth in the editor; the agent asks.
    gk::leveled::open levels/garden-1.level
    gk::leveled::selectCell 28 4
    set a [gk::test::mcp::tool 5 selection]
    set text [gk::test::mcp::text $a]
    list [string match "levels/garden-1.level: enemy #4 moth (flies 2 tiles each way, speed 2 of 5) at (28,4)*" $text] [string match "*object \{id 4 kind enemy type moth*" $text]
} {1 1}

test mcp-check {
    gk::test::mcp::text [gk::test::mcp::tool 6 check {{"path":"sounds/jump.sound"}}]
} {sounds/jump.sound: no problems}

test mcp-screenshot {
    set a [gk::test::mcp::tool 7 screenshot {{"editor":"levels"}}]
    set part [lindex [dict get $a result content] 0]
    set png [binary decode base64 [dict get $part data]]
    list [dict get $part type] [dict get $part mimeType] [string range $png 1 3]
} {image image/png PNG}

test mcp-project {
    string match "name: Comet Garden\ntarget: c64*levels/garden-1.level*" [gk::test::mcp::text [gk::test::mcp::tool 8 project]]
} 1

test mcp-tool-error {
    set a [gk::test::mcp::tool 9 check {{"path":"nothing.level"}}]
    list [dict get $a result isError] [gk::test::mcp::text $a]
} {true {no file nothing.level}}

test mcp-unknown-method {
    dict get [gk::test::mcp::call 10 nothing/here] error code
} -32601

# The agent of Bit has no eval: the server refuses it, and so does the
# bridge of the window. A developer turns it on with GAMEKIT_MCP_DEV=1.
test mcp-eval-off {
    set a [gk::test::mcp::tool 11 eval {{"script":"expr {6 * 7}"}}]
    set c [catch {gk::bridge::call eval {script {expr {6 * 7}}}} m]
    set ::gk::bridge::dev 1
    set on [gk::bridge::call eval {script {expr {6 * 7}}}]
    set ::gk::bridge::dev 0
    list [dict get $a result isError] [gk::test::mcp::text $a] $c $m $on
} {true {unknown tool "eval"} 1 {unknown tool "eval"} {{text 42}}}

catch {close $gk::test::mcp::ch}
