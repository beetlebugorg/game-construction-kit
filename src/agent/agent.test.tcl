# The tests of the prompt of the agent: the arguments of the program,
# the lines of each request, the version of the session, the recap of a
# long session, the detail level, and the settings of the people.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

# Runs BODY with the fake agent, which logs to a file; gives the log as
# a list of {kind text}.
proc gk::test::withFake {body} {
    set old $::gk::agent
    set log [file join [gk::files::abs .gamekit] fake.log]
    file delete $log
    # A child process does not see a change of ::env: env(1) gives the
    # variable to the fake program.
    set ::gk::agent [list env GAMEKIT_FAKE_LOG=$log $::gk::exe --script [file join [file dirname $::gk::test::root] tests fake-agent.tcl]]
    try {
        uplevel 1 $body
    } finally {
        gk::agent::stop
        set ::gk::agent $old
        set ::gk::agent::turns {}
        set ::gk::agent::renew 0
    }
    set ch [open $log r]
    set lines {}
    foreach {kind text} [read $ch] {lappend lines [list $kind $text]}
    close $ch
    return $lines
}

test agent-argv {
    set a [gk::agent::argv]
    set f [lindex $a [expr {[lsearch $a --append-system-prompt-file] + 1}]]
    list [file exists $f] [expr {[lsearch $a --append-system-prompt] >= 0}] \
        [lindex $a [expr {[lsearch $a --tools] + 1}]] \
        [lindex $a [expr {[lsearch $a --setting-sources] + 1}]] \
        [expr {"--strict-mcp-config" in $a}] [expr {"--disable-slash-commands" in $a}] \
        [expr {[gk::agent::promptVersion] >= 1}]
} {1 0 Read,Edit,Write,Glob,Grep project 1 1 1}

test agent-message-lines {
    gk::sel::clear
    set ::gk::agent::changed {}
    gk::app::openFile levels/garden-1.level
    set m [gk::agent::message "make this longer" ""]
    set m2 [gk::agent::message "make this longer" "platform #3" "the person said \"hi\""]
    list [split $m \n] [lrange [split $m2 \n] 1 end]
} [list {{[state: game side scroller, target c64, tab levels, file levels/garden-1.level, detail simple]} {[nothing is selected]} {make this longer}} \
    {{[selected: platform #3]} {[before: the person said "hi"]} {make this longer}}]

test agent-person-changed {
    set ::gk::agent::changed {}
    gk::files::write levels/garden-1.level [gk::files::read levels/garden-1.level]
    gk::files::write .gamekit/x.txt x
    gk::files::write levels/garden-1.level [gk::files::read levels/garden-1.level]
    set s [gk::agent::state]
    set ::gk::agent::changed {}
    string match "*, the person changed levels/garden-1.level\\\]" $s
} 1

# The id of a session with an old version of the system prompt is not
# resumed.
test agent-session-version {
    set ::gk::agent::session ""
    gk::files::write .gamekit/session "abc 0\n"
    set old [gk::agent::saved]
    gk::files::write .gamekit/session "abc [gk::agent::promptVersion]\n"
    set new [gk::agent::saved]
    file delete [gk::files::abs .gamekit/session]
    list $old $new
} {{} abc}

# A turn with a long context: the next request starts a new session,
# with the last turns as a recap.
test agent-renew {
    set ::gk::agent::session ""
    set ::gk::agent::turns {}
    file delete [gk::files::abs .gamekit/session]
    set log [gk::test::withFake {
        gk::agent::ask "a huge request" ""
        gk::test::until {![gk::agent::busy]} 8000
        set renew $::gk::agent::renew
        gk::agent::ask "the next one" ""
        gk::test::until {![gk::agent::busy]} 8000
    }]
    set starts [lsearch -all -inline -index 0 $log argv]
    set last [lindex [lsearch -all -inline -index 0 $log message] end 1]
    list $renew [llength $starts] [expr {"--resume" in [lindex $starts 1 1]}] [lrange [split $last \n] 2 end]
} {1 2 0 {{[before: the person said "a huge request"; you said "It is longer now! You can try it. The end."]} {the next one}}}

test agent-detail-tool {
    set a [gk::tools::detail {level expert}]
    set s [gk::voice::setting detail]
    set c [catch {gk::tools::detail {level max}} m]
    gk::access::detail simple
    list [lindex $a 0 1] $s $c $m
} {{The detail level is expert now.} expert 1 {There is no detail level "max". The levels are simple, more, and expert.}}

test access-captions {
    set r {}
    foreach how {short stay} {
        gk::voice::setting captions $how
        gk::bit::say "Hello there."
        lappend r [expr {$::gk::bit::fade in [after info]}]
    }
    gk::voice::setting captions short
    set r
} {1 0}

test access-mute {
    gk::voice::setting mute 1
    set ::gk::test::said {}
    rename ::gk::voice::call ::gk::test::realCall
    proc ::gk::voice::call {args} {lappend ::gk::test::said $args}
    try {
        gk::talk::speak "Only a caption."
    } finally {
        rename ::gk::voice::call {}
        rename ::gk::test::realCall ::gk::voice::call
        gk::voice::setting mute 0
    }
    list $::gk::test::said [gk::bit::text]
} {{} {Only a caption.}}

test access-window {
    set w [gk::access::show]
    $w.see.big invoke
    set z [wm attributes . -zoom]
    $w.see.big invoke
    $w.detail.more invoke
    set d [gk::voice::setting detail]
    $w.detail.simple invoke
    destroy $w
    list $z [wm attributes . -zoom] $d
} {1.5 1 more}

test agent-turns-trim {
    set ::gk::agent::turns {}
    for {set i 0} {$i < 20} {incr i} {gk::agent::emit done "answer $i"}
    set out [list [llength $::gk::agent::turns] [lindex $::gk::agent::turns end 1]]
    set ::gk::agent::turns {}
    set out
} {8 {answer 19}}

test agent-eof-queue {
    set ::gk::agent::turns {}
    set ::gk::agent::queue [list "later" ""]
    set ::gk::agent::busy 1
    set ::gk::agent::chan [open /dev/null r]
    gk::agent::readable
    set out [list [llength $::gk::agent::queue] $::gk::agent::busy $::gk::agent::chan [lindex $::gk::agent::turns end 0]]
    set ::gk::agent::turns {}
    set out
} {0 0 {} error}

test agent-prompt-rules {
    set repo [file dirname $::gk::test::root]
    set f [open [file join $repo assets agent system.md] r]
    set sys [read $f]
    close $f
    set f [open [file join $repo tools dev eval.tcl] r]
    set ev [read $f]
    close $f
    list [string match {*emergency number*} $sys] [string match {*Mario*} $sys] \
        [string match {*talks in terms*} $sys] [string match {*40 : 25*} $ev]
} {1 1 1 1}
