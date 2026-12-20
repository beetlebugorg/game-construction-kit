# The agent behind Bit: Claude Code with no terminal (`claude -p` with
# JSON lines in and out), one long session for each project, with the
# MCP tools of gamekit (.mcp.json of the project).
#
# The program starts at the first request and stays: each request is one
# line `{"type":"user",...}` on its stdin, with the selection of the
# person before the words, so "make this longer" names the thing. Its
# stdout gives one JSON line for each event: `system` (the id of the
# session, kept in .gamekit/session so the next start resumes it),
# `assistant` (text and tool calls, for the log and the caption), and
# `result` (the end of the turn, with the answer that Bit says). The
# reads run on the event loop, so the window and the game never wait.
#
# The program may use only the tools that read and edit files and the
# MCP tools of gamekit, and takes the edits with no question
# (`--permission-mode acceptEdits`). It runs no shell command.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

package require ztcl::json

namespace eval gk::agent {
    variable chan ""
    variable buf ""
    variable busy 0
    variable queue {}
    variable session ""
    # Called with an event: text TEXT, tool NAME, done TEXT, error TEXT.
    variable listener ""
    variable turns {}
    variable prompt {You talk with a young child by voice, through a small helper named Bit in the window of gamekit. The child sees the editors and the game, not a terminal. Each message starts with what the child clicked last, in brackets. Do the change with the tools first; then answer in one or two short sentences of plain, friendly words a five-year-old knows. Say what you changed. No code, no file names, no numbers they did not say, no jargon, no lists, no emoji. If you cannot do it, say so kindly and give one thing to try. Ask one short question only when you must. You are Bit. When the child asks you to change yourself (your look, your colors, a hat, your voice, to sound like a robot), use the tools avatar and voice of gamekit, then the tool preview to show and say the result in your new look and voice. Always keep your mouth and your six states; if a tool says no, tell the child why in plain words. "Go back to normal" means action reset of both tools. For "put 3 coins here" or "fill this with water" on a level, use the tool level at the cell the child clicked. For "play a happy song", use the tool tune with action make and the mood; to change a song, write its notes, then action play.}
    variable tools {Read Edit Write Glob Grep mcp__gamekit}
}

proc gk::agent::program {} {
    # --agent gives the program: a word list, so a test can give a script.
    return $::gk::agent
}

proc gk::agent::available {} {
    expr {[program] ne "" && [program] ne "-"}
}

proc gk::agent::argv {} {
    variable session
    variable prompt
    variable tools
    set cmd [concat [program] [::list -p --input-format stream-json --output-format stream-json --verbose \
        --permission-mode acceptEdits --allowedTools [join $tools ,] --append-system-prompt $prompt]]
    if {[file exists [gk::files::abs .mcp.json]]} {lappend cmd --mcp-config [gk::files::abs .mcp.json]}
    if {$session eq ""} {catch {set session [string trim [gk::files::read .gamekit/session]]}}
    if {$session ne ""} {lappend cmd --resume $session}
    return $cmd
}

proc gk::agent::start {} {
    variable chan
    variable buf ""
    if {$chan ne ""} return
    set err [gk::files::abs .gamekit/agent.log]
    file mkdir [file dirname $err]
    set old [pwd]
    cd $::gk::project
    try {
        set chan [open |[concat [argv] [::list 2>> $err]] r+]
    } finally {
        cd $old
    }
    fconfigure $chan -blocking 0 -buffering line -translation lf -encoding utf-8
    fileevent $chan readable gk::agent::readable
}

proc gk::agent::stop {} {
    variable chan
    variable busy 0
    variable queue {}
    if {$chan eq ""} return
    catch {foreach p [pid $chan] {exec kill $p}}
    catch {close $chan}
    set chan ""
}

proc gk::agent::busy {} {
    variable busy
    return $busy
}

# Sends a request. SELECTION is the text of the selection, or "".
proc gk::agent::ask {text {selection ""}} {
    variable chan
    variable busy
    variable queue
    variable turns
    if {$busy} {
        lappend queue $text $selection
        return
    }
    if {$chan eq ""} start
    set busy 1
    set sel [expr {$selection eq "" ? "\[nothing is selected\]" : "\[selected: $selection\]"}]
    lappend turns [::list you $text [clock milliseconds]]
    set content [ztcl::json array [ztcl::json object type [ztcl::json string text] text [ztcl::json string "$sel $text"]]]
    set msg [ztcl::json object role [ztcl::json string user] content $content]
    set line [ztcl::json object type [ztcl::json string user] message $msg]
    if {[catch {puts $chan $line; flush $chan} m]} {
        set busy 0
        stop
        emit error $m
    }
}

proc gk::agent::emit {kind text} {
    variable listener
    variable turns
    if {$kind ne "tool"} {lappend turns [::list $kind $text [clock milliseconds]]}
    if {$listener ne ""} {uplevel #0 [::list {*}$listener $kind $text]}
}

proc gk::agent::readable {} {
    variable chan
    while {[gets $chan line] >= 0} {
        if {[string trim $line] eq ""} continue
        if {[catch {line $line} m]} {gk::log "agent: $m"}
    }
    if {[eof $chan]} {
        catch {close $chan}
        set chan ""
        variable busy
        if {$busy} {
            set busy 0
            emit error "the agent program stopped"
        }
    }
}

proc gk::agent::line {line} {
    variable session
    variable busy
    variable queue
    set d [ztcl::json parse $line]
    switch -- [dict getdef $d type ""] {
        system {
            if {[dict exists $d session_id] && $session ne [dict get $d session_id]} {
                set session [dict get $d session_id]
                gk::files::write .gamekit/session $session\n
            }
        }
        assistant {
            foreach block [dict getdef $d message content {}] {
                switch -- [dict getdef $block type ""] {
                    text {emit text [dict get $block text]}
                    tool_use {emit tool [dict get $block name]}
                }
            }
        }
        result {
            set busy 0
            set text [dict getdef $d result ""]
            if {[dict getdef $d is_error false] in {true 1}} {
                emit error $text
            } else {
                emit done $text
            }
            if {[llength $queue]} {
                set q $queue
                set queue {}
                foreach {t s} $q {ask $t $s}
            }
        }
    }
}
