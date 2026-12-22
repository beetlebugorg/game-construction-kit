# The agent behind Bit: Claude Code with no terminal (`claude -p` with
# JSON lines in and out), one long session for each project, with the
# MCP tools of gamekit (.mcp.json of the project).
#
# The program starts with the window (`warm`), so the first request does
# not wait for its start, and stays. It sends no message before a
# request. Each request is one
# line `{"type":"user",...}` on its stdin. Its stdout gives one JSON line
# for each event: `system` (the id of the session), `assistant` (text and
# tool calls, for the log and the caption), and `result` (the end of the
# turn, with the answer that Bit says, and the count of tokens). With
# --include-partial-messages, `stream_event` lines give the text of the
# answer while the program writes it: each whole sentence goes to the
# listener as `sentence`, when the next sentence starts (`grow`). The
# reads run on the event loop, so the window and the game never wait.
#
# docs/dev/prompting.md explains the prompt. In short: the system prompt
# is the file assets/agent/system.md, added to the prompt of Claude Code
# with --append-system-prompt-file. Claude Code keeps the system prompt
# of the first turn for the whole session, so .gamekit/session has the
# id of the session and the version of the file, and a new version
# starts a new session. Each request has a state line, the selection,
# and the words of the person (`message`). When the context of a turn
# passes `limit` tokens, the next request starts a new session with the
# last turns as a short recap.
#
# The program may use only the tools that read and edit files and the
# MCP tools of gamekit, and takes the edits with no question
# (`--permission-mode acceptEdits`). It runs no shell command, and reads
# no settings, MCP servers, or commands of the user: only the folder of
# the project.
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
    variable watchdog ""
    # Called with an event: sentence TEXT, text TEXT, tool NAME, done
    # TEXT, error TEXT.
    variable listener ""
    # The text of the block that the program writes, after its last
    # whole sentence.
    variable growing ""
    variable turns {}
    # The tools of Claude Code that the program has, and the ones it may
    # use with no question.
    variable builtin {Read Edit Write Glob Grep}
    variable tools {Read Edit Write Glob Grep mcp__gamekit}
    # The version of the system prompt of the session, and the tokens of
    # context after which a new session starts.
    variable version ""
    variable limit 60000
    variable renew 0
    # The files that the person changed in an editor since the last request.
    variable changed {}
}

proc gk::agent::program {} {
    # --agent gives the program: a word list, so a test can give a script.
    return $::gk::agent
}

proc gk::agent::available {} {
    expr {[program] ne "" && [program] ne "-"}
}

# The file of the system prompt, and its version: the number after
# "version" on its first line.
proc gk::agent::promptFile {} {
    return [gk::files::asset agent/system.md]
}

proc gk::agent::promptVersion {} {
    set f [promptFile]
    if {$f eq ""} {return 0}
    set ch [open $f r]
    set line [gets $ch]
    close $ch
    if {[regexp {version (\d+)} $line -> v]} {return $v}
    return 0
}

proc gk::agent::argv {} {
    variable session
    variable builtin
    variable tools
    set cmd [concat [program] [::list -p --input-format stream-json --output-format stream-json --verbose --include-partial-messages \
        --permission-mode acceptEdits --tools [join $builtin ,] --allowedTools [join $tools ,] \
        --strict-mcp-config --setting-sources project --disable-slash-commands \
        --exclude-dynamic-system-prompt-sections]]
    set f [promptFile]
    if {$f ne ""} {lappend cmd --append-system-prompt-file $f}
    if {[file exists [gk::files::abs .mcp.json]]} {lappend cmd --mcp-config [gk::files::abs .mcp.json]}
    if {$session eq ""} {set session [saved]}
    if {$session ne ""} {lappend cmd --resume $session}
    return $cmd
}

# The id of the session in .gamekit/session, when it has the version of
# the system prompt now; else "".
proc gk::agent::saved {} {
    if {[catch {gk::files::read .gamekit/session} text]} {return ""}
    # The folder is the rest of the line: it may have spaces.
    set parts [split [string trim $text] " "]
    if {[lindex $parts 1] ne [promptVersion]} {return ""}
    # Claude Code keys a session by its folder: a moved folder starts a new one.
    if {[join [lrange $parts 2 end] " "] ne [file normalize $::gk::project]} {return ""}
    return [lindex $parts 0]
}

# The state line of a request: the game type, the target, the open tab
# and file, the detail level, and the files that the person changed in
# an editor since the last request.
proc gk::agent::state {} {
    variable changed
    set p [gk::files::project]
    set tab [gk::app::currentTab]
    set file ""
    switch $tab {
        sprites {set file $::gk::sprited::path}
        levels {set file $::gk::leveled::path}
        sound {set file $::gk::sounded::path}
        music {set file $::gk::tuned::path}
    }
    set level [expr {[string match *.level $file] ? $file : [lindex [gk::files::assets level] 0]}]
    set kind side
    if {$level ne ""} {catch {set kind [dict getdef [gk::files::readDict $level] kind side]}}
    set type [dict getdef {side "side scroller" topdown rooms firstperson "first person maze"} $kind $kind]
    set parts [::list "game $type" "target [dict get $p target]" "tab $tab"]
    if {$file ne ""} {lappend parts "file $file"}
    lappend parts "detail [gk::voice::setting detail]"
    if {[llength $changed]} {lappend parts "the person changed [join $changed { and }]"}
    return "\[state: [join $parts {, }]\]"
}

# A file was written: the person changed it when the agent is not at work.
proc gk::agent::touched {rel} {
    variable busy
    variable changed
    if {$busy || $rel in $changed} return
    if {[gk::files::kindOf $rel] eq "" && $rel ni {game.tcl project.gk}} return
    lappend changed $rel
}

# The text of a request: the state line, the selection line, and the
# words, each on its own line; RECAP, when not "", before the words.
proc gk::agent::message {text selection {recap ""}} {
    set sel [expr {$selection eq "" ? "\[nothing is selected\]" : "\[selected: $selection\]"}]
    set lines [::list [state] $sel]
    if {$recap ne ""} {lappend lines "\[before: $recap\]"}
    lappend lines $text
    return [join $lines \n]
}

# The last turns of the session as a short recap: at most 4 requests
# and answers, each cut at 120 characters. An answer whose request is no
# longer kept is left out.
proc gk::agent::recap {} {
    variable turns
    set out {}
    set kept [lrange $turns end-7 end]
    set first [lsearch -exact -index 0 $kept you]
    if {$first < 0} {return ""}
    foreach t [lrange $kept $first end] {
        lassign $t kind text
        set text [string range [string map {\n " " \[ ( \] )} $text] 0 119]
        switch $kind {
            you {lappend out "the person said \"$text\""}
            done {lappend out "you said \"$text\""}
        }
    }
    return [join $out "; "]
}

proc gk::agent::start {} {
    variable chan
    variable buf ""
    if {$chan ne ""} return
    if {![file isdirectory $::gk::project]} {
        error "The project folder is not there any more. Open it again from where it is now."
    }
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

# Starts the program before the first request. No error reaches the
# child: the request starts it again and gives the reason.
proc gk::agent::warm {} {
    variable chan
    variable busy
    if {$chan ne "" || $busy || ![available]} return
    if {[catch start m]} {gk::log "agent: $m"}
}

proc gk::agent::stop {} {
    variable chan
    variable busy 0
    variable queue {}
    disarm
    if {$chan eq ""} return
    catch {foreach p [pid $chan] {exec kill $p}}
    catch {close $chan}
    set chan ""
}

proc gk::agent::busy {} {
    variable busy
    return $busy
}

# The number of requests that wait for the turn in progress.
proc gk::agent::pending {} {
    variable queue
    expr {[llength $queue] / 2}
}

# A turn with no output for 3 minutes is stopped with an error.
# Each line of output moves the deadline.
proc gk::agent::arm {} {
    variable watchdog
    disarm
    set watchdog [after 180000 gk::agent::hung]
}

proc gk::agent::disarm {} {
    variable watchdog
    if {$watchdog ne ""} {catch {after cancel $watchdog}}
    set watchdog ""
}

proc gk::agent::hung {} {
    variable watchdog
    set watchdog ""
    if {![busy]} return
    stop
    emit error "the agent program did not answer in time"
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
    variable renew
    variable changed
    set recap ""
    if {$renew} {
        # The context is long: a new session, with a recap.
        set recap [recap]
        stop
        variable session ""
        catch {file delete [gk::files::abs .gamekit/session]}
        set renew 0
    }
    if {$chan eq ""} {
        if {[catch start m]} {
            emit error $m
            return
        }
    }
    set busy 1
    arm
    set content [ztcl::json array [ztcl::json object type [ztcl::json string text] text [ztcl::json string [message $text $selection $recap]]]]
    set changed {}
    remember you $text
    set msg [ztcl::json object role [ztcl::json string user] content $content]
    set line [ztcl::json object type [ztcl::json string user] message $msg]
    if {[catch {puts $chan $line; flush $chan} m]} {
        set busy 0
        disarm
        stop
        emit error $m
    }
}

# Keeps the last 8 turns, which is all that the recap reads.
proc gk::agent::remember {kind text} {
    variable turns
    lappend turns [::list $kind $text [clock milliseconds]]
    set turns [lrange $turns end-7 end]
}

proc gk::agent::emit {kind text} {
    variable listener
    # The text blocks of a turn are not kept: "done" has the answer, and
    # they would push the earlier requests out of the recap.
    if {$kind ni {tool text}} {remember $kind $text}
    if {$listener ne ""} {uplevel #0 [::list {*}$listener $kind $text]}
}

proc gk::agent::readable {} {
    variable chan
    while {[gets $chan line] >= 0} {
        if {[string trim $line] eq ""} continue
        if {[busy]} arm
        if {[catch {line $line} m]} {gk::log "agent: $m"}
    }
    if {[eof $chan]} {
        catch {close $chan}
        set chan ""
        variable busy
        variable queue
        # The queued requests were not sent: the person sees the error for them.
        set queue {}
        disarm
        if {$busy} {
            set busy 0
            emit error "the agent program stopped"
        }
    }
}

# TEXT is the next piece of the answer. A sentence is whole when the
# next one starts, so a line before a tool call ("Let me look.") is not
# said: the call comes in place of a next sentence.
proc gk::agent::grow {text} {
    variable growing
    variable listener
    append growing $text
    while {[regexp {^\s*(\S.*?[.!?]["')]*)\s+(\S.*)$} $growing -> first rest]} {
        set growing $rest
        if {$listener ne ""} {uplevel #0 [::list {*}$listener sentence $first]}
    }
}

proc gk::agent::line {line} {
    variable session
    variable busy
    variable queue
    # Claude Code gives null for an empty field (stop_sequence).
    set d [ztcl::json parse -null {} $line]
    switch -- [dict getdef $d type ""] {
        system {
            if {[dict exists $d session_id] && $session ne [dict get $d session_id]} {
                set session [dict get $d session_id]
                gk::files::write .gamekit/session "$session [promptVersion] [file normalize $::gk::project]\n"
            }
        }
        stream_event {
            variable growing
            switch -- [dict getdef $d event type ""] {
                content_block_start {set growing ""}
                content_block_delta {
                    if {[dict getdef $d event delta type ""] eq "text_delta"} {grow [dict get $d event delta text]}
                }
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
            disarm
            variable limit
            variable renew
            set used 0
            foreach k {input_tokens cache_read_input_tokens cache_creation_input_tokens} {
                set used [expr {$used + [dict getdef $d usage $k 0]}]
            }
            if {$used > $limit} {set renew 1}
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
