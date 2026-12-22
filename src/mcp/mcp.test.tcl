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

test bridge-token-fails-closed {
    set saved $::gk::bridge::randomDevice
    set before $::gk::bridge::token
    set ::gk::bridge::randomDevice /nonexistent/random
    try {
        set c [catch {gk::bridge::start} m]
    } finally {
        set ::gk::bridge::randomDevice $saved
    }
    list $c [string match "no system random source*" $m] [expr {$::gk::bridge::token eq $before}]
} {1 1 1}

test bridge-file-private {
    set p [gk::files::abs .gamekit/bridge]
    set ref [gk::files::abs .gamekit/mode-probe]
    gk::files::write .gamekit/mode-probe probe
    file attributes $ref -permissions 0600
    set same [expr {[file attributes $p -permissions] eq [file attributes $ref -permissions]}]
    file delete $ref
    set same
} 1

test bridge-busy-refuses {
    set ::gk::bridge::busy 1
    set c [catch {gk::bridge::call preview {text hi}} m]
    set ::gk::bridge::busy 0
    list $c $m
} {1 {the window is busy with another call}}

# A client that sends a header and no body: the window keeps running,
# and the connection gets an error when its idle time is over.
test bridge-stalled-client {
    set ::gk::bridge::idle 200
    lassign [split [string trim [gk::files::read .gamekit/bridge]] " "] port token
    set s [socket 127.0.0.1 $port]
    fconfigure $s -translation binary -buffering none -blocking 0
    puts -nonewline $s "$token 1000000\n"
    flush $s
    after 50 {set ::gk::test::bridgeTick ticked}
    vwait ::gk::test::bridgeTick
    after 600 {set ::gk::test::bridgeTick done}
    vwait ::gk::test::bridgeTick
    set got [read $s]
    close $s
    set ::gk::bridge::idle 5000
    string match "error *timed out*" $got
} 1

test bridge-bad-length {
    lassign [split [string trim [gk::files::read .gamekit/bridge]] " "] port token
    set s [socket 127.0.0.1 $port]
    fconfigure $s -translation binary -buffering none -blocking 0
    puts -nonewline $s "$token -1\n"
    flush $s
    after 200 {set ::gk::test::bridgeTick bad}
    vwait ::gk::test::bridgeTick
    set got [read $s]
    close $s
    string match "error *bad length*" $got
} 1

# The press of a game with a step that fails: the pad is released and the
# game runs again, as it did before the press.
test game-press-restores-pad {
    set ::gk::play::kind c64
    set ::gk::play::running 1
    set ::gk::test::pressLog {}
    rename gk::play::pause ::gk::test::savedPause
    rename gk::play::resume ::gk::test::savedResume
    rename gk::play::step ::gk::test::savedStep
    try {
        proc gk::play::pause {} {set ::gk::play::running 0; lappend ::gk::test::pressLog pause}
        proc gk::play::resume {} {set ::gk::play::running 1; lappend ::gk::test::pressLog resume}
        proc gk::play::step {n} {error "step failed"}
        set err [catch {gk::bridge::call game {action press buttons "" frames 5}} m]
        list $err $::gk::play::running [lindex $::gk::test::pressLog end]
    } finally {
        rename gk::play::pause ""
        rename ::gk::test::savedPause gk::play::pause
        rename gk::play::resume ""
        rename ::gk::test::savedResume gk::play::resume
        rename gk::play::step ""
        rename ::gk::test::savedStep gk::play::step
        set ::gk::play::kind ""
    }
} {1 1 resume}

# A file of a kind that does not load is listed with its error.
test mcp-project-broken-file {
    gk::files::write sprites/broken-test.sprite "\{"
    set a [gk::test::mcp::tool 12 project]
    file delete [gk::files::abs sprites/broken-test.sprite]
    list [dict exists $a result isError] [string match "*sprites/broken-test.sprite (cannot load:*" [gk::test::mcp::text $a]]
} {0 1}

test mcp-tools-call-no-name {
    dict get [gk::test::mcp::call 13 tools/call] error code
} -32602

test mcp-tune-play-error {
    gk::bridge::call tune {path music/play-error-test.tune action make mood happy}
    rename gk::app::openFile ::gk::test::savedOpen
    try {
        proc gk::app::openFile {rel} {error "no editor"}
        set err [catch {gk::bridge::call tune {path music/play-error-test.tune action play}} m]
    } finally {
        rename gk::app::openFile ""
        rename ::gk::test::savedOpen gk::app::openFile
        file delete [gk::files::abs music/play-error-test.tune]
    }
    list $err [string match "cannot open*" $m]
} {1 1}

# A level change that adds a problem is refused, and the file keeps
# its text. A place with no kind, or a kind that is no thing, is an error.
test mcp-level-refuses-bad-change {
    set rel [lindex [gk::files::assets level] 0]
    set before [gk::files::read $rel]
    set e1 [catch {gk::bridge::call level [list path $rel action fill args "x 0 y 0 key zzzz"]} m1]
    set e2 [catch {gk::bridge::call level [list path $rel action place args "x 0 y 0"]} m2]
    set e3 [catch {gk::bridge::call level [list path $rel action place args "x 0 y 0 kind item"]} m3]
    list $e1 [expr {[gk::files::read $rel] eq $before}] $e2 [string match "*a thing needs a kind*" $m2] $e3 [string match "*kinds are*" $m3]
} {1 1 1 1 1 1}

# A field that counts cells and is no whole number is an error that names
# the field, and args that are no dict give the form.
test mcp-level-args-numbers {
    set rel [lindex [gk::files::assets level] 0]
    set before [gk::files::read $rel]
    set out {}
    foreach {action args_} {fill {x abc y 1 key G} line {x 1 y 1 x1 q y1 2 key G} fill {x 1 y}} {
        catch {gk::bridge::call level [list path $rel action $action args $args_]} m
        lappend out $m
    }
    lappend out [expr {[gk::files::read $rel] eq $before}]
} {{x is a whole number, not "abc"} {x1 is a whole number, not "q"} {args is a dict like: x 5 y 3 key G} 1}

# The path is in the text one time for a file that is no asset.
test mcp-check-no-asset {
    lindex [gk::bridge::call check {path game.tcl}] 0 1
} {game.tcl is no asset: the kinds are .sprite, .tiles, .level, .sound, and .tune}

# A resize with args that have no w or h is an error, not a silent no-op.
test mcp-resize-args-dict {
    set rel [lindex [gk::files::assets level] 0]
    set before [gk::files::read $rel]
    set e [catch {gk::bridge::call level [list path $rel action resize args "{w 60}"]} m]
    list $e [string match "args is a dict like*" $m] [expr {[gk::files::read $rel] eq $before}]
} {1 1 1}

# Bad fields of voice set are an error with the form of the dict.
test mcp-voice-fields-dict {
    set e [catch {gk::bridge::call voice [list action set fields "{pitch 2 speed 1.5}"]} m]
    list $e [string match "fields is a dict like*" $m]
} {1 1}
# Each tool of the server has a row in the tools table of docs/mcp.md.
test mcp-docs-table-lists-each-tool {
    set f [open [file join [file dirname $::gk::test::root] docs mcp.md]]
    set doc [read $f]
    close $f
    set missing {}
    foreach t [dict get [gk::test::mcp::call 90 tools/list] result tools] {
        set name [dict get $t name]
        if {![string match "*| `$name` *" $doc]} {lappend missing $name}
    }
    set missing
} {}

catch {close $gk::test::mcp::ch}
