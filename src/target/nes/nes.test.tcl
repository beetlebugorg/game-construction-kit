# Tests of the NES game: the library of a project (build/nes-lib.tcl),
# the build of game.tcl to a .nes file, and runs in the NES simulator of
# ztcl (ztcl::nes::run): the PNG frames, the work of a frame, the writes
# to the PPU in the vblank, and the writes to the APU.
#
# The build and the runs need ztcl::nes: a ztcl program through
# GAMEKIT_ZTCL, until the ztcl inside gamekit has the module. Without it
# they give "skipped".
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

set ::gk::test::nes [gk::nes::available]

# The library of Lantern Keep: the procs of the level, the knight, and
# the tune, the CHR map, and the data at the top of the PRG ROM.
test nes-lib {
    gk::test::in [gk::test::project nes] {
        lassign [gk::nes::lib] text map
        set r {}
        foreach p {nes_wait level_keep_show level_keep_solid level_keep_open level_keep_key sprite_knight_show tune_keep_tick sound_coin_play} {
            lappend r [regexp "proc $p " $text]
        }
        lappend r [regexp {@} $text] [regexp {ztcl::board::data 0x[89A-F]} $text] [llength [lsearch -all $map spr*]] [lindex $map 0]
    }
} {1 1 1 1 1 1 1 1 0 1 4 {bg    1 tilesets/keep.tiles tile F (floor)}}

# The procs of the tiles in the simulator: a wall, the floor, a door,
# and the cells outside the map.
test nes-tile-solid {
    if {!$::gk::test::nes} {set r skipped} else {set r [gk::test::in [gk::test::project nes] {
        set game {puts "[level_keep_solid 0 0] [level_keep_solid 16 16] [level_keep_solid 120 40] [level_keep_solid -1 5] [level_keep_solid 5 300] [level_keep_tile 16 16] $level_keep_spawnx $level_keep_spawny"}
        set r [gk::nes::run 10 0 {} $game]
        list [dict get $r status] [string trim [dict get $r out]]
    }]}
    set r
} [expr {$::gk::test::nes ? {done {1 0 0 1 0 1 24 40}} : "skipped"}]

# An error of the compiler names its line in game.tcl.
test nes-build-error {
    if {!$::gk::test::nes} {set r skipped} else {set r [gk::test::in [gk::test::project nes] {
        catch {gk::nes::build "set x 1\nset y 2\nlsort \$x\n"} m
        string match "*line 3 of game.tcl*" $m
    }]}
    set r
} [expr {$::gk::test::nes ? 1 : "skipped"}]

# Lantern Keep builds to an NROM file (a header of 16 bytes, 32 KB of
# PRG ROM, 8 KB of CHR ROM) and runs: the knight walks right, then down
# to the wall, the frames change, no frame is late, each write to the PPU
# is in the vblank, and the tune writes the timer of its first note to
# pulse 1.
test nes-game-keep {
    if {!$::gk::test::nes} {set r skipped} else {set r [gk::test::in [gk::test::project nes] {
        lassign [gk::nes::build] rel size
        set pads [concat [lrepeat 30 0] [lrepeat 40 1] [lrepeat 40 4]]
        set r [gk::nes::run 140 $pads {20 69 139}]
        set a [gk::files::readBytes build/frame-20.png]
        set b [gk::files::readBytes build/frame-69.png]
        set c [gk::files::readBytes build/frame-139.png]
        set d [gk::tune::load music/keep.tune]
        set n [lindex [dict get [lindex [dict get $d tracks] 0] notes] 1]
        set timer [expr {int(round(1789773.0 / (16 * [gk::tune::hz $n])) - 1)}]
        set lo [lsearch -all -inline -index 1 [dict get $r apu] 2]
        list $rel $size [dict get $r status] [expr {$a ne $b && $b ne $c}] [dict get $r late] [dict get $r bad_writes] \
            [expr {[dict get $r work_max] < 29780}] [expr {[dict get $r vblank_max] < 2273}] [lindex $lo 0 2] [expr {$timer & 255}]
    }]}
    set r
} [expr {$::gk::test::nes ? [list build/lantern-keep.nes 40976 limit 1 0 0 1 1 [expr {(int(round(1789773.0 / (16 * 659.2551))) - 1) & 255}] [expr {(int(round(1789773.0 / (16 * 659.2551))) - 1) & 255}]] : "skipped"}]

# The locked door between the 2 screens of Lantern Keep (door 0, at the
# tiles 31 and 32 of row 16): solid until it opens, then the floor. The
# open cell shows at once through the update list, and again on each
# screen after level_keep_show, with no write outside the vblank.
test nes-door-open {
    if {!$::gk::test::nes} {set r skipped} else {set r [gk::test::in [gk::test::project nes] {
        set say "puts \"\[level_keep_doorAt 250 130\] \[level_keep_solid 250 130\] \[level_keep_solid 257 130\] \[level_keep_tile 250 130\]\"\n"
        set wait "for {set i 0} {\$i < 30} {incr i} {nes_wait}\n"
        set game "level_keep_show 0\n$say${wait}puts \"\[level_keep_open 0\] \[level_keep_open 0\] \[level_keep_open 9\]\"\n$say$wait"
        append game "level_keep_show 1\n${wait}level_keep_show 0\nwhile {1} {nes_wait}\n"
        set r [gk::nes::run 140 0 {25 45 139} $game]
        set a [gk::files::readBytes build/frame-25.png]
        set b [gk::files::readBytes build/frame-45.png]
        set c [gk::files::readBytes build/frame-139.png]
        list [split [string trim [dict get $r out]] \n] [expr {$a ne $b}] [expr {$b eq $c}] [dict get $r bad_writes] [expr {[dict get $r vblank_max] < 2273}]
    }]}
    set r
} [expr {$::gk::test::nes ? {{{0 1 1 5} {1 0 0} {-1 0 0 1}} 1 1 0 1} : "skipped"}]

# The pad from the first screen of Lantern Keep to the lantern: the key
# of the first screen, its locked door, the second screen, its key and
# its locked door, the lantern, and Start for a new game. The pads are
# {frames buttons ...}. No frame is late.
test nes-game-whole {
    if {!$::gk::test::nes} {set r skipped} else {set r [gk::test::in [gk::test::project nes] {
        set pads {}
        foreach {n b} {20 0 9 8 156 1 88 4 300 1 24 4 24 8 169 2 88 8 140 1 90 0 2 16 40 0} {lappend pads {*}[lrepeat $n $b]}
        set text [gk::files::read game.tcl]
        foreach {line say} {
            "    set screen \$s\n" {"screen $s"}
            "    level_keep_open \$door\n" {"door $door"}
            "    incr keys\n" {"key $i"}
            "    set won 1\n" {"lantern"}
        } {
            if {[string first $line $text] < 0} {error "game.tcl has no line $line"}
            set text [string map [list $line "${line}puts $say\n"] $text]
        }
        set r [gk::nes::run [llength $pads] $pads {} $text]
        list [split [string trim [dict get $r out]] \n] [dict get $r late] [dict get $r bad_writes]
    }]}
    set r
} [expr {$::gk::test::nes ? {{{screen 0} {key 0} {door 0} {screen 1} {key 1} {door 1} lantern {screen 0}} 0 0} : "skipped"}]

# With no key in the hand the locked door stops the knight on the first
# screen.
test nes-game-locked {
    if {!$::gk::test::nes} {set r skipped} else {set r [gk::test::in [gk::test::project nes] {
        set pads {}
        foreach {n b} {20 0 35 1 100 4 160 1} {lappend pads {*}[lrepeat $n $b]}
        set text [string map [list "    set screen \$s\n" "    set screen \$s\nputs \"screen \$s\"\n"] [gk::files::read game.tcl]]
        set r [gk::nes::run [llength $pads] $pads {} $text]
        string trim [dict get $r out]
    }]}
    set r
} [expr {$::gk::test::nes ? "screen 0" : "skipped"}]

# A level whose doors are unlocked and whose keys are gone still builds
# with the same game.tcl, and a door past the limits gives a note.
test nes-doors-changed {
    gk::test::in [gk::test::project nes] {
        set d [gk::level::load levels/keep.level]
        dict set d objects {{id 1 kind spawn x 3 y 5} {id 2 kind door x 31 y 16 props {locked no}}}
        gk::level::save levels/keep.level $d
        lassign [gk::nes::lib] text
        set r [list [regexp {proc level_keep_doorAt \{px py\} \{return -1\}} $text] [regexp {set level_keep_keys 0} $text] $gk::nes::notes]
        if {$::gk::test::nes} {gk::nes::build}
        dict set d objects {{id 1 kind spawn x 3 y 5} {id 2 kind door x 2 y 2 w 5 h 4 props {locked yes}}}
        gk::level::save levels/keep.level $d
        gk::nes::lib
        lappend r $gk::nes::notes
    }
} {1 1 {} {{The door #2 of the level The Keep is not locked in the NES game: it has 20 tiles, and a locked door has at most 16.}}}

# The preview shows the knight: the key and the lantern are types of
# objects of the level.
test nes-preview-player {
    gk::test::in [gk::test::project nes] {
        gk::nes::playerFirst [gk::level::load levels/keep.level]
    }
} {sprites/knight.sprite sprites/key.sprite sprites/lantern.sprite}

# A side level of 128 x 14 tiles: a scroll to the right to pixel 720 (past
# the 64 columns of the 2 nametables), then to the left to 300, writes
# one column a frame through the update list. Each frame is then the
# same picture as the level shown at that pixel from the start, with its
# attribute bytes, and the writes fit in the vblank.
proc gk::test::sideLevel {} {
    set lv [gk::level::new side 128 14]
    dict set lv name Hills
    dict set lv tileset keep
    set rows {}
    for {set y 0} {$y < 14} {incr y} {
        set r ""
        for {set x 0} {$x < 128} {incr x} {
            if {$y >= 12} {
                append r W
            } elseif {$x % 9 == 0 && $y >= 12 - ($x / 9) % 5} {
                append r T
            } elseif {$y == 2 && $x % 13 < 3} {
                append r D
            } else {
                append r .
            }
        }
        lappend rows $r
    }
    dict set lv layers [dict create ground $rows]
    dict set lv objects {{id 1 kind spawn x 2 y 10}}
    for {set x 0} {$x < 128} {incr x 2} {set lv [gk::level::setArea $lv $x 12 [expr {($x / 2) % 4}]]}
    gk::level::save levels/hills.level $lv
}

test nes-side-scroll {
    if {!$::gk::test::nes} {set r skipped} else {set r [gk::test::in [gk::test::project nes] {
        gk::test::sideLevel
        set out {}
        foreach {steps back want} {240 0 720 240 140 300} {
            set game "set px 0\nlevel_hills_show 0\n"
            append game "for {set i 0} {\$i < $steps} {incr i} {\n    set px \[level_hills_scroll \[expr {\$px + 3}\]\]\n    nes_wait\n}\n"
            append game "for {set i 0} {\$i < $back} {incr i} {\n    set px \[level_hills_scroll \[expr {\$px - 3}\]\]\n    nes_wait\n}\n"
            append game "for {set i 0} {\$i < 30} {incr i} {\n    set px \[level_hills_scroll \$px\]\n    nes_wait\n}\nputs \$px\nwhile {1} {nes_wait}\n"
            set frames [expr {$steps + $back + 80}]
            set r [gk::nes::run $frames 0 [expr {$frames - 1}] $game]
            set a [gk::files::readBytes build/frame-[expr {$frames - 1}].png]
            set r2 [gk::nes::run 30 0 29 "level_hills_show $want\nwhile {1} {nes_wait}\n"]
            set b [gk::files::readBytes build/frame-29.png]
            lappend out [string trim [dict get $r out]] [expr {$a eq $b}] [dict get $r late] [dict get $r bad_writes] [expr {[dict get $r vblank_max] < 2273}]
        }
        set out
    }]}
    set r
} [expr {$::gk::test::nes ? {720 1 0 0 1 300 1 0 0 1} : "skipped"}]

# The parts that are not in the NES game get a line in plain words: a
# first person level, a level of a C64 tile set, and a C64 sprite. A
# newline in the name of a level stays in the comment of the library.
test nes-lib-notes {
    gk::test::in [gk::test::project nes] {
        set fp [gk::level::new firstperson 8 8]
        dict set fp tileset keep
        gk::level::save levels/fp.level $fp
        set d [gk::level::load levels/keep.level]
        dict set d name "Keep\nputs hi"
        gk::level::save levels/keep.level $d
        set s [gk::sprite::new c64multi]
        gk::sprite::save sprites/bee.sprite $s
        lassign [gk::nes::lib] text
        list [lsort $gk::nes::notes] [llength [lsearch -all [split $text \n] "puts hi*"]]
    }
} {{{The level fp is not in the NES game: first person levels play on the C64 only for now.} {The sprite bee is not in the NES game: it is a C64 sprite.}} 0}

# A spawn left of the map is at the edge of the preview, with a note: the
# export gives the x of the sprite as a byte, so -40 was an error.
test nes-spawn-outside-preview {
    gk::test::in [gk::test::project nes] {
        set d [gk::level::load levels/keep.level]
        set objs {}
        foreach o [dict get $d objects] {
            if {[dict get $o kind] eq "spawn"} {dict set o x -5}
            lappend objs $o
        }
        dict set d objects $objs
        gk::level::save levels/keep.level $d
        set r [catch {gk::nes::export} m]
        list $r [string match "*The spawn of the level keep is outside the preview screen*" $m]
    }
} {0 1}

# A NES sprite of 8 x 8 uses its one tile for the metasprite: no tile of
# the sprite past its own frame.
test nes-sprite-one-tile {
    gk::test::in [gk::test::project nes] {
        foreach rel [gk::files::assets sprite] {file delete [gk::files::abs $rel]}
        set s [gk::sprite::new nes]
        dict set s frames [list [lrepeat 8 [string repeat 0 8]]]
        gk::sprite::save sprites/dot.sprite $s
        gk::nes::chr
        set sprite [lindex [gk::nes::screen] 2]
        llength [lsort -unique $sprite]
    }
} 1

# A tile set that starts past tile 255 gives a note: the NES addresses
# 256 tiles, and the cells of the level would show other tiles.
test nes-tile-past-256 {
    gk::test::in [gk::test::project nes] {
        gk::nes::chr
        dict set gk::nes::base tilesets/keep.tiles 300
        gk::nes::screen
        string match "*uses tiles past 256*" $gk::nes::screenNotes
    }
} 1
