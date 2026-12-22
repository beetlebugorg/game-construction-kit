# The C64 target: the build of the game script to a .prg file, a run in
# the 6502 simulator of ztcl, and the export of the sprites as data.
#
# The game script (`game.tcl`, or the `main` of project.gk) is in the
# 6502 subset of Tcl of `ztcl::c64` (docs/modules/c64.md of ztcl). The
# build puts the library of the project before it (gk::c64::library: the
# sprites, the levels, the tunes, and the sound effects), so game.tcl
# calls their procs with no paste, and writes `build/NAME.prg`. The run gives the text of `puts`, the
# writes to the SID, and the cycles of the simulator; it has no picture
# of the screen.
#
# The export of a level drawn from a C64 character set writes
# `build/level-NAME-c64.tcl`, for a level that is alone in the project
# (memory.tcl has the places of more levels): the characters at $C800, the screen codes
# of the first screen (40 x 25 cells from the top left) at $C400, and
# the proc `level_NAME_show`. The proc selects bank 3 ($DD00), the
# screen and the characters ($D018 = 18: the screen at $0400 of the
# bank and the characters at $0800), the multicolor mode ($D016),
# the 3 shared colors ($D021 to $D023), and fills the color RAM from the
# color of the character of each cell, plus 8 (the multicolor bit). The
# sprites of build/sprites-c64.tcl then have $C000 to $C3FF: 16 frames.
#
# The export writes `build/sprites-c64.tcl`: one `ztcl::board::data`
# command for each frame of each C64 sprite, 64 bytes apart from $C000,
# with a comment that names the sprite and the frame, and the proc
# sprite_NAME_show of each sprite (spriteShow). A game script pastes the
# lines it needs. $C000 is in bank 3 of the VIC-II, so a game
# that shows these sprites selects that bank.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::c64 {
    # The notes of the last export (export).
    variable notes {}
}

# The backend: `program PATH` when the variable GAMEKIT_ZTCL names a
# ztcl program (a newer ztcl than the one inside gamekit, for a test of
# its ztcl::c64), else `module` when the ztcl of gamekit has the module
# ztcl::c64, else "".
proc gk::c64::backend {} {
    if {[info exists ::env(GAMEKIT_ZTCL)] && [file executable $::env(GAMEKIT_ZTCL)]} {
        return [list program $::env(GAMEKIT_ZTCL)]
    }
    expr {[catch {package require ztcl::c64}] ? "" : "module"}
}

# Runs ztcl::c64::run on SCRIPT in the program Z: gives its dict.
proc gk::c64::runProgram {z script args} {
    set dir [gk::files::abs build]
    file mkdir $dir
    set src [file join $dir .c64-script.tcl]
    set runner [file join $dir .c64-run.tcl]
    gk::files::write build/.c64-script.tcl $script
    gk::files::write build/.c64-run.tcl {package require ztcl::c64
set ch [open [lindex $argv 0]]
set s [read $ch]
close $ch
puts [ztcl::c64::run $s {*}[lrange $argv 1 end]]
}
    try {
        return [gk::job::run [list $z --allow file,channels,package $runner $src {*}$args]]
    } finally {
        file delete $src $runner
    }
}

proc gk::c64::available {} {
    expr {[backend] ne ""}
}

proc gk::c64::noBackend {} {
    error "this build of gamekit has no ztcl::c64"
}

# The script of the game: the library, then game.tcl. Gives {text n}:
# n is the number of lines of the library.
proc gk::c64::script {} {
    set text [gk::files::read [dict get [gk::files::project] main]]
    lassign [library $text] libText
    return [list "$libText\n$text" [llength [split $libText \n]]]
}

# The text of an error of the compiler, with the line in its file: a line
# past the library is a line of game.tcl.
proc gk::c64::where {msg n} {
    set main [dict get [gk::files::project] main]
    set msg [lindex [split [string trim $msg] \n] 0]
    if {[regexp {^\S*\.c64-script\.tcl:(\d+): (.*)$} $msg -> line rest] || [regexp {^line (\d+): (.*)$} $msg -> line rest]} {
        if {$line > $n} {
            return "line [expr {$line - $n}] of $main: $rest"
        }
        return "line $line of the library of the project: $rest"
    }
    return $msg
}

# The error of a build with the program PROG, in plain words, from the
# message M of the program and the lines N of the library. ztcl gives line
# 1 for a bracket or a quote that is not closed, so the game is checked
# alone then: its own message has the line of game.tcl.
proc gk::c64::buildError {m n prog} {
    if {[string match "*missing*" $m]} {
        set main [gk::files::abs [dict get [gk::files::project] main]]
        if {[catch {gk::job::run [list $prog c64 check $main]} m2]} {
            regsub {^\S*:(\d+): } [lindex [split $m2 \n] 0] {line \1: } m2
            return [where $m2 0]
        }
    }
    return [where $m $n]
}

proc gk::c64::prgName {} {
    return build/[fileStem].prg
}

# Builds the .prg file. Gives {file size}.
proc gk::c64::build {} {
    set rel [prgName]
    set b [backend]
    lassign [script] s n
    switch [lindex $b 0] {
        module {
            if {[catch {ztcl::c64::build $s -board c64} bytes]} {error [where $bytes $n]}
            gk::files::writeBytes $rel $bytes
        }
        program {
            gk::files::write build/.c64-script.tcl $s
            try {
                if {[catch {gk::job::run [list [lindex $b 1] c64 build [gk::files::abs build/.c64-script.tcl] -o [gk::files::abs $rel]]} m]} {
                    error [buildError $m $n [lindex $b 1]]
                }
            } finally {
                file delete [gk::files::abs build/.c64-script.tcl]
            }
        }
        default noBackend
    }
    return [list $rel [file size [gk::files::abs $rel]]]
}

# Runs the game script in the simulator. Gives a dict: `out` (the text
# of the screen), `sid` (the writes: cycle register value), `status`,
# and `cycles` when the backend gives them.
proc gk::c64::run {{max_cycles 2000000} {text ""}} {
    # The line of an error names game.tcl when the script is the game's.
    set n ""
    if {$text eq ""} {lassign [script] text n}
    set b [backend]
    switch [lindex $b 0] {
        module {
            if {[catch {ztcl::c64::run $text -board c64 -max-cycles $max_cycles} r]} {error [expr {$n eq "" ? $r : [where $r $n]}]}
            return $r
        }
        program {
            if {[catch {runProgram [lindex $b 1] $text -board c64 -max-cycles $max_cycles} r]} {error [expr {$n eq "" ? $r : [where $r $n]}]}
            return $r
        }
    }
    noBackend
}

# The text of the export of the C64 sprites.
# GAME is the text of game.tcl: a sprite whose sprite_NAME_show it defines
# is left out, and the frames keep clear of its data lines. This starts
# the memory map of the library (memory.tcl).
proc gk::c64::exportText {{game ""}} {
    variable notes
    variable mem
    memNew $game
    set defined [procNames $game]
    set left 0
    set out "# The sprites of the project, from gamekit. Each frame is 64 bytes.\n"
    foreach rel [gk::files::assets sprite] {
        set d [gk::sprite::load $rel]
        if {[gk::sprite::target $d] ne "c64"} continue
        set name [file rootname [file tail $rel]]
        if {"sprite_[procId $name]_show" in $defined} continue
        gk::files::exportName seen $rel
        set frames [gk::sprite::frames $d]
        lassign [memFrames [llength $frames]] first count
        incr left [expr {[llength $frames] - $count}]
        if {$count} {dict set mem frames type:$name $first}
        for {set i 0} {$i < $count} {incr i} {
            binary scan [gamekit::sprite encode [dict get $d format] [lindex $frames $i]] cu* bytes
            append out "# $name frame $i: pointer [expr {$first + $i}]\n"
            append out "ztcl::board::data [format 0x%04X [expr {0xC000 + 64 * ($first + $i)}]] {$bytes}\n"
        }
        append out [spriteShow $d $name $first]
    }
    if {$left} {lappend notes "The C64 sprites have room for 16 frames: $left frames are not in the export."}
    return $out
}

# NAME of an asset as a part of the name of a proc.
proc gk::c64::procId {name} {
    regsub -all {[^A-Za-z0-9_]} $name _ id
    return $id
}

# The proc `sprite_ID_show SLOT FRAME X Y` of the sprite D, whose frames
# start at the sprite pointer FIRST: it sets the pointer of sprite SLOT
# (0 to 7) in the screen at $C400, its colors, the multicolor bit, and
# its place, and turns it on. X and Y are pixels from the top left of
# the screen: the VIC-II places a sprite 24 pixels to the right and 50
# lines down of that corner. The VIC-II has one pair of shared colors
# ($D025 and $D026) for all the sprites, so the last sprite shown sets
# them for each multicolor sprite.
proc gk::c64::spriteShow {d name first} {
    set id [string map {- _} $name]
    regsub -all {[^A-Za-z0-9_]} $id _ id
    set c [dict get $d colors]
    set color [gk::sprite::num [dict get $c sprite]]
    set out "proc sprite_${id}_show {slot frame x y} {\n"
    append out "    set bit \[expr {1 << \$slot}\]\n"
    append out "    ztcl::board::poke \[expr {-14344 + \$slot}\] \[expr {$first + \$frame}\]\n"
    append out "    ztcl::board::poke \[expr {-12249 + \$slot}\] $color\n"
    if {[dict get $d format] eq "c64multi"} {
        append out "    ztcl::board::poke 0xD025 [gk::sprite::num [dict get $c mc1]]\n"
        append out "    ztcl::board::poke 0xD026 [gk::sprite::num [dict get $c mc2]]\n"
        append out "    ztcl::board::poke 0xD01C \[expr {\[ztcl::board::peek 0xD01C\] | \$bit}\]\n"
    } else {
        append out "    ztcl::board::poke 0xD01C \[expr {\[ztcl::board::peek 0xD01C\] & (255 - \$bit)}\]\n"
    }
    append out "    set x \[expr {\$x + 24}\]\n"
    append out "    ztcl::board::poke \[expr {-12288 + \$slot * 2}\] \[expr {\$x & 255}\]\n"
    append out "    ztcl::board::poke \[expr {-12287 + \$slot * 2}\] \[expr {\$y + 50}\]\n"
    append out "    if {\$x > 255} {\n"
    append out "        ztcl::board::poke 0xD010 \[expr {\[ztcl::board::peek 0xD010\] | \$bit}\]\n"
    append out "    } else {\n"
    append out "        ztcl::board::poke 0xD010 \[expr {\[ztcl::board::peek 0xD010\] & (255 - \$bit)}\]\n"
    append out "    }\n"
    append out "    ztcl::board::poke 0xD015 \[expr {\[ztcl::board::peek 0xD015\] | \$bit}\]\n"
    append out "}\n"
    return $out
}

# The text of the export of a level from a character set. Gives an
# error in plain words when the level has no character set. With STORED,
# the characters and the screen are in the RAM of the program (memory.tcl),
# and level_NAME_show copies them to $C800 and $C400, and turns off the
# sprites of the level before it.
proc gk::c64::exportLevel {rel {stored 0}} {
    set d [gk::level::load $rel]
    set ts [gk::level::tileset $d]
    if {![gk::sprite::chars $ts]} {error "the level [file rootname [file tail $rel]] has no C64 character set: its tile set needs mode chars"}
    set id [string map {- _} [file rootname [file tail $rel]]]
    regsub -all {[^A-Za-z0-9_]} $id _ id
    set codes {}
    set i 0
    foreach t [dict get $ts tiles] {
        dict set codes [dict get $t key] $i
        incr i
    }
    set charbytes {}
    foreach t [dict get $ts tiles] {
        binary scan [gamekit::sprite encode c64char [dict get $t rows]] cu* b
        lappend charbytes {*}$b
    }
    # The screen: the top layer with a tile wins; an empty cell is
    # character 0 with the background around it.
    set names [gk::level::layerNames $d]
    set screen {}
    for {set y 0} {$y < 25} {incr y} {
        for {set x 0} {$x < 40} {incr x} {
            set code 0
            foreach l $names {
                set k [gk::level::tileAt $d $l $x $y]
                if {$k ne "." && [dict exists $codes $k]} {set code [dict get $codes $k]}
            }
            lappend screen $code
        }
    }
    set colors {}
    foreach t [dict get $ts tiles] {
        lappend colors [expr {([dict exists $t color] ? [gk::sprite::num [dict get $t color]] : 1) & 7 | 8}]
    }
    while {[llength $colors] < 4} {lappend colors 9}
    lassign [lmap n [dict get $ts palette] {gk::sprite::num $n}] bg mc1 mc2
    set screenAt 0xC400
    set charsAt 0xC800
    if {$stored} {
        set charsAt [memTake [llength $charbytes]]
        set screenAt [memTake 1000]
    }
    set out "# The level \"[string map {\n { } \r { }} [dict get $d name]]\" from gamekit: [llength [dict get $ts tiles]] characters at [format {$%04X} $charsAt], the screen at [format {$%04X} $screenAt].\n"
    append out "# Call level_${id}_show to show it.\n"
    append out "ztcl::board::data [format 0x%04X $charsAt] {$charbytes}\n"
    append out "ztcl::board::data [format 0x%04X $screenAt] {$screen}\n"
    append out "set level_${id}_colors {$colors}\n"
    append out "proc level_${id}_show {} {\n"
    append out "    global level_${id}_colors\n"
    append out "    ztcl::board::poke 0xDD00 \[expr {(\[ztcl::board::peek 0xDD00\] & 252)}\]\n"
    append out "    ztcl::board::poke 0xD018 18\n"
    append out "    ztcl::board::poke 0xD016 \[expr {\[ztcl::board::peek 0xD016\] | 16}\]\n"
    append out "    ztcl::board::poke 0xD021 $bg\n    ztcl::board::poke 0xD022 $mc1\n    ztcl::board::poke 0xD023 $mc2\n"
    if {$stored} {
        foreach reg {0xD015 0xD010 0xD017 0xD01D} {append out "    ztcl::board::poke $reg 0\n"}
        append out "    ztcl::board::copy 0xC800 [format 0x%04X $charsAt] [llength $charbytes]\n"
        append out "    ztcl::board::copy 0xC400 [format 0x%04X $screenAt] 1000\n"
    }
    append out "    for {set i 0} {\$i < 1000} {incr i} {\n"
    append out "        ztcl::board::poke \[expr {-10240 + \$i}\] \[lindex \$level_${id}_colors \[ztcl::board::peek \[expr {-15360 + \$i}\]\]\]\n"
    append out "    }\n}\n"
    append out [exportThings $d $id]
    return $out
}

# The objects of level D as a list table for the game, 7 numbers for
# each: kind (0 spawn, 1 enemy, 2 coin, 3 door, 4 platform, 5 other), x
# and y in tiles, moves (0 stays, 1 left and right, 2 up and down),
# speed, range in tiles, and the last setting: the points of a coin, 1
# for a locked door, else 0. `level_ID_where I FRAME` sets the globals
# level_ID_x and level_ID_y to the place of object I at frame FRAME in
# pixels: a thing that moves goes RANGE tiles each way and back, SPEED
# pixels in 2 frames. The ints of the 6502 subset have 16 bits, so the
# place is two values (x * 256 + y overflows from x = 128), and the
# frame goes modulo 8 times the range in pixels, a whole number of
# trips, before the multiply.
proc gk::c64::exportThings {d id} {
    set table {}
    set n 0
    foreach o [dict get $d objects] {
        set kind [dict get $o kind]
        set code [expr {[dict exists {spawn 0 enemy 1 coin 2 door 3 platform 4} $kind] ? [dict get {spawn 0 enemy 1 coin 2 door 3 platform 4} $kind] : 5}]
        set moves 0
        set speed 0
        set range 0
        set last 0
        if {[llength [gk::things::names $kind]]} {
            set s [gk::things::settings $o]
            if {[dict exists $s moves]} {
                set moves [dict get {walk 1 left-right 1 fly 2 up-down 2 stay 0 still 0} [dict get $s moves]]
                set speed [dict get $s speed]
                set range [dict get $s range]
            }
            if {$kind eq "coin"} {set last [dict get $s points]}
            if {$kind eq "door"} {set last [expr {[dict get $s locked] eq "yes"}]}
        }
        lappend table $code [dict get $o x] [dict get $o y] $moves $speed $range $last
        incr n
    }
    set out "# $n objects: kind x y moves speed range points-or-locked, 7 for each.\n"
    append out "set level_${id}_things {$table}\nset level_${id}_x 0\nset level_${id}_y 0\n"
    append out "proc level_${id}_where {i frame} {\n"
    append out "    global level_${id}_things level_${id}_x level_${id}_y\n"
    append out "    set b \[expr {\$i * 7}\]\n"
    append out "    set x \[expr {\[lindex \$level_${id}_things \[expr {\$b + 1}\]\] * 8}\]\n"
    append out "    set y \[expr {\[lindex \$level_${id}_things \[expr {\$b + 2}\]\] * 8}\]\n"
    append out "    set moves \[lindex \$level_${id}_things \[expr {\$b + 3}\]\]\n"
    append out "    set r \[expr {\[lindex \$level_${id}_things \[expr {\$b + 5}\]\] * 8}\]\n"
    append out "    if {\$moves > 0 && \$r > 0} {\n"
    append out "        set p \[expr {(\$frame % (\$r * 8) * \[lindex \$level_${id}_things \[expr {\$b + 4}\]\] / 2) % (\$r * 4)}\]\n"
    append out "        if {\$p < \$r * 2} {set off \[expr {\$p - \$r}\]} else {set off \[expr {\$r * 3 - \$p}\]}\n"
    append out "        if {\$moves == 1} {set x \[expr {\$x + \$off}\]} else {set y \[expr {\$y + \$off}\]}\n"
    append out "    }\n"
    append out "    set level_${id}_x \$x\n"
    append out "    set level_${id}_y \$y\n"
    append out "}\n"
    return $out
}

# Writes the export files. Gives the files it wrote; `notes` gets a line
# in plain words for each part that did not go in whole (see levels). The
# files have the places of the library of a game.tcl with no data lines
# and no paste.
proc gk::c64::export {} {
    variable notes {}
    gk::files::write build/sprites-c64.tcl [exportText]
    set out build/sprites-c64.tcl
    foreach part [levels] {
        gk::files::write [lindex $part 0] [lindex $part 1]
        lappend out [lindex $part 0]
    }
    return $out
}

# The names of the procs that start a line of TEXT.
proc gk::c64::procNames {text} {
    set out {}
    foreach {all name} [regexp -all -inline -line {^proc (\S+)} $text] {lappend out $name}
    return $out
}

# The text of the library of the project, as the build puts it before
# game.tcl: the sprites, the levels, the tunes (build/music-c64.tcl, from
# gk::tune::export), and the sound effects. Gives {text lines}. `notes`
# gets the parts that are not in it.
#
# A part whose proc is already defined in GAME (the text of game.tcl) is
# left out, so each proc is defined once. A game written before the
# library pastes the export lines into game.tcl, and it still builds. Each
# sprite and each level is a part, so a game with a paste of one of them
# still gets the others.
proc gk::c64::library {{game ""}} {
    variable notes {}
    set parts [list [exportText $game]]
    foreach part [levels $game] {lappend parts [lindex $part 1]}
    gk::tune::export
    lappend parts [gk::files::read build/music-c64.tcl]
    foreach rel [gk::files::assets sound] {
        set text [sound $rel]
        if {$text eq ""} continue
        gk::files::exportName sounds $rel
        lappend parts $text
    }
    set defined [procNames $game]
    set out "# The C64 library of the project, from gamekit. The build puts it before game.tcl.\n"
    foreach part $parts {
        set clash 0
        foreach name [procNames $part] {
            if {$name in $defined} {set clash 1}
        }
        if {!$clash} {append out $part "\n"}
    }
    return [list $out [llength [split $out \n]]]
}

# The text of the sound effect REL, as a proc sound_ID_play of the 6502
# subset. It sets voice 3 from the parameters of the file, and gates it on.
# A sound with sustain 0 falls to silence after its decay. A sound with a
# sustain above 0 goes on until the game gates the voice off, with
# `ztcl::board::sid gate 3 0`. The pitch sweep of the file is not in it.
# Gives "" for a sound that is not a SID sound.
proc gk::c64::sound {rel} {
    set d [gk::sound::load $rel]
    if {[dict get $d chip] ne "sid"} {return ""}
    set id [string map {- _} [file rootname [file tail $rel]]]
    regsub -all {[^A-Za-z0-9_]} $id _ id
    set v [gk::sound::value $d volume]
    set out "proc sound_${id}_play {} {\n"
    append out "    ztcl::board::sid volume $v\n"
    append out "    ztcl::board::sid wave 3 [gk::sound::value $d wave]\n"
    append out "    ztcl::board::sid pulse 3 [expr {int(round([gk::sound::value $d pw]))}]\n"
    append out "    ztcl::board::sid adsr 3 [gk::sound::value $d attack] [gk::sound::value $d decay] [gk::sound::value $d sustain] [gk::sound::value $d release]\n"
    append out "    ztcl::board::sid freq 3 [expr {int(round([gk::sound::value $d freq]))}]\n"
    append out "    ztcl::board::sid gate 3 1\n}\n"
    return $out
}

# 1 when a proc of the export of the level ID is in DEFINED.
proc gk::c64::levelDefined {id defined} {
    foreach p {show where color column frame free step play dirty place sprites things} {
        if {"level_${id}_$p" in $defined} {return 1}
    }
    return 0
}

# The parts of the level exports: a list of {file text}, one for each
# level that has a C64 character set and no proc in GAME, the text of
# game.tcl. The memory map of exportText gives the places. A level that is
# alone is at the addresses of the VIC-II. With more levels, or with data
# lines of game.tcl at those addresses, each level is in the RAM of the
# program and its show copies it (memory.tcl).
# `notes` gets a line in plain words for each part that did not go in
# whole: a level with no C64 character set, a level that does not fit, the
# cells of a level past the first screen, and a level that game.tcl has a
# paste of, when other levels show in its place.
proc gk::c64::levels {{game ""}} {
    variable notes
    variable mem
    set defined [procNames $game]
    set found {}
    set pasted {}
    foreach rel [gk::files::assets level] {
        set lname [file rootname [file tail $rel]]
        if {[levelDefined [procId $lname] $defined]} {
            lappend pasted $lname
            continue
        }
        if {[catch {gk::level::load $rel} d]} {
            lappend notes "The level $lname did not load: $d"
            continue
        }
        if {[catch {gk::sprite::chars [gk::level::tileset $d]} c] || !$c} {
            set ts [expr {[dict exists $d tileset] ? [dict get $d tileset] : ""}]
            lappend notes "The level $lname is not in the export: its tile set $ts is not a C64 character set."
            continue
        }
        lappend found $rel $d
    }
    set stored [expr {[llength $found] != 2 || ![memAloneFree [lindex $found 1]]}]
    set out {}
    foreach {rel d} $found {
        set lname [file rootname [file tail $rel]]
        set maze [expr {[dict get $d kind] eq "firstperson"}]
        set before $mem
        if {[catch {[expr {$maze ? "exportMaze" : "exportLevel"}] $rel $stored} text]} {
            # A level that is left out gives its memory back.
            set mem $before
            if {![string match "the level*" $text] && ![string match "the tile set*" $text]} {set text "the level $lname does not fit: $text"}
            lappend notes "[string toupper $text 0 0], so it is not in the export."
            continue
        }
        if {!$maze && ([dict get $d width] > 40 || [dict get $d height] > 25)} {
            lappend notes "The level $lname is [dict get $d width] x [dict get $d height] tiles: the export has its first screen, 40 x 25 from the top left."
        }
        gk::files::exportName seen $rel
        lappend out [list build/level-$lname-c64.tcl $text]
    }
    if {[llength $out]} {
        foreach lname $pasted {
            lappend notes "game.tcl has its own copy of the level $lname, which another level writes over when it shows: take the copy out of game.tcl, and Build puts the level in."
        }
    }
    return $out
}

# A file name made from the project name, for build/NAME.EXT: a name with
# no letter or digit of a-z or 0-9 gives "game".
proc gk::c64::fileStem {} {
    set name [string tolower [dict get [gk::files::project] name]]
    regsub -all {[^a-z0-9]+} $name - name
    set name [string trim $name -]
    expr {$name eq "" ? "game" : $name}
}

# The folders where an installed VICE keeps the ROMs of the C64: the
# share/vice/C64 of Homebrew and of the packages of Linux. gamekit ships
# no ROM: the ROMs of the C64 are the work of Commodore.
proc gk::c64::viceDirs {} {
    set out {/opt/homebrew/share/vice/C64 /usr/local/share/vice/C64 /usr/share/vice/C64 /usr/lib/vice/C64 /usr/lib64/vice/C64}
    set vice [auto_execok x64sc]
    if {$vice ne ""} {
        set prefix [file dirname [file dirname [file normalize [lindex $vice 0]]]]
        set out [linsert $out 0 [file join $prefix share vice C64]]
    }
    return $out
}

# The folder of the ROMs of the C64 machine: the setting `c64roms` of
# the grown-ups' menu, else the C64 folder of an installed VICE
# (viceDirs). Gives "" when no folder has the ROMs.
proc gk::c64::romdir {} {
    set dirs {}
    set own [gk::voice::setting c64roms]
    if {$own ne ""} {lappend dirs $own}
    lappend dirs {*}[viceDirs]
    foreach d $dirs {
        if {[llength [roms $d]] == 3} {return [file normalize $d]}
    }
    return ""
}

# The paths of the KERNAL, BASIC, and character ROMs of folder DIR: for
# each, the file of the C64 that VICE uses (kernal-901227-03,
# basic-901226-01, chargen-901225-01), else the first file by name that
# starts with kernal, basic, or chargen. Gives fewer than 3 paths when
# one is missing.
proc gk::c64::roms {dir} {
    set out {}
    foreach word {kernal basic chargen} part {901227-03 901226-01 901225-01} {
        set files [lsort [glob -nocomplain -directory $dir -types f -- $word*]]
        if {[llength $files] == 0} break
        set pick [lsearch -inline -glob $files *$part*]
        lappend out [expr {$pick ne "" ? $pick : [lindex $files 0]}]
    }
    return $out
}

# Opens the C64 machine with the ROMs of romdir, loads the .prg BYTES,
# and plays them (src/game/play.tcl).
proc gk::c64::play {bytes} {
    set dir [romdir]
    if {$dir eq ""} {
        error "I can't find the C64 ROMs. Install VICE (brew install vice), or a grown-up can pick the folder of the ROMs in the Grown-ups menu."
    }
    gk::play::start [list c64 {*}[roms $dir]] $bytes
}
