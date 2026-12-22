# The bridge of the window for the MCP server (`gamekit --mcp`).
#
# The window listens on a TCP port of the loopback address, picked by
# the system, and writes `PORT TOKEN` to `.gamekit/bridge` in the
# project. The MCP server reads the file and connects. A request is a
# line `TOKEN LENGTH`, then LENGTH bytes of UTF-8: a Tcl list of the tool
# name and a dict of its arguments. The answer is a line `ok LENGTH` or
# `error LENGTH`, then LENGTH bytes: for ok a Tcl list of parts, each
# `text TEXT` or `image BASE64-PNG`; for error the message. A request
# with a wrong token gets an error and the connection closes.
#
# The token is 32 hex digits from /dev/urandom, so another user of the
# machine cannot drive the window through the port.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::bridge {
    # The tool eval only with GAMEKIT_MCP_DEV=1, as in tools.tcl.
    variable dev [expr {[info exists ::env(GAMEKIT_MCP_DEV)] && $::env(GAMEKIT_MCP_DEV) eq "1"}]
    variable server ""
    variable token ""
    variable port 0
    # The source of the random bytes of the token. A test sets a path
    # that does not exist.
    variable randomDevice /dev/urandom
    # The largest body of a request, in bytes.
    variable maxBody 16777216
    # Milliseconds that a connection may take to send its request.
    variable idle 5000
    # True while a tool runs: a request that arrives then gets an error.
    variable busy 0
    # The state of each connection that has not sent its request: a dict
    # from the channel to len (the body length, -1 before the header),
    # body (the bytes so far), and timer (the id of the idle timer).
    variable conns {}
}

# A random token of 32 hex digits from the system random source. There is
# no fallback: when the source is missing, this is an error, and the
# bridge stays off, so no predictable token is ever written.
proc gk::bridge::newToken {} {
    variable randomDevice
    if {[catch {open $randomDevice rb} f]} {
        error "no system random source for the bridge token: $f"
    }
    try {set raw [read $f 16]} finally {close $f}
    if {[string length $raw] != 16} {error "the system random source gave no 16 bytes for the bridge token"}
    binary scan $raw H* hex
    return $hex
}

# Starts the server, and writes the port and the token to .gamekit/bridge.
# The folder is private to the user, and so is the file: no other user
# can read the token.
proc gk::bridge::start {} {
    variable server
    variable token
    variable port
    set token [newToken]
    set server [socket -server gk::bridge::accept -myaddr 127.0.0.1 0]
    set port [lindex [fconfigure $server -sockname] 2]
    set dir [gk::files::abs .gamekit]
    file mkdir $dir
    catch {file attributes $dir -permissions 0700}
    gk::files::write .gamekit/bridge "$port $token\n"
    catch {file attributes [gk::files::abs .gamekit/bridge] -permissions 0600}
    return $port
}

proc gk::bridge::accept {ch addr p} {
    variable conns
    variable idle
    fconfigure $ch -blocking 0 -translation binary
    dict set conns $ch [dict create len -1 body "" timer [after $idle [list gk::bridge::expire $ch]]]
    fileevent $ch readable [list gk::bridge::readHead $ch]
}

# Closes a connection that did not send its request in time.
proc gk::bridge::expire {ch} {
    forget $ch
    answer $ch error "timed out: the request was not sent in time"
}

# Drops the state of a connection and its idle timer.
proc gk::bridge::forget {ch} {
    variable conns
    if {[dict exists $conns $ch]} {
        after cancel [dict get $conns $ch timer]
        set conns [dict remove $conns $ch]
    }
}

# Reads what the channel has of the request, without blocking: the header
# line, then the body. The body is read in the event loop too (readBody),
# so a slow or stopped client never holds the window. The request runs
# when the body is complete.
proc gk::bridge::readHead {ch} {
    variable conns
    variable token
    variable maxBody
    if {![dict exists $conns $ch]} {close $ch; return}
    set st [dict get $conns $ch]
    if {[gets $ch line] < 0} {
        if {[eof $ch]} {forget $ch; close $ch}
        return
    }
    lassign $line tok len
    if {$tok ne $token} {
        forget $ch
        answer $ch error "bad token"
        return
    }
    if {![string is integer -strict $len] || $len < 0 || $len > $maxBody} {
        forget $ch
        answer $ch error "bad length: a request is 0 to $maxBody bytes"
        return
    }
    dict set st len $len
    dict set conns $ch $st
    readBody $ch
}

# Reads the body that the channel has. A body not yet complete waits for
# the next readable event. When it is complete, the request runs.
proc gk::bridge::readBody {ch} {
    variable conns
    if {![dict exists $conns $ch]} {close $ch; return}
    set st [dict get $conns $ch]
    set body [dict get $st body]
    append body [read $ch [expr {[dict get $st len] - [string length $body]}]]
    dict set st body $body
    dict set conns $ch $st
    if {[string length $body] < [dict get $st len]} {
        if {[eof $ch]} {forget $ch; close $ch; return}
        fileevent $ch readable [list gk::bridge::readBody $ch]
        return
    }
    forget $ch
    fileevent $ch readable {}
    # The answer is written with the channel blocking, as before.
    fconfigure $ch -blocking 1
    set req [encoding convertfrom utf-8 $body]
    if {[catch {call {*}$req} result]} {
        gk::log "tool [lindex $req 0]: $result"
        answer $ch error $result
    } else {
        answer $ch ok $result
    }
}

proc gk::bridge::answer {ch status text} {
    set bytes [encoding convertto utf-8 $text]
    catch {
        puts -nonewline $ch "$status [string length $bytes]\n"
        puts -nonewline $ch $bytes
        flush $ch
    }
    catch {close $ch}
}

# Runs one tool. Gives the list of parts. A tool may run the event loop
# (update), so a request of another connection can arrive during a call:
# it gets an error, and the call in progress keeps the game state.
proc gk::bridge::call {tool {args_ {}}} {
    variable dev
    variable busy
    if {$busy} {error "the window is busy with another call"}
    if {[llength [info commands ::gk::tools::$tool]] == 0 || ($tool eq "eval" && !$dev)} {
        error "unknown tool \"$tool\""
    }
    set busy 1
    try {return [::gk::tools::$tool $args_]} finally {set busy 0}
}

namespace eval gk::tools {}

proc gk::tools::arg {a key {default ""}} {
    if {[dict exists $a $key]} {return [dict get $a $key]}
    return $default
}

proc gk::tools::selection {a} {
    set d [gk::sel::get]
    return [list [list text "[gk::sel::describe $d]\n\n[gk::sel::dictText $d]"]]
}

proc gk::tools::project {a} {
    set p [gk::files::project]
    set text "name: [dict get $p name]\ntarget: [dict get $p target]\ngame script: [dict get $p main]\nopen tab: [gk::app::currentTab]\n"
    foreach kind {sprite tiles level sound tune} {
        append text "\n$kind files:\n"
        foreach rel [gk::files::assets $kind] {
            # A file that does not load is listed with its error, and the
            # other files are still listed.
            if {[catch {gk::tools::problems $rel} probs]} {
                append text "  $rel (cannot load: $probs)\n"
                continue
            }
            append text "  $rel[expr {[llength $probs] ? " ([llength $probs] problems)" : ""}]\n"
        }
    }
    return [list [list text $text]]
}

proc gk::tools::problems {rel} {
    switch [gk::files::kindOf $rel] {
        sprite - tiles {return [gk::sprite::check [gk::sprite::load $rel]]}
        level {return [gk::level::check [gk::level::load $rel]]}
        sound {return [gk::sound::check [gk::sound::load $rel]]}
        tune {return [gk::tune::check [gk::tune::load $rel]]}
    }
    error "$rel is no asset: the kinds are .sprite, .tiles, .level, .sound, and .tune"
}

proc gk::tools::check {a} {
    set rel [gk::files::rel [arg $a path]]
    if {![file exists [gk::files::abs $rel]]} {error "no file $rel"}
    if {[catch {problems $rel} probs]} {
        # Most errors of a load start with the path.
        if {[string first "$rel " $probs] != 0 && [string first "$rel:" $probs] != 0} {set probs "$rel: $probs"}
        return [list [list text $probs]]
    }
    if {![llength $probs]} {return [list [list text "$rel: no problems"]]}
    return [list [list text "$rel:\n[join $probs \n]"]]
}

proc gk::tools::screenshot {a} {
    set which [arg $a editor window]
    set w [gk::app::show $which]
    update idletasks
    return [list [list image [ztk::snapshot $w]]]
}

proc gk::tools::open {a} {
    set rel [gk::files::rel [arg $a path]]
    gk::app::openFile $rel
    return [list [list text "opened $rel"]]
}

proc gk::tools::select {a} {
    set rel [gk::files::rel [arg $a path]]
    set kind [gk::files::kindOf $rel]
    gk::app::openFile $rel
    switch $kind {
        level {
            set sel [gk::leveled::selectCell [arg $a x 0] [arg $a y 0]]
        }
        sprite - tiles {
            set ::gk::sprited::frame [arg $a frame 0]
            gk::sprited::draw
            set x0 [arg $a x 0]
            set y0 [arg $a y 0]
            set sel [gk::sprited::selectRect $x0 $y0 [arg $a x1 $x0] [arg $a y1 $y0]]
        }
        sound {
            set sel [gk::sounded::selectParam [arg $a param freq]]
        }
        default {error "no editor for $rel"}
    }
    return [list [list text [gk::sel::describe [gk::sel::get]]]]
}

proc gk::tools::play {a} {
    set rel [gk::files::rel [arg $a path]]
    set d [gk::sound::load $rel]
    set how [gk::sound::play $d]
    return [list [list text [expr {$how eq "" ? "no player; wrote .gamekit/play.wav" : "played $rel with $how ([format %.0f [gamekit::sound duration $d]] ms)"}]]]
}

proc gk::tools::build {a} {
    gk::app::show game
    set out [gk::game::action build]
    set target [dict get [gk::files::project] target]
    if {$target eq "c64"} {append out "\n\n[gk::game::action run]"}
    if {$target eq "nes"} {append out "\n\n[gk::game::action [expr {[gk::nes::available] ? "run" : "export"}]]"}
    return [list [list text $out]]
}

proc gk::tools::game {a} {
    set action [arg $a action]
    switch $action {
        play {
            gk::app::show game
            return [list [list text [gk::game::action play]]]
        }
        pause - reset - stop {
            gk::play::$action
            return [list [list text "the game: $action"]]
        }
        press {
            if {$::gk::play::kind eq ""} {error "The game is not running. Use action play first."}
            set frames [arg $a frames 30]
            if {![string is integer -strict $frames] || $frames < 1 || $frames > 600} {error "frames must be 1 to 600"}
            set was $::gk::play::running
            gk::play::pause
            try {
                gamekit::machine pad 1 [arg $a buttons ""]
                gk::play::step $frames
            } finally {
                catch {gamekit::machine pad 1 0}
                set ::gk::play::bits 0
                if {$was} {gk::play::resume}
            }
            gk::app::show game
            update idletasks
            set png [ztk::snapshot $::gk::game::w.body.screen]
            return [list [list text "held {[arg $a buttons ""]} for $frames frames"] [list image $png]]
        }
        peek {
            if {$::gk::play::kind eq ""} {error "The game is not running. Use action play first."}
            set addr [arg $a address]
            return [list [list text "\$[format %04X $addr] = [gamekit::machine peek $addr]"]]
        }
    }
    error "bad action \"$action\": must be play, pause, reset, stop, press, or peek"
}

# The resize of the tool level: the args w, h, left, top, and force.
# With no force, a change that takes objects or exits away does nothing
# and says what it would take away.
proc gk::tools::resizeLevel {rel d f} {
    set g {{k {default ""}} {upvar 1 f f; expr {[dict exists $f $k] ? [dict get $f $k] : $default}}}
    if {[llength $f] && ![dict exists $f w] && ![dict exists $f h]} {error "args is a dict like: w 60 h 14"}
    set w [apply $g w [dict get $d width]]
    set h [apply $g h [dict get $d height]]
    lassign [gk::level::resize $d $w $h [apply $g left 0] [apply $g top 0]] new dropped
    if {[llength $dropped] && ![apply $g force 0]} {
        return [list [list text "No change: the new size would take away [join $dropped {, }]. Ask the person first; then call again with force 1, or move them."]]
    }
    gk::undo::checkpoint
    gk::level::save $rel $new
    gk::undo::checkpoint
    set text "$rel is now ${w}x$h"
    if {[llength $dropped]} {append text "; took away [join $dropped {, }]"}
    return [list [list text $text]]
}

# The ids of the objects that `which` of F names, or else the objects
# that the person picked.
proc gk::tools::which {d f sel rel} {
    if {[dict exists $f which]} {return [gk::things::pick $d [dict get $f which]]}
    set ids [gk::group::ids $sel $rel]
    if {![llength $ids]} {error "Which objects? The person picked none. Give which: an id, a kind like coins, or all."}
    return $ids
}

# The level actions select, move, and delete of a group of objects.
proc gk::tools::group {rel d f sel action} {
    set ids [which $d $f $sel $rel]
    switch $action {
        select {
            set text [gk::sel::put [gk::group::selection $d $rel $ids]]
            catch {gk::leveled::markSelection; gk::leveled::showInfo}
            return [list [list text $text]]
        }
        move {
            set g {{k} {upvar 1 f f; expr {[dict exists $f $k] ? [dict get $f $k] : 0}}}
            set d [gk::group::move $d $ids [apply $g dx] [apply $g dy]]
        }
        delete {set d [gk::group::delete $d $ids]}
    }
    gk::undo::checkpoint
    gk::level::save $rel $d
    gk::undo::checkpoint
    if {$action eq "move"} {
        gk::sel::put [gk::group::selection $d $rel $ids]
        set where [lmap o [dict get $d objects] {if {[dict get $o id] in $ids} {list [dict get $o kind] #[dict get $o id] at [dict get $o x],[dict get $o y]} else continue}]
        return [list [list text "moved [join [lmap x $where {join $x { }}] {; }]"]]
    }
    gk::sel::clear
    return [list [list text "took away [llength $ids] objects from $rel: #[join $ids {, #}]"]]
}

# The level action set: one setting of the objects that `which` names
# (an id, ids, a kind, or all; the default is the object that the
# person clicked), to `value`, or the change that `words` name, like
# "faster".
proc gk::tools::setThing {rel d f sel} {
    set which [which $d $f $sel $rel]
    if {[dict exists $f words] && ![dict exists $f setting]} {
        set kv [gk::things::word [dict get $f words]]
        if {![llength $kv]} {error "I know these words for a change: faster, slower, farther, closer, locked, unlocked, walk, fly, stay, still, sideways, up"}
        lassign $kv key value
    } else {
        if {![dict exists $f setting] || ![dict exists $f value]} {error "give setting and value, or words"}
        set key [dict get $f setting]
        set value [dict get $f value]
    }
    lassign [gk::things::change $d $which $key $value] d ids
    gk::undo::checkpoint
    gk::level::save $rel $d
    gk::undo::checkpoint
    set text {}
    foreach o [dict get $d objects] {
        if {[dict get $o id] in $ids} {lappend text "[dict get $o kind] #[dict get $o id]: [gk::things::describe $o]"}
    }
    return [list [list text "$key in $rel: [join $text {; }]"]]
}

proc gk::tools::level {a} {
    set rel [gk::files::rel [arg $a path]]
    set d [gk::level::load $rel]
    set f [arg $a args {}]
    if {[catch {dict size $f}]} {error "args is a dict like: x 5 y 3 key G"}
    foreach k {x y x1 y1 w h n left top dx dy} {
        if {[dict exists $f $k] && ![string is integer -strict [dict get $f $k]]} {
            error "$k is a whole number, not \"[dict get $f $k]\""
        }
    }
    set sel [gk::sel::get]
    if {[arg $a action] eq "resize"} {return [resizeLevel $rel $d $f]}
    if {[arg $a action] eq "set"} {return [setThing $rel $d $f $sel]}
    if {[arg $a action] in {select move delete}} {return [group $rel $d $f $sel [arg $a action]]}
    set here [expr {[dict exists $sel file] && [dict get $sel file] eq $rel && [dict exists $sel x]}]
    foreach k {x y} {
        if {![dict exists $f $k]} {
            if {!$here} {error "Where? The person has not clicked a cell of this level. Give x and y."}
            dict set f $k [dict get $sel $k]
        }
    }
    set layer [expr {[dict exists $f layer] ? [dict get $f layer] : [lindex [gk::level::layerNames $d] end]}]
    set x [dict get $f x]
    set y [dict get $f y]
    set g {{k {default ""}} {upvar 1 f f; expr {[dict exists $f $k] ? [dict get $f $k] : $default}}}
    # The problems of the level before the change: a change that adds
    # a problem is not saved.
    set before [gk::level::check $d]
    switch [arg $a action] {
        fill {set d [gk::level::fill $d $layer $x $y [apply $g key]]}
        line {set d [gk::level::line $d $layer $x $y [apply $g x1 $x] [apply $g y1 $y] [apply $g key]]}
        box {set d [gk::level::box $d $layer $x $y [apply $g x1 $x] [apply $g y1 $y] [apply $g key] [apply $g filled 0]]}
        paste {set d [gk::level::paste $d $layer $x $y [apply $g rows]]}
        maze {
            if {[dict get $d kind] ne "firstperson"} {error "A maze works only in a first person level, and this one is [dict get $d kind]."}
            set d [gk::fp::maze $d $x $y [apply $g w [dict get $d width]] [apply $g h [dict get $d height]] [apply $g key] [apply $g seed [clock milliseconds]]]
        }
        replace {
            set from [apply $g from [gk::level::tileAt $d $layer $x $y]]
            set n 0
            set rows {}
            foreach row [dict get $d layers $layer] {
                incr n [expr {[string length $row] - [string length [string map [list $from ""] $row]]}]
                lappend rows [string map [list $from [apply $g key]] $row]
            }
            if {!$n} {error "no tile '$from' on the layer $layer"}
            dict set d layers $layer $rows
        }
        place {
            set kind [apply $g kind ""]
            if {$kind ni [gk::things::kinds]} {error "a thing needs a kind: the kinds are [join [gk::things::kinds] {, }]"}
            set d [gk::level::place $d $kind [apply $g type] [apply $g n 1] $x $y [apply $g props]]
        }
        colors {
            if {[gk::sprite::target [gk::level::tileset $d]] ne "nes"} {error "Only NES levels have color sets. This level is for the C64."}
            set set [apply $g set 1]
            if {$set ni {1 2 3 4}} {error "the color set is 1 to 4"}
            for {set ty $y} {$ty < $y + [apply $g h 1]} {incr ty} {
                for {set tx $x} {$tx < $x + [apply $g w 1]} {incr tx} {
                    set d [gk::level::setArea $d $tx $ty [expr {$set - 1}]]
                }
            }
        }
        default {error "bad action \"[arg $a action]\": must be fill, line, box, paste, place, colors, maze, replace, resize, set, select, move, or delete"}
    }
    set fresh {}
    foreach pr [gk::level::check $d] {if {$pr ni $before} {lappend fresh $pr}}
    if {[llength $fresh]} {error "no change saved: [join $fresh {; }]"}
    gk::undo::checkpoint
    gk::level::save $rel $d
    gk::undo::checkpoint
    set problems [gk::level::check $d]
    return [list [list text "[arg $a action] in $rel at $x,$y[expr {[llength $problems] ? "; problems: [join $problems {; }]" : ""}]"]]
}

proc gk::tools::tune {a} {
    set rel [gk::files::rel [arg $a path]]
    if {![string match music/*.tune $rel]} {error "a tune is a file music/NAME.tune"}
    set action [arg $a action]
    set exists [file exists [gk::files::abs $rel]]
    switch $action {
        make {
            set chip [arg $a chip [expr {[dict get [gk::files::project] target] eq "nes" ? "apu" : "sid"}]]
            set d [gk::tune::make $chip [arg $a mood]]
        }
        play - export {
            if {!$exists} {error "no tune $rel"}
            set d [gk::tune::load $rel]
        }
        default {error "bad action \"$action\": must be make, play, or export"}
    }
    if {$action eq "make"} {
        gk::undo::checkpoint
        gk::tune::save $rel $d
        gk::undo::checkpoint
    }
    set probs [gk::tune::check $d]
    if {[llength $probs]} {return [list [list text "$rel: [join $probs {; }]"]]}
    switch $action {
        export {return [list [list text "wrote [join [gk::tune::export] { and }]"]]}
        default {
            if {[catch {gk::app::openFile $rel} err]} {error "cannot open $rel in the Music editor: $err"}
            if {[catch {gk::tuned::stop; gk::tuned::togglePlay} err]} {error "cannot play $rel: $err"}
            return [list [list text "playing $rel: [dict get $d name], [format %.1f [expr {[gk::tune::duration $d] / 1000.0}]] s"]]
        }
    }
}

proc gk::tools::avatar {a} {
    switch [arg $a action] {
        get {return [list [list text [gk::avatar::edit::describe]]]}
        set {return [list [list text [gk::avatar::edit::change [arg $a fields]]]]}
        reset {return [list [list text [gk::avatar::edit::reset]]]}
    }
    error "bad action \"[arg $a action]\": must be get, set, or reset"
}

proc gk::tools::voice {a} {
    switch [arg $a action] {
        get {return [list [list text "voice: [gk::voice::bit::get]\nvoices of this computer: [gk::voice::bit::voices]"]]}
        set - reset {
            if {[arg $a action] eq "set" && [catch {dict size [arg $a fields]}]} {error "fields is a dict like: pitch 2 speed 1.5"}
            gk::undo::checkpoint
            set v [gk::voice::bit::change [expr {[arg $a action] eq "reset" ? {} : [arg $a fields]}]]
            gk::undo::checkpoint
            return [list [list text "voice: $v"]]
        }
    }
    error "bad action \"[arg $a action]\": must be get, set, or reset"
}

proc gk::tools::detail {a} {
    set level [gk::access::detail [arg $a level]]
    return [list [list text "The detail level is $level now."]]
}

proc gk::tools::undo {a} {
    set n [gk::undo::oops]
    gk::files::poll
    if {!$n} {return [list [list text "There was no change to put back."]]}
    gk::drawer::add bit "(undo)"
    return [list [list text "The last change is back the way it was."]]
}

proc gk::tools::preview {a} {
    gk::talk::speak [arg $a text]
    update idletasks
    return [list [list text "Bit says: [arg $a text]"] [list image [ztk::snapshot .bar.bit]]]
}

proc gk::tools::log {a} {
    set text $::gk::logtext
    set ::gk::logtext ""
    return [list [list text [expr {$text eq "" ? "(no messages)" : $text}]]]
}

proc gk::tools::eval {a} {
    set r [uplevel #0 [arg $a script]]
    return [list [list text $r]]
}
