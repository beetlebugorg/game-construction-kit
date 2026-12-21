# The MCP server of gamekit (`gamekit --mcp [project folder]`).
#
# The agent program starts this mode from the `.mcp.json` of the
# project. It reads JSON-RPC 2.0 messages from stdin, one on each line,
# and writes the answers to stdout, one on each line. It answers
# `initialize`, `ping`, `tools/list`, and `tools/call`, and gives no
# answer to a notification. Each tool call goes to the bridge of the
# window (`bridge.tcl`) with the port and the token of
# `.gamekit/bridge`; a part `image` of the answer becomes an MCP image.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

package require ztcl::json

namespace eval gk::mcp {
    variable version 2025-06-18
    variable instructions "These tools show and drive the gamekit window of this game project: the sprite, level, sound, and game editors. When the person says this, that, here, or it, call selection first: it is the part that the person clicked. After an edit of an asset file, call check, then screenshot to see the result."
}

proc gk::mcp::str {s} {
    set map [list \\ \\\\ \" \\\" \n \\n \r \\r \t \\t \b \\b \f \\f]
    set out [string map $map $s]
    # The other control characters.
    regsub -all {[\x00-\x1f]} $out {} out
    return "\"$out\""
}

proc gk::mcp::send {json} {
    puts stdout $json
    flush stdout
}

proc gk::mcp::reply {id result} {
    send "\{\"jsonrpc\":\"2.0\",\"id\":$id,\"result\":$result\}"
}

proc gk::mcp::replyError {id code msg} {
    send "\{\"jsonrpc\":\"2.0\",\"id\":$id,\"error\":\{\"code\":$code,\"message\":[str $msg]\}\}"
}

# One call of the bridge: a Tcl list of parts, or an error.
proc gk::mcp::bridge {tool args_} {
    set file [file join $::gk::project .gamekit bridge]
    if {![file exists $file]} {
        error "The gamekit window is not running for this folder. Start it with: gamekit [list $::gk::project]"
    }
    set f [open $file r]
    lassign [read $f] port token
    close $f
    if {[catch {socket 127.0.0.1 $port} ch]} {
        error "The gamekit window is not running for this folder (no answer on port $port)."
    }
    fconfigure $ch -translation binary -blocking 1
    set body [encoding convertto utf-8 [list $tool $args_]]
    puts -nonewline $ch "$token [string length $body]\n$body"
    flush $ch
    set head [gets $ch]
    lassign $head status len
    set data [encoding convertfrom utf-8 [read $ch $len]]
    close $ch
    if {$status ne "ok"} {error $data}
    return $data
}

proc gk::mcp::content {parts} {
    set out {}
    foreach p $parts {
        lassign $p kind value
        if {$kind eq "image"} {
            lappend out "\{\"type\":\"image\",\"data\":[str $value],\"mimeType\":\"image/png\"\}"
        } else {
            lappend out "\{\"type\":\"text\",\"text\":[str $value]\}"
        }
    }
    return "\[[join $out ,]\]"
}

proc gk::mcp::handle {line} {
    variable version
    variable instructions
    if {[string trim $line] eq ""} return
    if {[catch {ztcl::json parse -null {} $line} msg]} {
        replyError null -32700 "parse error"
        return
    }
    set m $msg
    set method [expr {[dict exists $m method] ? [dict get $m method] : ""}]
    if {![dict exists $m id]} return
    if {[string is integer -strict [dict get $m id]]} {set id [dict get $m id]} else {set id [str [dict get $m id]]}
    switch $method {
        initialize {
            set v $version
            if {[dict exists $m params protocolVersion]} {set v [dict get $m params protocolVersion]}
            reply $id "\{\"protocolVersion\":[str $v],\"capabilities\":\{\"tools\":\{\}\},\"serverInfo\":\{\"name\":\"gamekit\",\"version\":[str $::gk::version]\},\"instructions\":[str $instructions]\}"
        }
        ping {reply $id "\{\}"}
        tools/list {reply $id [gk::mcp::toolsJson]}
        tools/call {
            if {[catch {dict get $m params name} name]} {
                replyError $id -32602 "invalid params: tools/call needs params.name"
                return
            }
            set a {}
            if {[dict exists $m params arguments]} {set a [dict get $m params arguments]}
            if {!$::gk::mcp::dev && $name in $::gk::mcp::devTools} {
                set code [catch {error "unknown tool \"$name\""} parts]
            } else {
                set code [catch {bridge $name $a} parts]
            }
            if {$code} {
                reply $id "\{\"content\":[content [list [list text $parts]]],\"isError\":true\}"
            } else {
                reply $id "\{\"content\":[content $parts]\}"
            }
        }
        default {replyError $id -32601 "method not found: $method"}
    }
}

proc gk::mcp::serve {} {
    fconfigure stdin -translation auto -encoding utf-8
    fconfigure stdout -translation lf -encoding utf-8
    while {[gets stdin line] >= 0} {
        if {[catch {handle $line} err]} {
            puts stderr "gamekit --mcp: $err"
        }
    }
}
