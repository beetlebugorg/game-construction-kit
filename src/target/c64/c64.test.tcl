# The tests of the C64 exports on the C64 machine (VICE x64sc): each
# export goes into a game script, the build makes the .prg file, and the
# machine boots it. A test then reads the picture of the machine and
# finds the color of the C64 palette nearest to a pixel, so it checks
# what a person sees on the screen. The picture is 384 x 272 pixels and
# the screen of 40 x 25 characters starts at pixel 32, 35.
#
# The tests need a ztcl::c64 with `ztcl::board::data` (a newer ztcl
# through GAMEKIT_ZTCL) and the ROMs of the C64: without them they give
# "skipped". No test turns the sound on.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

# 1 when the ztcl::c64 of the backend has `ztcl::board::data`: an older
# ztcl rejects the command by name. Any other error of the probe is a
# fault of the run, so the tests run and fail on it.
proc gk::test::hasData {} {
    if {[catch {gk::c64::run 100000 "ztcl::board::data 0xC000 {1 2 3 4}\nputs ok"} m]} {
        return [expr {![string match "*not a command*" $m] && ![string match "*unknown*" $m]}]
    }
    return 1
}

set ::gk::test::vice [expr {"c64" in [gamekit::machine kinds] && [gk::c64::romdir] ne ""
    && [gk::c64::available] && [gk::test::hasData]}]

# Builds SCRIPT as the game of the project, boots it on the C64 machine,
# and runs N frames. The caller closes the machine.
proc gk::test::boot {script n} {
    set main [dict get [gk::files::project] main]
    set old [gk::files::read $main]
    gk::files::write $main $script
    try {
        set rel [lindex [gk::c64::build] 0]
    } finally {
        gk::files::write $main $old
    }
    set f [open [gk::files::abs $rel] rb]
    set bytes [read $f]
    close $f
    gamekit::machine open c64 {*}[gk::c64::roms [gk::c64::romdir]]
    gamekit::machine pad 1 {}
    gamekit::machine load $bytes
    gamekit::machine run $n
}

# The colors of the picture of the machine. Its PAL picture mixes each
# pixel with its neighbors, and each line with the line above, so the
# test measures them: a program shows a block of 5 x 4 characters of
# each of the 16 colors (the reverse space, 160, in the color RAM of
# each), and the middle of each block, the mean of 2 lines, is its color.
proc gk::test::calibrate {} {
    variable vicePalette
    if {[info exists vicePalette]} return
    set s "for {set i 0} {\$i < 16} {incr i} {\n"
    append s "    set c \[expr {(\$i & 7) * 5 + (\$i >> 3) * 240 + 320}\]\n"
    append s "    for {set r 0} {\$r < 4} {incr r} {\n"
    append s "        ztcl::board::fill \[expr {1024 + \$c + \$r * 40}\] 5 160\n"
    append s "        ztcl::board::fill \[expr {-10240 + \$c + \$r * 40}\] 5 \$i\n"
    append s "    }\n}\nztcl::board::poke 0xD021 0\nwhile {1} {}\n"
    boot $s 200
    set vicePalette {}
    for {set i 0} {$i < 16} {incr i} {
        lappend vicePalette [mean [expr {32 + (($i & 7) * 5 + 2) * 8 + 4}] [expr {35 + (8 + ($i >> 3) * 6) * 8 + 12}]]
    }
    gamekit::machine close
}

# The mean color of the pixels X Y and X Y+1 of the picture.
proc gk::test::mean {x y} {
    if {"gk_test_c64" ni [image names]} {image create photo gk_test_c64}
    gamekit::machine show gk_test_c64
    lassign [gk_test_c64 get $x $y] r0 g0 b0
    lassign [gk_test_c64 get $x [expr {$y + 1}]] r1 g1 b1
    list [expr {($r0 + $r1) / 2}] [expr {($g0 + $g1) / 2}] [expr {($b0 + $b1) / 2}]
}

# The index of the C64 color nearest to the pixel X Y of the picture.
proc gk::test::grab {x y} {
    variable vicePalette
    lassign [mean $x $y] r g b
    set best 0
    set bestd 1e9
    set i 0
    foreach c $vicePalette {
        lassign $c pr pg pb
        set dist [expr {($r - $pr) ** 2 + ($g - $pg) ** 2 + ($b - $pb) ** 2}]
        if {$dist < $bestd} {set best $i; set bestd $dist}
        incr i
    }
    return $best
}

# The color of the pixel DX DY in the character CX CY of the screen.
proc gk::test::cell {cx cy {dx 0} {dy 0}} {
    grab [expr {32 + $cx * 8 + $dx}] [expr {35 + $cy * 8 + $dy}]
}

# A level from the character set of the test of chars (brick A in color
# 2, sky B), with a ground row and a block.
proc gk::test::charLevel {kind} {
    gk::sprite::save tilesets/chars.tiles [dict create target c64 mode chars palette {0 11 12} tiles [list \
        [dict create key A name brick solid 1 color 2 rows {3333 3113 3113 3333 1331 1221 1331 3333}] \
        [dict create key B name sky solid 0 color 6 rows [lrepeat 8 0000]]]]
    set d [gk::level::new $kind 40 25]
    dict set d tileset chars
    set l [lindex [gk::level::layerNames $d] 0]
    dict set d layers $l [lrepeat 25 [string repeat B 40]]
    set d [gk::level::box $d $l 0 24 39 24 A 1]
    set d [gk::level::box $d $l 5 10 12 12 A 1]
    return $d
}

# A side level with the sprites: $D018 = 18 puts the screen at $C400 and
# the characters at $C800 in bank 3. The brick is red (2) with its gray
# (11), the sky is the background (0), and the beetle (sprite color 5)
# shows at the place of the enemy at frame 0, from level_side_where: 4
# tiles (its range) to the left of its cell 20, 5.
test c64-vice-side {
    if {!$::gk::test::vice} {
        set r skipped
    } else {
        gk::test::calibrate
        set d [gk::test::charLevel side]
        set d [gk::level::place $d enemy "" 1 20 5]
        gk::level::save levels/side.level $d
        set script "[gk::c64::exportLevel levels/side.level]\n[gk::c64::exportText]\n"
        append script "level_side_show\nlevel_side_where 0 0\nsprite_beetle_show 0 0 \$level_side_x \$level_side_y\nwhile {1} {}\n"
        gk::test::boot $script 300
        set r [list [expr {[gamekit::machine peek 0xD018] & 254}] [gk::test::cell 1 24 1 1] [gk::test::cell 6 11 3 1] \
            [gk::test::cell 6 11 1 1] [gk::test::cell 30 3]]
        set colors {}
        for {set y 0} {$y < 21} {incr y} {
            for {set x 0} {$x < 24} {incr x 2} {lappend colors [gk::test::cell 16 5 $x $y]}
        }
        lappend r [expr {5 in $colors}]
        gamekit::machine close
        file delete [gk::files::abs levels/side.level] [gk::files::abs tilesets/chars.tiles]
    }
    set r
} [expr {$::gk::test::vice ? {18 2 11 2 0 1} : "skipped"}]

# A top-down level shows the same way.
test c64-vice-topdown {
    if {!$::gk::test::vice} {
        set r skipped
    } else {
        gk::test::calibrate
        gk::level::save levels/top.level [gk::test::charLevel topdown]
        gk::test::boot "[gk::c64::exportLevel levels/top.level]\nlevel_top_show\nwhile {1} {}\n" 300
        set r [list [gk::test::cell 39 24 1 1] [gk::test::cell 12 10 1 1] [gk::test::cell 13 10 1 1] [gk::test::cell 5 12 3 1]]
        gamekit::machine close
        file delete [gk::files::abs levels/top.level] [gk::files::abs tilesets/chars.tiles]
    }
    set r
} [expr {$::gk::test::vice ? {2 2 0 11} : "skipped"}]

# A tune of the music export plays on the SID: the samples of a frame
# have a peak. The sound of the machine stays off.
test c64-vice-music {
    if {!$::gk::test::vice} {
        set r skipped
    } else {
        gk::test::calibrate
        set d [gk::tune::make sid calm]
        lassign [gk::tune::exportC64 $d calm] text
        gk::test::boot "$text\ntune_calm_setup\nwhile {1} {tune_calm_play}\n" 150
        set peak 0
        for {set i 0} {$i < 25} {incr i} {
            gamekit::machine run 2
            set peak [expr {max($peak, [dict get [gamekit::machine info] peak])}]
        }
        gamekit::machine close
        set r [expr {$peak > 1000}]
    }
    set r
} [expr {$::gk::test::vice ? 1 : "skipped"}]

# The first person view of the Star Maze: the ceiling is the background,
# the floor is the first shared color, and the middle row has walls in
# the colors of their tiles. Right on the joystick turns the view: the
# loop counts the frames it draws at $0002, 20 or more in 2 seconds.
test c64-vice-maze {
    if {!$::gk::test::vice} {
        set r skipped
    } else {
        gk::test::calibrate
        set dir [gk::test::project maze]
        gk::test::in $dir {
            set ts [gk::level::tileset [gk::level::load levels/maze.level]]
            lassign [lmap n [dict get $ts palette] {gk::sprite::num $n}] bg mc1
            set walls [lmap t [dict get $ts tiles] {expr {[gk::sprite::num [dict get $t color]] & 7}}]
            gk::test::boot "level_maze_show\nset n 0\nwhile {1} {\n    if {\[level_maze_step\]} {level_maze_frame; incr n; ztcl::board::poke 2 \$n}\n}\n" 300
            set r [list [expr {[gk::test::cell 25 0 1 1] == $bg}] [expr {[gk::test::cell 20 24] == $mc1}]]
            set mid {}
            for {set c 0} {$c < 40} {incr c} {
                for {set x 0} {$x < 8} {incr x 2} {lappend mid [gk::test::cell $c 12 $x 3]}
            }
            lappend r [expr {[llength [lmap k [lsort -unique $mid] {expr {$k in $walls ? $k : [continue]}}]] > 0}]
            set before [dict get [gamekit::machine info] checksum]
            set n0 [gamekit::machine peek 2]
            gamekit::machine pad 1 right
            gamekit::machine run 100
            set n [expr {([gamekit::machine peek 2] - $n0) & 255}]
            puts stderr "c64-vice-maze: $n frames of a turn in 100 frames of the C64"
            lappend r [expr {[dict get [gamekit::machine info] checksum] != $before}] [expr {$n >= 20}]
            gamekit::machine close
        }
    }
    set r
} [expr {$::gk::test::vice ? {1 1 1 1 1} : "skipped"}]

# A room of blue walls for the objects of the first person view: the
# start at 1, 2 looking east, a coin ahead at 6, 2, the key at 9, 3, a locked door in
# the wall of row 4, and a ghost that walks below it.
proc gk::test::room {} {
    set d [gk::level::new firstperson 12 9]
    dict set d tileset walls
    set rows {}
    for {set y 0} {$y < 9} {incr y} {
        lappend rows [expr {$y == 0 || $y == 8 ? [string repeat B 12] : "B[string repeat . 10]B"}]
    }
    lset rows 4 BBBBBB.BBBBB
    dict set d layers walls $rows
    dict set d objects {{id 1 kind spawn x 1 y 2 props {dir east}} {id 2 kind coin x 6 y 2 props {points 10}}
        {id 3 kind key type key x 9 y 3} {id 4 kind door x 6 y 4 props {locked yes}}
        {id 5 kind enemy type ghost x 3 y 6 props {speed 1 moves walk range 2}}}
    return $d
}

# The objects in the 6502 simulator: a step onto the coin adds its
# points, the locked door stays shut until the key, then opens, and the
# ghost sends the player back to the start.
test c64-maze-things {
    if {[catch {gk::c64::run 100000 "ztcl::board::data 0xC000 {1 2 3 4}\nputs ok"}]} {
        set r skipped
    } else {
        set dir [gk::test::project maze]
        gk::test::in $dir {
            gk::level::save levels/room.level [gk::test::room]
            set text [gk::c64::exportMaze levels/room.level]
            append text {
level_room_show
set a [ztcl::board::peek 0xD015]
set l_room_px 104
level_room_dirty
set b [level_room_things]
set shut [level_room_free 104 72]
set l_room_px 152
set l_room_py 56
level_room_things
set open [level_room_free 104 72]
set l_room_px 56
set l_room_py 104
set c [level_room_things]
puts "$a $b $l_room_score $l_room_kind(0) $shut $l_room_key $open [ztcl::board::peek [expr {20480 + 4 * 16 + 6}]] $c $l_room_px $l_room_py"
}
            set r [string trim [dict get [gk::c64::run 20000000 $text] out]]
        }
    }
    set r
} [expr {[catch {gk::c64::run 100000 "ztcl::board::data 0xC000 {1 2 3 4}\nputs ok"}] ? "skipped" : "3 1 10 0 0 1 1 0 2 24 40"}]

# The objects on the C64 machine: the coin is a yellow sprite (7) in the
# middle of the view, in front of a blue wall, and a walk forward picks
# it up, so its sprite goes.
test c64-vice-maze-things {
    if {!$::gk::test::vice} {
        set r skipped
    } else {
        gk::test::calibrate
        set dir [gk::test::project maze]
        gk::test::in $dir {
            gk::level::save levels/room.level [gk::test::room]
            gk::test::boot "level_room_play\n" 300
            set on [gamekit::machine peek 0xD015]
            set x [expr {[gamekit::machine peek 0xD000] - 24 + 12 + 32}]
            set y [expr {[gamekit::machine peek 0xD001] - 50 + 10 + 35}]
            set r [list [expr {$on & 1}] [gk::test::grab $x $y]]
            gamekit::machine pad 1 up
            gamekit::machine run 300
            lappend r [expr {[gamekit::machine peek 0xD015] & 1}]
            gamekit::machine close
        }
    }
    set r
} [expr {$::gk::test::vice ? {1 7 0} : "skipped"}]

# A first person level with no object but the start builds and shows.
test c64-maze-no-things {
    if {[catch {gk::c64::run 100000 "ztcl::board::data 0xC000 {1 2 3 4}\nputs ok"}]} {
        set r skipped
    } else {
        set dir [gk::test::project maze]
        gk::test::in $dir {
            set d [gk::test::room]
            dict set d objects {{id 1 kind spawn x 1 y 2 props {dir east}}}
            gk::level::save levels/room.level $d
            set text "[gk::c64::exportMaze levels/room.level]\nlevel_room_show\nputs \"\$l_room_n \[ztcl::board::peek 0xD015\]\"\n"
            set r [string trim [dict get [gk::c64::run 20000000 $text] out]]
        }
    }
    set r
} [expr {[catch {gk::c64::run 100000 "ztcl::board::data 0xC000 {1 2 3 4}\nputs ok"}] ? "skipped" : "0 0"}]

# The parts that are not in the C64 export get a line in plain words: a
# level of a tile set that is not a character set, a level past the
# first screen, a first person level past 16 x 16, and the frames past
# 16. The star has 14 of the 16 frames here, so the maze has no frame for
# its coin and is left out, as in the build. The other level goes in.
test c64-export-notes {
    gk::test::in [gk::test::project maze] {
        set m [gk::level::load levels/maze.level]
        lassign [gk::level::resize $m 20 15] big
        gk::level::save levels/big.level $big
        set w [gk::level::new side 48 14]
        dict set w tileset walls
        gk::level::save levels/wide.level $w
        set k [gk::level::new side 10 10]
        dict set k tileset nothere
        gk::level::save levels/lost.level $k
        set s [gk::sprite::load sprites/star.sprite]
        set f [lindex [gk::sprite::frames $s] 0]
        gk::sprite::save sprites/star.sprite [gk::sprite::withFrames $s [lrepeat 20 $f]]
        set files [gk::c64::export]
        list $files [lsort $gk::c64::notes]
    }
} {{build/sprites-c64.tcl build/level-wide-c64.tcl} {{The C64 sprites have room for 16 frames: 6 frames are not in the export.} {The level big is 20 x 15 cells: the C64 first person view takes at most 16 x 16, so it is not in the export.} {The level lost is not in the export: its tile set nothere is not a C64 character set.} {The level maze has no room for the picture of its coin: the C64 has 16 sprite frames in all, so it is not in the export.} {The level wide is 48 x 14 tiles: the export has its first screen, 40 x 25 from the top left.}}}

# The C64 build puts the library of the project before game.tcl: the
# sprites, the levels, the tunes, and the sound effects, so the game calls
# their procs with no paste.
test c64-library-in-build {
    gk::test::in [gk::test::project c64] {
        gk::sound::save sounds/beep.sound [gk::sound::new sid]
        lassign [gk::c64::script] text n
        list [string match "*proc sound_beep_play*" $text] [string match "*proc sprite_*_show*" $text] [string match "*The tunes of the project*" $text] [expr {$n > 0}]
    }
} {1 1 1 1}

# A syntax error of game.tcl names game.tcl and its line, not the line of
# the library.
test c64-build-error-names-game {
    if {[gk::c64::backend] eq ""} {
        set r skipped
    } else {
        set r [gk::test::in [gk::test::project c64] {
            gk::files::write [dict get [gk::files::project] main] "puts \[unclosed\n"
            catch {gk::c64::build} m
            string match "*line 1 of game.tcl*" $m
        }]
    }
    set r
} [expr {[gk::c64::backend] eq "" ? "skipped" : 1}]

# A sound effect is a proc that sets voice 3 and gates it on, with the
# values of the file.
test c64-sound-proc {
    gk::test::in [gk::test::project c64] {
        gk::sound::save sounds/beep.sound [gk::sound::new sid]
        set t [gk::c64::sound sounds/beep.sound]
        list [string match "proc sound_beep_play \{\} \{*" $t] [string match "*ztcl::board::sid gate 3 1*" $t]
    }
} {1 1}

# The ranges of the `ztcl::board::data` lines of TEXT that overlap.
proc gk::test::overlaps {text} {
    set ranges {}
    foreach {all addr bytes} [regexp -all -inline {ztcl::board::data (0x\S+) \{([^\}]*)\}} $text] {
        lappend ranges [list [expr {$addr + 0}] [expr {$addr + [llength $bytes]}]]
    }
    set end 0
    set out {}
    foreach r [lsort -integer -index 0 $ranges] {
        if {[lindex $r 0] < $end} {lappend out $r}
        set end [expr {max($end, [lindex $r 1])}]
    }
    return $out
}

# A maze project with the room as a second first person level, and two
# side levels.
proc gk::test::manyLevels {} {
    set dir [project maze]
    in $dir {
        gk::level::save levels/room.level [gk::test::room]
        gk::level::save levels/side.level [gk::test::charLevel side]
        set d [gk::test::charLevel side]
        gk::level::save levels/side2.level [gk::level::box $d [lindex [gk::level::layerNames $d] 0] 0 3 39 3 A 1]
    }
    return $dir
}

# Levels of one kind in one project share no address (#5): the data lines
# of the library do not overlap, all the levels are in it, and the
# tables of the first person levels are in it once. The files of the
# export have the same text as the library.
test c64-levels-share-no-address {
    gk::test::in [gk::test::manyLevels] {
        set text [lindex [gk::c64::library] 0]
        set shows [lsort [regexp -all -inline {proc level_\w+_show} $text]]
        set notes $gk::c64::notes
        set same 1
        foreach rel [lsearch -all -inline -not [gk::c64::export] *sprites*] {
            if {[string first [string trim [gk::files::read $rel]] $text] < 0} {set same 0}
        }
        list [gk::test::overlaps $text] $shows $notes $same
    }
} {{} {{proc level_maze_show} {proc level_room_show} {proc level_side2_show} {proc level_side_show}} {} 1}

# A level that is alone stays at the addresses of the VIC-II with no copy.
test c64-level-alone-no-copy {
    gk::test::in [gk::test::project maze] {
        set text [lindex [gk::c64::library] 0]
        list [string match "*ztcl::board::copy*" $text] [string match "*ztcl::board::data 0xC800 *" $text] [gk::test::overlaps $text]
    }
} {0 1 {}}

# Two first person levels and two side levels build into one game, and
# each show draws the same characters and screen as the level alone, also
# after the other levels: `sum` hashes the screen and the characters.
test c64-levels-show-in-turn {
    if {[catch {gk::c64::run 100000 "ztcl::board::data 0xC000 {1 2 3 4}\nputs ok"}]} {
        set r skipped
    } else {
        set sum {
proc sum {} {
    set a 0
    for {set i 0} {$i < 1000} {incr i} {set a [expr {($a * 3 + [ztcl::board::peek [expr {-15360 + $i}]]) & 8191}]}
    for {set i 0} {$i < 16} {incr i} {set a [expr {($a * 3 + [ztcl::board::peek [expr {-14336 + $i}]]) & 8191}]}
    puts -nonewline "$a "
}
}
        set r [gk::test::in [gk::test::manyLevels] {
            set alone {}
            foreach {name proc} {maze exportMaze room exportMaze side exportLevel side2 exportLevel} {
                set s "[gk::c64::$proc levels/$name.level]$sum\nlevel_${name}_show\nsum\n"
                dict set alone $name [string trim [dict get [gk::c64::run 40000000 $s] out]]
            }
            set order {maze room side maze side2 room side}
            set s "$sum\n[join [lmap n $order {string cat level_${n}_show\nsum}] \n]\n"
            gk::files::write game.tcl $s
            gk::c64::build
            set got [string trim [dict get [gk::c64::run 80000000] out]]
            list [expr {$got eq [lmap n $order {dict get $alone $n}]}] [llength [lsort -unique $got]]
        }]
    }
    set r
} [expr {[catch {gk::c64::run 100000 "ztcl::board::data 0xC000 {1 2 3 4}\nputs ok"}] ? "skipped" : "1 4"}]

# A game with a paste of one sprite and one level still gets the others,
# at addresses that are clear of the paste, and a note names the level.
test c64-library-part-of-paste {
    gk::test::in [gk::test::manyLevels] {
        set lib [lindex [gk::c64::library] 0]
        regexp {# ghost frame 0.*?\nproc sprite_ghost_show.*?\n\}\n} $lib ghost
        set game "$ghost[gk::c64::exportLevel levels/side.level]\n"
        lassign [gk::c64::library $game] text
        list [gk::test::overlaps "$text$game"] [regexp -all {proc sprite_ghost_show} $text] [regexp -all {proc sprite_(key|star)_show} $text] \
            [lsort [regexp -all -inline {proc level_\w+_show} $text]] [llength $gk::c64::notes] [string match "*copy of the level side,*" $gk::c64::notes]
    }
} {{} 0 2 {{proc level_maze_show} {proc level_room_show} {proc level_side2_show}} 1 1}

# A level past the memory of the C64 is left out with a note, and the
# library still has the others.
test c64-levels-no-memory {
    gk::test::in [gk::test::project c64] {
        set d [gk::test::charLevel side]
        for {set i 10} {$i < 45} {incr i} {gk::level::save levels/s$i.level $d}
        set text [lindex [gk::c64::library] 0]
        set n [regexp -all {proc level_s\d+_show} $text]
        list [gk::test::overlaps $text] [expr {$n > 20 && $n < 35}] [llength [lsearch -all $gk::c64::notes "The level s* does not fit: the C64 has no memory left for it, so it is not in the export."]] [expr {35 - $n}]
    }
} {{} 1 7 7}
