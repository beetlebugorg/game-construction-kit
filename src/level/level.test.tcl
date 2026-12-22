# Tests of the level model (src/level/model.tcl) and the level editor:
# the "point at it" query, the checks, and the clicks of the canvas.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later


test level-hit-tile {
    set d [gk::level::load levels/garden-1.level]
    set s [gk::level::hit $d 5 11]
    list [dict get $s what] [dict get $s layer] [dict get $s tile] [dict get $s tilename] [dict get $s solid] [dict get $s run]
} {tile ground G grass 1 {0 17}}

test level-hit-object {
    set d [gk::level::load levels/garden-1.level]
    set s [gk::level::hit $d 19 8]
    list [dict get $s what] [dict get $s object id] [dict get $s object kind] [dict get $s object w]
} {object 3 platform 3}

test level-hit-no-objects {
    set d [gk::level::load levels/garden-1.level]
    dict get [gk::level::hit $d 19 8 "" 0] what
} tile

test level-hit-back-layer {
    set d [gk::level::load levels/garden-1.level]
    set s [gk::level::hit $d 7 6]
    list [dict get $s layer] [dict get $s tilename]
} {back stem}

test level-hit-outside {
    dict get [gk::level::hit [gk::level::load levels/garden-1.level] 99 2] what
} outside

test level-describe {
    gk::level::describe [gk::level::hit [gk::level::load levels/garden-1.level] 5 11]
} {tile 'G' grass, solid on layer ground at (5,11), run x 0 to 17}

test level-topdown-room {
    gk::test::in $gk::test::nesdir {
        set d [gk::level::load levels/keep.level]
        set s [gk::level::hit $d 20 3]
        list [dict get $s what] [dict get $s room] [dict get $s roomcell] [dict get $s exits] [dict get $s object type]
    }
} {object {1 0} {4 3} {west {0 0}} key}

test level-check-good {
    list [gk::level::check [gk::level::load levels/garden-1.level]] \
        [gk::test::in $gk::test::nesdir {gk::level::check [gk::level::load levels/keep.level]}]
} {{} {}}

test level-check-bad {
    set d [gk::level::load levels/garden-1.level]
    set rows [dict get $d layers ground]
    lset rows 0 [string range [lindex $rows 0] 1 end]
    lset rows 1 [string replace [lindex $rows 1] 0 0 Z]
    dict set d layers ground $rows
    dict set d objects [concat [dict get $d objects] {{id 1 kind enemy x 100 y 1}}]
    gk::level::check $d
} {{layer ground row 0 has 47 tiles: the width is 48} {layer ground row 1: no tile has the key Z} {object id 1 is used twice} {object 1 is outside the map}}

test level-set-tile {
    set d [gk::level::load levels/garden-1.level]
    set d [gk::level::setTile $d ground 3 9 B]
    list [gk::level::tileAt $d ground 3 9] [gk::level::tileAt [gk::level::setTile $d ground 999 9 B] ground 999 9]
} {B .}

test level-round-trip {
    set d [gk::level::load levels/garden-1.level]
    gk::level::save levels/copy.level $d
    set e [gk::level::load levels/copy.level]
    file delete [gk::files::abs levels/copy.level]
    expr {$d eq $e}
} 1

# A click on the canvas of the editor gives the selection and the text
# of the status bar.
test leveled-click {
    gk::app::show levels
    gk::leveled::open levels/garden-1.level
    set ::gk::leveled::tool select
    set s [expr {8 * $::gk::leveled::zoom}]
    $::gk::leveled::w.main.view.c xview moveto 0
    $::gk::leveled::w.main.view.c yview moveto 0
    set c $::gk::leveled::w.main.view.c
    gk::leveled::press [expr {19 * $s + 2 - [$c canvasx 0]}] [expr {8 * $s + 2 - [$c canvasy 0]}]
    set sel [gk::sel::get]
    list [dict get $sel file] [dict get $sel what] [dict get $sel object id] [string match "You picked platform #3*" [.status.sel cget -text]]
} {levels/garden-1.level object 3 1}

test leveled-selection-file {
    string match "levels/garden-1.level: platform #3*" [gk::files::read .gamekit/selection.txt]
} 1

test leveled-paint {
    gk::leveled::open levels/garden-1.level
    set ::gk::leveled::tool paint
    set ::gk::leveled::layer ground
    set ::gk::leveled::paintkey B
    gk::leveled::paintCell 2 9
    gk::leveled::release
    set ::gk::leveled::tool select
    set ::gk::leveled::layer ""
    gk::level::tileAt [gk::level::load levels/garden-1.level] ground 2 9
} B

test leveled-reload-on-change {
    gk::leveled::open levels/garden-1.level
    set d [gk::level::load levels/garden-1.level]
    dict set d name {Garden One}
    gk::level::save levels/garden-1.level $d
    gk::app::fileChanged levels/garden-1.level
    dict get $::gk::leveled::d name
} {Garden One}

# The tools of the tiles, on a new level of 8 x 5.
test level-tools {
    set d [gk::level::new side 8 5]
    set d [gk::level::box $d ground 0 0 4 3 W]
    set d [gk::level::fill $d ground 2 2 F]
    set d [gk::level::line $d ground 5 0 7 2 L]
    set clip [gk::level::copy $d ground 0 0 1 1]
    set d [gk::level::paste $d ground 6 3 $clip]
    dict get $d layers ground
} {WWWWWL.. WFFFW.L. WFFFW..L WWWWW.WW ......WF}

test level-place {
    set d [gk::level::new side 10 5]
    set d [gk::level::place $d item coin 3 2 4 {value 1}]
    set d [gk::level::place $d item coin 1 2 4]
    set r [lmap o [dict get $d objects] {list [dict get $o id] [dict get $o x] [dict get $o type]}]
    catch {gk::level::place $d item coin 9 2 4} m
    lappend r $m
} {{1 2 coin} {2 4 coin} {3 6 coin} {4 3 coin} {there is no room for 6 more on this row}}

# "Put 3 coins here": the MCP tool places them at the cell that the
# person clicked, and the undo takes them away.
test level-tool-here {
    gk::app::openFile levels/garden-1.level
    gk::leveled::selectCell 10 4
    set n0 [llength [dict get [gk::level::load levels/garden-1.level] objects]]
    gk::tools::level {path levels/garden-1.level action place args {kind coin n 3}}
    set objs [dict get [gk::level::load levels/garden-1.level] objects]
    set r [list [expr {[llength $objs] - $n0}] [dict get [lindex $objs end] y]]
    gk::undo::oops
    lappend r [expr {[llength [dict get [gk::level::load levels/garden-1.level] objects]] - $n0}]
} {3 4 0}

# The Fill tool of the editor: a click fills the area under it.
test level-editor-fill {
    gk::app::openFile levels/garden-1.level
    set gk::leveled::layer ""
    set gk::leveled::paintkey B
    set before [gk::level::tileAt $gk::leveled::d [gk::leveled::toolLayer] 0 0]
    set gk::leveled::start {0 0}
    gk::leveled::useTool fill 0 0
    gk::leveled::release
    set gk::leveled::tool select
    list [gk::level::tileAt [gk::level::load levels/garden-1.level] [gk::leveled::toolLayer] 0 0] [expr {$before ne "B"}]
} {B 1}

# A resize keeps the tiles at their place from the top left, adds empty
# cells, moves the objects with LEFT and TOP, and names what falls off.
test level-resize {
    set d [gk::level::new side 4 2]
    set d [gk::level::box $d ground 0 0 3 1 W 1]
    set d [gk::level::place $d item coin 2 0 1]
    lassign [gk::level::resize $d 5 3 1 0] a dropped
    set r [list [dict get $a layers ground] [lmap o [dict get $a objects] {dict get $o x}] $dropped]
    lassign [gk::level::resize $d 2 2] b dropped
    lappend r [dict get $b layers ground] [llength [dict get $b objects]] $dropped [gk::level::check $b]
} {{.WWWW .WWWW .....} {1 3} {} {WW WW} 1 {{coin 2 at 2,1}} {}}

test level-resize-topdown {
    set d [gk::level::load levels/garden-1.level]
    set r [catch {gk::level::resize [gk::level::new topdown 32 22] 40 22} m]
    lappend r $m
    set t [gk::level::new topdown 32 22]
    dict set t links {{from {0 0} side east to {1 0}} {from {0 1} side east to {1 1}}}
    lassign [gk::level::resize $t 32 11] t2 dropped
    lappend r [llength [dict get $t2 links]] $dropped
} {1 {a topdown level grows and shrinks by whole rooms of 16 x 11 tiles} 1 {{the exit from room 0,1 to room 1,1}}}

# By voice: a shrink that takes objects away changes nothing until the
# agent asks again with force 1.
test level-tool-resize {
    set rel levels/garden-1.level
    set d [gk::level::load $rel]
    set n [llength [dict get $d objects]]
    set a [lindex [lindex [gk::tools::level [list path $rel action resize args {w 10}]] 0] 1]
    set same [expr {[dict get [gk::level::load $rel] width] == 48}]
    set b [lindex [lindex [gk::tools::level [list path $rel action resize args {w 60}]] 0] 1]
    set w60 [dict get [gk::level::load $rel] width]
    set n60 [llength [dict get [gk::level::load $rel] objects]]
    gk::undo::oops
    list [string match "No change: the new size would take away *" $a] $same $b $w60 [expr {$n60 == $n}] [dict get [gk::level::load $rel] width]
} {1 1 {levels/garden-1.level is now 60x14} 60 1 48}

# A drag of the right grip to the left stops at the last object, and
# says so; a drag to the right makes the map wider.
test level-editor-grip {
    gk::app::openFile levels/garden-1.level
    set c $gk::leveled::w.main.view.c
    $c xview moveto 0
    $c yview moveto 0
    set s [expr {8 * $gk::leveled::zoom}]
    lassign [$c coords gripright] x0 y0 x1 y1
    set gx [expr {int(($x0 + $x1) / 2 - [$c canvasx 0])}]
    set gy [expr {int(($y0 + $y1) / 2 - [$c canvasy 0])}]
    set grip [gk::leveled::gripAt $gx $gy]
    gk::leveled::press $gx $gy
    gk::leveled::motion [expr {$s / 2}] $gy
    gk::leveled::release [expr {$s / 2}] $gy
    set d [gk::level::load levels/garden-1.level]
    lassign [gk::level::minSize $d] mw
    set r [list $grip [expr {[dict get $d width] == $mw}] [expr {$gk::leveled::note ne ""}]]
    gk::undo::oops
    set r
} {right 1 1}

# The color sets of an NES level: the area of 2 x 2 tiles, the default
# sets, the bytes of the attribute table, and the checks in plain words.
test level-nes-areas {
    gk::test::in $gk::test::nesdir {
        set d [gk::level::load levels/keep.level]
        set p [gk::level::palettes $d]
        set d [gk::level::setArea $d 3 1 2]
        set d [gk::level::setArea $d 31 21 3]
        set a [list [gk::level::areaAt $d 2 0] [gk::level::areaAt $d 3 1] [gk::level::areaAt $d 4 1] [gk::level::areaSize $d]]
        set bytes [gk::level::attrBytes $d]
        set bad $d
        dict set bad palettes [lreplace $p 1 1 {0x01 0x16 0x27 0x30}]
        dict set bad attrs [lreplace [dict get $d attrs] 0 0 [string repeat 0123456789abcdef 2]]
        list $a [llength [lindex $p 0]] [expr {[lindex $p 1 0] eq [lindex $p 0 0]}] [lindex $bytes 0] [lindex $bytes 63] [lindex $bytes 47] \
            [gk::level::check $d] [gk::level::check $bad]
    }
} {{2 2 0 {32 11}} 4 1 8 0 12 {} {{color set 2: color 0 must be the same in all 4 sets, because the NES has one background color} {attrs row 0: each area is 0 to 3}}}

test level-nes-resize-areas {
    gk::test::in $gk::test::nesdir {
        set d [gk::level::setArea [gk::level::load levels/keep.level] 2 2 3]
        lassign [gk::level::resize $d 32 11] e
        list [llength [dict get $e attrs]] [gk::level::areaAt $e 2 2] [gk::level::check $e]
    }
} {6 3 {}}

# By voice: "make this part blue" sets the color set of the areas, and
# the export puts the sets in the palettes and the attribute table.
test level-tool-colors {
    gk::test::in $gk::test::nesdir {
        set rel levels/keep.level
        set before [gk::files::read $rel]
        gk::tools::level [list path $rel action colors args {x 0 y 0 w 4 h 2 set 3}]
        set d [gk::level::load $rel]
        set r [list [gk::level::areaAt $d 0 0] [gk::level::areaAt $d 3 1] [gk::level::areaAt $d 4 0]]
        gk::nes::export
        set f [open [gk::files::abs build/lantern-keep.nes] rb]
        set rom [read $f]
        close $f
        # The PRG starts after the header of 16 bytes; the attributes are
        # at $D4C0 and the palettes at $D000 of the mirrored bank.
        binary scan [string range $rom [expr {16 + 0x14c0}] [expr {16 + 0x14c0}]] cu attr0
        binary scan [string range $rom [expr {16 + 0x1000 + 8}] [expr {16 + 0x1000 + 11}]] cu* set3
        gk::files::write $rel $before
        lappend r $attr0 [expr {$set3 eq [lmap n [lindex [gk::level::palettes $d] 2] {expr {[gk::sprite::num $n] & 63}}]}]
    }
    lappend r [catch {gk::tools::level {path levels/garden-1.level action colors args {x 0 y 0 set 2}}} m] $m
} {2 2 0 10 1 1 {Only NES levels have color sets. This level is for the C64.}}

# The Colors tool of the editor: a click on a set, then on the map.
test level-editor-colors {
    gk::test::in $gk::test::nesdir {
        set rel levels/keep.level
        set before [gk::files::read $rel]
        gk::app::openFile $rel
        set c $gk::leveled::w.main.view.c
        $c xview moveto 0
        $c yview moveto 0
        gk::leveled::setClick [expr {8 + 150 + 20}] 30
        set tool $gk::leveled::tool
        set s [expr {8 * $gk::leveled::zoom}]
        lassign [gk::leveled::cellAt [expr {2 * $s + 2}] [expr {2 * $s + 2}]] cx cy
        gk::leveled::press [expr {2 * $s + 2}] [expr {2 * $s + 2}]
        gk::leveled::release [expr {2 * $s + 2}] [expr {2 * $s + 2}]
        set areas [llength [$c find withtag area]]
        set set [gk::level::areaAt [gk::level::load $rel] $cx $cy]
        set gk::leveled::tool select
        gk::files::write $rel $before
        gk::leveled::open $rel
        list $tool $set [expr {$areas > 0}]
    }
} {colors 1 1}

# The settings of the object types, read from older props too.
test things-settings {
    set e {id 2 kind enemy type beetle x 9 y 10 props {walk 1 range {5 13}}}
    set m {id 4 kind enemy x 28 y 4 props {fly circle radius 2}}
    list [gk::things::settings $e] [gk::things::settings $m] \
        [gk::things::settings {id 5 kind coin x 1 y 1}] \
        [gk::things::settings {id 6 kind door x 1 y 1 props {to garden-2}}] \
        [gk::things::describe $e] [gk::things::path $e] [gk::things::path $m] \
        [gk::things::settings {id 9 kind spawn x 1 y 1}]
} {{speed 2 moves walk range 4} {speed 2 moves fly range 2} {points 10} {to garden-2 locked no} {walks 4 tiles each way, speed 2 of 5} {5 10 13 10} {28 2 28 6} {}}

test things-change {
    set d [gk::level::new side 20 10]
    set d [gk::level::place $d enemy beetle 2 1 5]
    set d [gk::level::place $d coin "" 3 1 2]
    lassign [gk::things::change $d enemies speed more] d ids
    lassign [gk::things::change $d 1 speed 5] d ids2
    lassign [gk::things::change $d 1 speed more] d -
    lassign [gk::things::change $d coins points 50] d ids3
    lassign [gk::things::change $d 1 moves more] d -
    set r [list $ids $ids2 $ids3 [lmap o [dict get $d objects] {gk::things::settings $o}]]
    lappend r [catch {gk::things::change $d coins speed 2} m] $m [catch {gk::things::change $d 1 speed fast} m] $m \
        [catch {gk::things::pick $d doors} m] $m [gk::things::pick $d all] [gk::things::pick $d "all the coins"] \
        [gk::things::word "make the enemy faster"] [gk::things::word "lock the door"] [gk::things::word "hello"]
    dict set d objects [lreplace [dict get $d objects] 0 0 [dict merge [lindex [dict get $d objects] 0] {props {speed 9}}]]
    lappend r [gk::level::check $d]
} {{1 2} 1 {3 4 5} {{speed 5 moves fly range 4} {speed 3 moves walk range 4} {points 50} {points 50} {points 50}} 1 {no coin here has a setting "speed"} 1 {the speed of this enemy is a number from 1 to 5} 1 {this level has no doors} {1 2 3 4 5} {3 4 5} {speed more} {locked yes} {} {{enemy #1: speed is a number from 1 to 5}}}

# The level tool set: by words, for the clicked object or a kind.
test level-tool-set {
    set d [gk::level::load levels/garden-1.level]
    gk::level::save levels/things.level $d
    gk::sel::put [dict merge [gk::level::hit $d 9 10] {editor level file levels/things.level}]
    set a [gk::tools::level {path levels/things.level action set args {words "make it faster"}}]
    set b [gk::tools::level {path levels/things.level action set args {which coins setting points value 30}}]
    set c [gk::tools::level {path levels/things.level action set args {which enemies setting moves value fly}}]
    set d [gk::level::load levels/things.level]
    file delete [gk::files::abs levels/things.level]
    gk::sel::clear
    list [lindex $a 0 1] [lindex $b 0 1] [lindex $c 0 1] [dict get [lindex [dict get $d objects] 1] props]
} {{speed in levels/things.level: enemy #2: walks 4 tiles each way, speed 3 of 5} {points in levels/things.level: coin #5: 30 points} {moves in levels/things.level: enemy #2: flies 4 tiles each way, speed 3 of 5; enemy #4: flies 2 tiles each way, speed 2 of 5} {range 4 speed 3 moves fly}}

# The settings row under the map changes the clicked object.
test level-editor-things {
    gk::app::show levels
    gk::leveled::open levels/garden-1.level
    set d0 [gk::level::load levels/garden-1.level]
    gk::leveled::selectCell 9 10
    update
    set w $gk::leveled::w.main.things
    set kids [lmap c [winfo children $w.set] {winfo class $c}]
    $w.set.more0 invoke
    update
    set o [lindex [dict get [gk::level::load levels/garden-1.level] objects] 1]
    set paths [llength [$gk::leveled::w.main.view.c find withtag path]]
    set label [$w.set.l0 cget -text]
    gk::level::save levels/garden-1.level $d0
    gk::leveled::reload levels/garden-1.level
    list [lsort -unique $kids] $label [gk::things::settings $o] $paths
} {{TButton TLabel} {Speed: 3} {speed 3 moves walk range 4} 3}

test things-c64-export {
    set d [gk::level::new side 40 25]
    dict set d objects {{id 1 kind spawn x 1 y 2} {id 2 kind enemy x 10 y 5 props {speed 2 range 2}} {id 3 kind coin x 3 y 4 props {points 30}} {id 4 kind platform x 20 y 8 props {moves up-down speed 4 range 1}} {id 5 kind door x 2 y 2 props {locked yes}}}
    set text [gk::c64::exportThings $d t]
    set i [interp create]
    $i eval $text
    set r [$i eval {set level_t_things}]
    foreach {n f} {1 0 1 8 1 16 1 24 1 32 3 4 3 8 3 0} {
        $i eval [list level_t_where $n $f]
        lappend r [$i eval {set level_t_x}],[$i eval {set level_t_y}]
    }
    interp delete $i
    set r
} {0 1 2 0 0 0 0 1 10 5 1 2 2 0 2 3 4 0 0 0 30 4 20 8 2 4 1 0 3 2 2 0 0 0 1 64,40 72,40 80,40 88,40 96,40 160,64 160,72 160,56}

# A first person level: the maze with a seed, the check, and the camera.
test fp-maze-check {
    set d [gk::level::new firstperson 9 9]
    set a [gk::level::check $d]
    set d [gk::fp::maze $d 0 0 9 9 S 3]
    set rows [dict get $d layers walls]
    set again [dict get [gk::fp::maze [gk::level::new firstperson 9 9] 0 0 9 9 S 3] layers walls]
    set other [dict get [gk::fp::maze [gk::level::new firstperson 9 9] 0 0 9 9 S 4] layers walls]
    dict set d objects {{id 1 kind spawn x 1 y 1 props {dir south}} {id 2 kind coin x 0 y 0}}
    # Each room of the maze is open: 16 rooms, and 15 walls between them.
    set free [regexp -all {\.} [join $rows ""]]
    list $a [gk::level::check $d] [expr {$rows eq $again}] [expr {$rows ne $other}] $free \
        [gk::fp::start $d] [catch {gk::fp::maze $d 0 0 4 4 S} m] $m
} {{{a first person level needs one start (spawn): it has 0} {the edge of the map has 32 open cells: it needs walls all around}} {{coin #2 is in a wall}} 1 1 31 {1.5 1.5 90} 1 {a maze needs a box of 5 x 5 cells or more}}

test fp-walk {
    set d [gk::level::new firstperson 5 5]
    set d [gk::level::box $d walls 0 0 4 4 S]
    set cam {1.5 1.5 0}
    set a [gk::fp::step $d $cam 1]
    # The wall at x 4 stops the camera at the last step that keeps 0.2
    # cells clear of it.
    set b [gk::fp::step $d $a 1]
    set c [gk::fp::step $d $b 1]
    list $a $b $c [gk::fp::turn {1.5 1.5 0} -15] [gk::fp::turn {1.5 1.5 350} 15]
} {{2.5 1.5 0} {3.5 1.5 0} {3.7 1.5 0} {1.5 1.5 345} {1.5 1.5 5}}

# The words of the 3D view: the facing, the side of a click for the
# camera, and the text of a click on a wall.
test fp-view-words {
    set keep $gk::view3d::cam
    set gk::view3d::cam {1.5 1.5 90}
    set t [gk::view3d::describe {x 2 y 1 face west}]
    set gk::view3d::cam $keep
    list [gk::view3d::facing 0] [gk::view3d::facing 90] [gk::view3d::facing 271] [gk::view3d::facing 360] \
        [gk::view3d::sideWord west 90] [gk::view3d::sideWord north 90] [gk::view3d::sideWord east 90] \
        [gk::view3d::sideWord south 90] $t
} {east south north east {the side facing right} {the side facing you} {the side facing left} {the side facing away} {wall at (2,1), the side facing right}}

# The raycaster from Tcl: the color of the middle, and the pick.
test fp-ray {
    set rows {SSSSS S...S S...R S...S SSSSS}
    set red [gk::fp::rgba {11 11} {#000000 #c80000}]
    set blue [gk::fp::rgba {11 11} {#000000 #0000c8}]
    set px [gamekit::ray rgba 40 30 $rows SR [list $blue $red] {1.5 2.5 0 0x000011 0x001100}]
    binary scan [string range $px [expr {(15 * 40 + 20) * 4}] [expr {(15 * 40 + 20) * 4 + 3}]] cu4 mid
    binary scan [string range $px 0 3] cu4 top
    list [string length $px] $mid $top [gamekit::ray pick 40 30 $rows SR {1.5 2.5 0} 20 15] \
        [gamekit::ray pick 40 30 $rows SR {1.5 2.5 0} 20 29] [catch {gamekit::ray rgba 40 30 $rows SR {{2 2 abc}} {1 1 0}} m] $m
} {4800 {150 0 0 255} {0 0 17 255} {4 2 west 2.5} {} 1 {a texture of 2 x 2 has 16 bytes of RGBA, not 3}}

# The model reports a tile key that is not one character, a place off the
# map, and a room of 0 as errors, and reports an object with x and no y
# in check. Before, a missing y or a room of 0 raised a Tcl error.
test level-model-guards {
    set d [gk::level::load levels/garden-1.level]
    set r {}
    lappend r [catch {gk::level::fill $d ground 2 2 ""} m1] $m1
    lappend r [catch {gk::level::setTile $d ground 2 2 ""} m2] $m2
    lappend r [catch {gk::level::place $d coin coin 3 -2 4} m3] $m3
    lappend r [catch {gk::level::place $d coin coin 3 2 99} m4] $m4
    set bad $d
    dict lappend bad objects {id 77 kind coin x 3}
    lappend r [catch {gk::level::check $bad} m5] [lindex $m5 end]
    set t [gk::level::new topdown 32 14]
    dict set t room {w 0 h 11}
    lappend r [catch {gk::level::check $t} m6] $m6
    set r
} {1 {a tile key is one character, not ""} 1 {a tile key is one character, not ""} 1 {there is no place at -2,4 on the map} 1 {there is no place at 2,99 on the map} 0 {an object has no y: id 77 kind coin x 3} 0 {{a room is at least 1 x 1 tiles, not 0 x 11}}}

# The words of a change: a negation before a word names no change, and
# an old range {A B} with other ends than integers keeps its default.
test things-guards {
    set e [gk::level::load levels/garden-1.level]
    set r {}
    lappend r [gk::things::word {not faster}] [gk::things::word {don't make it faster}] [gk::things::word {make it faster}]
    lappend r [dict get [gk::things::settings {id 4 kind enemy x 1 y 1 props {range {a b}}}] range]
    set empty $e
    dict set empty objects {}
    lappend r [catch {gk::things::change $empty all speed more} m] $m
    set r
} {{} {} {speed more} 4 1 {this level has no things}}

# A camera or a sprite with a position that is not a finite number is an
# error. Before, the raycaster panicked on it in a Debug build.
test fp-ray-bad-position {
    set rows {SSSSS S...S S...R S...S SSSSS}
    set red [gk::fp::rgba {11 11} {#000000 #c80000}]
    list [catch {gamekit::ray rgba 8 8 $rows SR [list $red] {Inf 2 0}} m1] $m1 \
        [catch {gamekit::ray rgba 8 8 $rows SR [list $red] {1e19 2 0}} m2] $m2 \
        [catch {gamekit::ray rgba 8 8 $rows SR [list $red] {2 2 NaN}} m3] $m3 \
        [catch {gamekit::ray rgba 8 8 $rows SR [list $red] {1 1 0} {{Inf 1 0}}} m4] $m4
} {1 {a camera position is a finite number of at most 1e9 tiles} 1 {a camera position is a finite number of at most 1e9 tiles} 1 {a camera angle is a finite number} 1 {a sprite position is a finite number of at most 1e9 tiles}}

# The Levels tab of a first person level: the 3D view, the keys, and a
# click on a wall that selects its cell.
test fp-editor {
    gk::level::save levels/fp.level [dict merge [gk::fp::maze [dict merge [gk::level::new firstperson 9 9] {tileset garden}] 0 0 9 9 B 5] {objects {{id 1 kind spawn x 1 y 1 props {dir east}}}}]
    gk::app::show levels
    gk::leveled::open levels/fp.level
    update
    set c $gk::view3d::f.c
    set r [list [winfo ismapped $gk::view3d::f] $gk::view3d::cam [llength [$gk::leveled::w.main.view.c find withtag cam]]]
    focus $c
    event generate $c <Right>
    event generate $c <Right>
    lappend r $gk::view3d::cam
    lappend r [gk::view3d::click 320 200]
    set sel [gk::sel::get]
    lappend r [dict get $sel what] [dict get $sel tile] [dict get $sel face] [string match "*face in the 3D view" [gk::sel::describe $sel]]
    gk::leveled::open levels/garden-1.level
    update
    lappend r [winfo ismapped $gk::view3d::f]
    file delete [gk::files::abs levels/fp.level]
    gk::sel::clear
    set r
} {1 {1.5 1.5 0} 5 {1.5 1.5 60} {2 2 west 1.004} tile B west 1 0}

test fp-tool-maze {
    gk::level::save levels/fp.level [dict merge [gk::level::new firstperson 9 9] {tileset garden}]
    set a [gk::tools::level {path levels/fp.level action maze args {x 0 y 0 key B seed 5}}]
    set b [gk::tools::level {path levels/fp.level action replace args {x 0 y 0 key D}}]
    set rows [dict get [gk::level::load levels/fp.level] layers walls]
    set c [catch {gk::tools::level {path levels/garden-1.level action maze args {x 0 y 0 key B}}} m]
    file delete [gk::files::abs levels/fp.level]
    list [lindex $a 0 1] [lindex $b 0 1] [lindex $rows 0] [regexp {B} [join $rows ""]] $c $m
} {{maze in levels/fp.level at 0,0; problems: a first person level needs one start (spawn): it has 0} {replace in levels/fp.level at 0,0; problems: a first person level needs one start (spawn): it has 0} DDDDDDDDD 0 1 {A maze works only in a first person level, and this one is side.}}

# A group: the objects in a box, a move that stays in the map, a delete.
test group-model {
    set d [gk::level::load levels/garden-1.level]
    set ids [gk::group::inBox $d 10 11 0 9]
    set m [gk::group::move $d {1 2} -3 0]
    set sel [gk::group::selection $d levels/garden-1.level {5 4}]
    list $ids [lmap o [lrange [dict get $m objects] 0 1] {list [dict get $o x] [dict get $o y]}] \
        [llength [dict get [gk::group::delete $d {1 2 3}] objects]] [dict get $sel what] [dict get $sel ids] \
        [gk::sel::describe $sel] [gk::group::ids $sel levels/garden-1.level] [gk::group::ids $sel levels/other.level] \
        [dict get [gk::group::selection $d levels/garden-1.level 2] what]
} {{1 2} {{0 10} {8 10}} 3 objects {4 5} {levels/garden-1.level: 2 objects: enemy #4 moth, coin #5 comet} {4 5} {} object}

proc ::gk::test::cellPixel {cx cy} {
    for {set y 0} {$y < 1200} {incr y 2} {
        for {set x 0} {$x < 3000} {incr x 2} {
            if {[gk::leveled::cellAt $x $y] eq [list $cx $cy]} {return [list $x $y]}
            if {[lindex [gk::leveled::cellAt $x $y] 0] > $cx} break
        }
        if {[lindex [gk::leveled::cellAt 0 $y] 1] > $cy} break
    }
    error "no pixel for $cx $cy"
}

# The Select tool: a drag box picks the objects in it, shift and a click
# adds or takes one, and the row moves and deletes the group.
test group-editor {
    gk::app::show levels
    gk::leveled::open levels/garden-1.level
    set d0 [gk::level::load levels/garden-1.level]
    set gk::leveled::tool select
    update
    gk::leveled::press {*}[gk::test::cellPixel 0 9]
    gk::leveled::motion {*}[gk::test::cellPixel 10 11]
    set marks [llength [$gk::leveled::w.main.view.c find withtag drag]]
    gk::leveled::release {*}[gk::test::cellPixel 10 11]
    set r [list $marks [dict get [gk::sel::get] ids]]
    gk::leveled::shiftClick {*}[gk::test::cellPixel 31 5]
    lappend r [dict get [gk::sel::get] ids]
    gk::leveled::shiftClick {*}[gk::test::cellPixel 1 10]
    lappend r [dict get [gk::sel::get] ids] [$gk::leveled::w.main.things.acts.what cget -text]
    $gk::leveled::w.main.things.acts.right invoke
    set d [gk::level::load levels/garden-1.level]
    lappend r [lmap o [dict get $d objects] {dict get $o x}] [dict get [gk::sel::get] ids]
    $gk::leveled::w.main.things.acts.delete invoke
    lappend r [lmap o [dict get [gk::level::load levels/garden-1.level] objects] {dict get $o id}] [dict size [gk::sel::get]]
    gk::level::save levels/garden-1.level $d0
    gk::leveled::reload levels/garden-1.level
    set r
} {2 {1 2} {1 2 5} {2 5} {2 picked} {1 10 18 28 32 46} {2 5} {1 3 4 6} 0}

# By voice: "all the coins" picks them, then a move and a delete.
test group-tool {
    gk::level::save levels/g.level [gk::level::place [gk::level::load levels/garden-1.level] coin "" 3 2 2]
    set a [gk::tools::level {path levels/g.level action select args {which {all the coins}}}]
    set b [gk::tools::level {path levels/g.level action move args {dx 1 dy -5}}]
    set c [gk::tools::level {path levels/g.level action set args {setting points value 20}}]
    set d [gk::tools::level {path levels/g.level action delete args {which coins}}]
    set objs [dict get [gk::level::load levels/g.level] objects]
    file delete [gk::files::abs levels/g.level]
    list [lindex $a 0 1] [lindex $b 0 1] [lindex $c 0 1] [lindex $d 0 1] [lmap o $objs {dict get $o kind}]
} {{levels/g.level: 4 objects: coin #5 comet, coin #7, coin #8, coin #9} {moved coin #5 at 32,3; coin #7 at 3,0; coin #8 at 5,0; coin #9 at 7,0} {points in levels/g.level: coin #5: 20 points; coin #7: 20 points; coin #8: 20 points; coin #9: 20 points} {took away 4 objects from levels/g.level: #5, #7, #8, #9} {spawn enemy platform enemy door}}

# The C64 export of a first person level: the tables and the procs, a
# map of 16 x 16 at most, and, with a ztcl::c64 that has data (a newer
# ztcl through GAMEKIT_ZTCL), the view in the 6502 simulator: a wall in
# the middle row of each column, and 10 frames a second or more on a
# turn (985,248 cycles a second on a PAL C64), on the Star Maze and on
# the map of docs/dev/research/c64-raycast.md.
test fp-c64-export {
    set dir [gk::test::project maze]
    gk::test::in $dir {
        set text [gk::c64::exportMaze levels/maze.level]
        set files [gk::c64::export]
        set big [gk::level::load levels/maze.level]
        dict set big width 20
        gk::level::save levels/big.level $big
        set c [catch {gk::c64::exportMaze levels/big.level} m]
        file delete [gk::files::abs levels/big.level]
        set r [list [string match "*proc level_maze_play*" $text] [expr {"build/level-maze-c64.tcl" in $files}] $c $m]
        if {[catch {gk::c64::run 100000 "ztcl::board::data 0xC000 {1 2 3 4}\nputs ok"}]} {
            lappend r skipped
        } else {
            set show "$text\nlevel_maze_show\nfor {set c 0} {\$c < 40} {incr c} {puts -nonewline \"\[ztcl::board::peek \[expr {-15360 + 480 + \$c}\]\] \"}\nputs {}\n"
            set out [dict get [gk::c64::run 20000000 $show] out]
            set row [lrange [string trim $out] 0 39]
            set walls [llength [lmap x $row {expr {$x >= 32 ? 1 : [continue]}}]]
            set cycles {}
            foreach n {0 8} {
                set s "$text\nlevel_maze_show\nfor {set i 0} {\$i < $n} {incr i} {\n    set l_maze_pa \[expr {(\$l_maze_pa + 4) & 255}\]\n    level_maze_frame\n}\nputs done\n"
                lappend cycles [dict get [gk::c64::run 50000000 $s] cycles]
            }
            set per [expr {([lindex $cycles 1] - [lindex $cycles 0]) / 8}]
            lappend r $walls [expr {$per < 98524 ? "fast" : "slow: $per cycles a frame"}]
            puts stderr "fp-c64-export: $per cycles a frame on a turn"
            # The map of the research page (tools/research/raycast.tcl).
            source [file join $gk::test::root ../tools/research/raycast.tcl]
            set research::way2::text ""
            set per [research::measure way2 turn 8]
            lappend r [expr {$per < 98524 ? "fast" : "slow: $per cycles a frame"}]
            puts stderr "fp-c64-export: $per cycles a frame on a turn of the research map"
        }
    }
    set r
} [expr {[info exists ::env(GAMEKIT_ZTCL)] ? {1 1 1 {the level big is 20 x 15 cells: the C64 first person view takes at most 16 x 16} 40 fast fast} : {1 1 1 {the level big is 20 x 15 cells: the C64 first person view takes at most 16 x 16} skipped}}]

# A box is the same as a setTile per cell, in one pass over the rows,
# and a box with a key of more than one character is refused.
test level-box-rows {
    set d [gk::level::new side 5 3]
    set a [gk::level::box $d ground -1 0 2 2 G]
    set b [gk::level::box $d ground 1 1 3 1 H 1]
    set c [gk::level::box $d ground 4 2 9 9 K 0]
    list [dict get $a layers ground] [dict get $b layers ground] [dict get $c layers ground]
} {{GGG.. ..G.. GGG..} {..... .HHH. .....} {..... ..... ....K}}

test level-box-key-checked {
    set d [gk::level::new side 5 3]
    catch {gk::level::box $d ground 9 9 10 10 AB} m
    set m
} {a tile key is one character: got "AB"}

# A walk stops at the first wall it meets on its way.
test level-fp-step-stops-at-wall {
    set d [gk::level::new firstperson 6 3]
    dict set d layers walls {WWWWWW W.W..W WWWWWW}
    lassign [gk::fp::step $d {1.5 1.5 0} 2] x y
    expr {$x < 2 ? "before the wall" : "through the wall"}
} {before the wall}

# The map edge blocks the camera: a point past it is blocked.
test level-fp-free-edge {
    set d [gk::level::new firstperson 4 3]
    dict set d layers walls {WWWW W..W WWWW}
    list [gk::fp::free $d -0.5 1.5] [gk::fp::free $d 4.5 1.5] [gk::fp::free $d 1.5 1.5]
} {0 0 1}

# A turn keeps the angle in 0 to 360 for any number of degrees.
test level-fp-turn-normal {
    list [gk::fp::turn {1.25 1.5 120} -730] [gk::fp::turn {1 1 0} -90]
} {{1.25 1.5 110} {1 1 270}}

test level-fp-maze-seed-checked {
    set d [gk::level::new firstperson 9 9]
    catch {gk::fp::maze $d 0 0 9 9 W abc} m
    set m
} {the seed of a maze must be a whole number: got "abc"}

# A topdown level is at least as big as the rooms of its exits, so a
# resize by drag keeps the exits.
test level-minsize-exits {
    set d [gk::level::new topdown 32 22]
    dict set d links [list [dict create from {0 0} side east to {1 0}]]
    gk::level::minSize $d
} {32 11}

test level-new-kind-checked {
    catch {gk::level::new platform} m
    set m
} {unknown level kind "platform": use side, topdown, or firstperson}

test level-things-pick-article {
    set d [gk::level::new side 8 4]
    catch {gk::things::pick $d "a door"} m
    set m
} {this level has no door}

# A move by 0 0 returns the map as it was. An object outside the map is
# not clamped, so it moves by the full distance.
test level-group-move-zero {
    set d [gk::level::new side 8 4]
    dict set d objects [list [dict create id 1 kind coin x -5 y -5]]
    set m [gk::group::move $d {1} 0 0]
    set n [gk::group::move $d {1} 1 0]
    list [dict get [lindex [dict get $m objects] 0] x] [dict get [lindex [dict get $n objects] 0] x]
} {-5 -4}

test level-sel-open-broken {
    gk::app::show levels
    gk::leveled::open levels/garden-1.level
    set before $gk::leveled::path
    try {
        gk::files::write levels/broken.level "this is not a dict \{"
        gk::leveled::open levels/broken.level
        set r [list [expr {$gk::leveled::path eq $before}] [string match "*I could not open broken.level*" [$gk::leveled::w.main.info cget -text]]]
    } finally {
        file delete [gk::files::abs levels/broken.level]
    }
    set r
} {1 1}

test level-list-pick-handler {
    gk::app::show levels
    bind $gk::leveled::w.side.list <<ListboxSelect>>
} {gk::leveled::pickFile}

test level-toolbar-layers-first {
    gk::app::show levels
    string match *.layers [lindex [pack slaves $gk::leveled::w.main.bar2] 0]
} 1

test level-keys-cursor {
    gk::app::show levels
    gk::leveled::open levels/garden-1.level
    set ::gk::leveled::tool select
    gk::leveled::key Right
    gk::leveled::key Down
    gk::leveled::key Return
    set s [gk::sel::get]
    list $gk::leveled::cursor [dict get $s x] [dict get $s y]
} {{1 1} 1 1}

test level-copy-note {
    gk::app::show levels
    gk::leveled::open levels/garden-1.level
    set ::gk::leveled::start {0 0}
    gk::leveled::useTool copy 1 0
    string match "*Copied 2 x 1 cells*" [$gk::leveled::w.main.info cget -text]
} 1

test level-paste-empty-note {
    gk::app::show levels
    gk::leveled::open levels/garden-1.level
    set ::gk::leveled::clip {}
    gk::leveled::useTool paste 0 0
    string match "*Copy some cells first.*" [$gk::leveled::w.main.info cget -text]
} 1

# A level file that is gone from the disk is closed, so a later save
# does not write it back.
test level-reload-deleted-level {
    gk::app::show levels
    try {
        gk::level::save levels/gone.level [gk::level::new side 8 4]
        gk::leveled::open levels/gone.level
        file delete [gk::files::abs levels/gone.level]
        gk::leveled::reload levels/gone.level
        set r [list [expr {$gk::leveled::path eq ""}] [file exists [gk::files::abs levels/gone.level]]]
    } finally {
        file delete [gk::files::abs levels/gone.level]
        gk::leveled::open levels/garden-1.level
    }
    set r
} {1 0}

test level-3d-camera-off-wall {
    gk::app::show levels
    gk::leveled::create firstperson
    set made $gk::leveled::path
    try {
        set gk::view3d::cam {0.5 0.5 90}
        gk::view3d::show
        set r [lrange $gk::view3d::cam 0 2]
    } finally {
        gk::leveled::open levels/garden-1.level
        file delete [gk::files::abs $made]
    }
    set r
} {1.5 1.5 90}

# Each press of the row works on the file, also right after an undo and
# before the poll of the watcher, and has an undo step of its own.
test level-things-after-undo {
    gk::app::show levels
    set d0 [gk::level::load levels/garden-1.level]
    gk::leveled::open levels/garden-1.level
    set acts $gk::leveled::w.main.things.acts
    proc ::gk::test::objs {} {
        lmap o [dict get [gk::level::load levels/garden-1.level] objects] {list [dict get $o id] [dict get $o x]}
    }
    set r {}
    try {
        set start [gk::test::objs]
        gk::leveled::pick 5
        $acts.left invoke
        gk::undo::oops
        lappend r [expr {[gk::test::objs] eq $start}]
        $acts.right invoke
        lappend r [lindex [gk::test::objs] 4]
        gk::undo::oops
        lappend r [expr {[gk::test::objs] eq $start}]
        # A deleted object that an undo gives back stays there.
        gk::leveled::pick 5
        $acts.delete invoke
        gk::undo::oops
        gk::leveled::pick 2
        $acts.delete invoke
        lappend r [lmap o [gk::test::objs] {lindex $o 0}]
        gk::undo::oops
        lappend r [expr {[gk::test::objs] eq $start}]
    } finally {
        gk::level::save levels/garden-1.level $d0
        gk::leveled::reload levels/garden-1.level
        gk::sel::clear
    }
    set r
} {1 {5 32} 1 {1 3 4 5 6} 1}

# A stroke of the pen right after an undo keeps what the undo restored.
test level-paint-after-undo {
    gk::app::show levels
    set d0 [gk::level::load levels/garden-1.level]
    gk::leveled::open levels/garden-1.level
    try {
        gk::leveled::pick 5
        $gk::leveled::w.main.things.acts.delete invoke
        gk::undo::oops
        set ::gk::leveled::tool paint
        set at [gk::test::cellPixel 3 3]
        gk::leveled::press {*}$at
        # The poll of the watcher in the middle of the stroke.
        gk::leveled::reload levels/garden-1.level
        gk::leveled::release {*}$at
        set d [gk::level::load levels/garden-1.level]
        set r [list [expr {[dict get $d objects] eq [dict get $d0 objects]}] [expr {[dict get $d layers] ne [dict get $d0 layers]}]]
    } finally {
        set ::gk::leveled::tool select
        gk::level::save levels/garden-1.level $d0
        gk::leveled::reload levels/garden-1.level
        gk::sel::clear
    }
    set r
} {1 1}

# The stamp of a fresh write has a sum of the file, and a later stamp of
# the same file has none. A press between the two loads nothing again.
test level-sync-same-file {
    gk::app::show levels
    gk::leveled::open levels/garden-1.level
    set rel levels/garden-1.level
    set ::gk::test::opens 0
    trace add execution gk::leveled::open enter {incr ::gk::test::opens ;#}
    try {
        lassign [gk::files::stamp $rel] time size
        dict set ::gk::files::stamps $rel [list $time $size [gk::files::sum $rel]]
        file mtime [gk::files::abs $rel] $time
        gk::leveled::sync
        set r $::gk::test::opens
        # Another sum is another file.
        dict set ::gk::files::stamps $rel [list $time $size 1]
        gk::leveled::sync
        lappend r $::gk::test::opens
    } finally {
        trace remove execution gk::leveled::open enter {incr ::gk::test::opens ;#}
        dict set ::gk::files::stamps $rel [gk::files::stamp $rel]
    }
    set r
} {0 1}

# With Objects off, a drag box and a shift-click skip the objects.
test level-objects-off-group {
    gk::app::show levels
    gk::leveled::open levels/garden-1.level
    gk::sel::clear
    set ::gk::leveled::objects 0
    try {
        set r [list [gk::leveled::pickBox 0 9 10 11]]
        gk::leveled::shiftClick {*}[gk::test::cellPixel 1 10]
        lappend r [dict size [gk::sel::get]]
    } finally {
        set ::gk::leveled::objects 1
    }
    gk::leveled::shiftClick {*}[gk::test::cellPixel 1 10]
    lappend r [dict get [gk::sel::get] what]
    gk::sel::clear
    set r
} {{} 0 object}

# The Colors button of a C64 level says that it has no color sets.
test level-colors-note {
    gk::app::show levels
    gk::leveled::open levels/garden-1.level
    try {
        $gk::leveled::w.main.bar2.colors invoke
        set r [string match "Only NES levels have color sets.*" [$gk::leveled::w.main.info cget -text]]
    } finally {
        set ::gk::leveled::tool select
        gk::leveled::open levels/garden-1.level
    }
    set r
} 1

# A drag far past the largest size gives whole rooms, which resize takes.
test level-grip-topdown-cap {
    gk::app::show levels
    gk::leveled::open levels/garden-1.level
    set d0 $gk::leveled::d
    try {
        set ::gk::leveled::d [gk::level::new topdown 32 22]
        set ::gk::leveled::resizing corner
        set size [gk::leveled::dragSize 90000 90000]
        set r [list $size [expr {$gk::leveled::note ne ""}] [catch {gk::level::resize $gk::leveled::d {*}$size}]]
    } finally {
        set ::gk::leveled::d $d0
        set ::gk::leveled::resizing ""
        set ::gk::leveled::note ""
    }
    set r
} {{1024 1023} 1 0}

test level-things-pick-every {
    set d [gk::level::place [gk::level::new side 20 10] coin "" 3 1 2]
    lmap w {all "every object" "each thing" "all objects" "all things" "all coins"} {gk::things::pick $d $w}
} {{1 2 3} {1 2 3} {1 2 3} {1 2 3} {1 2 3} {1 2 3}}

# "the object" names one object with no id: a delete must not get all.
test level-things-pick-the-object {
    set d [gk::level::place [gk::level::new side 20 10] coin "" 3 1 2]
    list [catch {gk::things::pick $d "the object"} m] $m
} {1 {Which object? Give an id, a kind like coins, or all.}}

# "move the platform up" names a place, and "up" alone names a setting.
test level-things-move-words {
    lmap t {up down "move the platform up" "move it down" "make it move up and down" "it goes up" "not locked"} {gk::things::word $t}
} {{moves up-down} {moves up-down} {} {} {moves up-down} {moves up-down} {}}
