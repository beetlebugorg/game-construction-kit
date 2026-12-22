# Tests of the sprite model (src/sprite/model.tcl), the codec commands
# (src/sprite/codec.zig through gamekit::sprite), and the sprite editor.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

test sprite-load {
    set d [gk::sprite::load sprites/moth.sprite]
    list [dict get $d format] [llength [gk::sprite::frames $d]] [llength [lindex [gk::sprite::frames $d] 0]]
} {c64multi 2 21}

test sprite-round-trip {
    set d [gk::sprite::load sprites/moth.sprite]
    gk::sprite::save sprites/copy.sprite $d
    set e [gk::sprite::load sprites/copy.sprite]
    file delete [gk::files::abs sprites/copy.sprite]
    expr {[gk::sprite::frames $d] eq [gk::sprite::frames $e] && [dict get $d colors] eq [dict get $e colors]}
} 1

test sprite-no-problems {
    gk::sprite::check [gk::sprite::load sprites/moth.sprite]
} {}

test sprite-bad-index {
    set d [gk::sprite::new c64hires]
    set f [lindex [dict get $d frames] 0]
    lset f 0 [string replace [lindex $f 0] 3 3 2]
    dict set d frames [list $f]
    gk::sprite::check $d
} {{frame 0 row 0 col 3: color index out of range}}

test sprite-c64-color-limit {
    set d [gk::sprite::new c64multi]
    dict set d colors mc1 16
    gk::sprite::check $d
} {{color mc1 16 is not 0 to 15}}

test sprite-nes-palette-limit {
    set d [gk::sprite::new nes]
    dict set d palette {0x0f 0x40 0x27}
    lsort [gk::sprite::check $d]
} {{color 0x40 is not 0 to 63} {the palette has 3 colors: it must have 4}}

test sprite-nes-size {
    set d [gk::sprite::new nes]
    dict set d frames [list [lrepeat 12 [string repeat 0 16]]]
    gk::sprite::check $d
} {{frame 0 row 0 col 0: the height is not a multiple of 8}}

test sprite-encode-sizes {
    list [string length [gk::sprite::bytes [gk::sprite::load sprites/moth.sprite]]] \
        [string length [gamekit::sprite encode nes [lrepeat 16 [string repeat 1 16]]]]
} {128 64}

test sprite-decode-round-trip {
    set f [lindex [gk::sprite::frames [gk::sprite::load sprites/moth.sprite]] 0]
    expr {[join [gamekit::sprite decode c64multi [gamekit::sprite encode c64multi $f]]] eq [join $f]}
} 1

test sprite-nes-decode {
    set f [list 01230000 00000000 00000000 00000000 00000000 00000000 00000000 33333333]
    gamekit::sprite decode nes [gamekit::sprite encode nes $f] 8
} {01230000 00000000 00000000 00000000 00000000 00000000 00000000 33333333}

test sprite-decode-c64-small-width {
    set r [gamekit::sprite decode c64hires [binary format x63] 8]
    set m [gamekit::sprite decode c64multi [binary format x63] 4]
    list [llength $r] [string length [lindex $r 20]] [llength $m] [string length [lindex $m 20]]
} {21 24 21 12}

test sprite-decode-nes-small-width {
    set out {}
    foreach w {1 7} {
        catch {gamekit::sprite decode nes [binary format x16] $w} m
        lappend out $m
    }
    set out
} {{the nes width must be at least 8} {the nes width must be at least 8}}

test sprite-decode-bad-width {
    set out {}
    foreach w {-8 0 9223372036854775800} {
        catch {gamekit::sprite decode c64hires [binary format x63] $w} m
        lappend out $m
    }
    set out
} {{the width must be from 1 to 1024} {the width must be from 1 to 1024} {the width must be from 1 to 1024}}

test sprite-colors {
    join [gk::sprite::colors [dict create format c64multi colors {bg 0 mc1 1 sprite 2 mc2 6}]]
} {#000000 #ffffff #68372b #352879}

test palette-sizes {
    list [llength [gamekit::palette c64]] [llength [gamekit::palette nes]] [lindex [gamekit::palette names] 14]
} {16 64 {light blue}}

test tiles-keys {
    set d [gk::sprite::load tilesets/garden.tiles]
    set d [gk::sprite::withFrames $d [concat [gk::sprite::frames $d] [list [lrepeat 8 00000000]]]]
    dict get [lindex [dict get $d tiles] end] key
} A

test tiles-duplicate-key {
    set d [gk::sprite::load tilesets/garden.tiles]
    set t [dict get $d tiles]
    lset t 1 [dict replace [lindex $t 1] key G]
    dict set d tiles $t
    gk::sprite::check $d
} {{tile key "G" is used twice}}

# The editor: a stroke of paint writes the file, and a rectangle of the
# Select tool is the selection.
test sprited-paint {
    gk::app::show sprites
    gk::sprited::open sprites/moth.sprite
    set ::gk::sprited::index 3
    set ::gk::sprited::tool paint
    gk::sprited::paintAt 0 0
    gk::sprited::save
    string index [lindex [gk::sprite::frames [gk::sprite::load sprites/moth.sprite]] 0 0] 0
} 3

test sprited-select-click {
    gk::sprited::open sprites/moth.sprite
    set ::gk::sprited::tool select
    lassign [gk::sprited::cell] cw ch
    # The canvas puts pixel 0 at 8 8.
    gk::sprited::press [expr {8 + 2 * $cw + 1}] [expr {8 + 3 * $ch + 1}]
    gk::sprited::release [expr {8 + 4 * $cw + 1}] [expr {8 + 5 * $ch + 1}]
    set s [gk::sel::get]
    list [dict get $s editor] [dict get $s file] [dict get $s rect] [dict get $s pixels]
} {sprite sprites/moth.sprite {2 3 4 5} {000 300 330}}

testMatch sprited-select-text {
    gk::sel::describe [gk::sel::get]
} {sprites/moth.sprite: frame 0, pixels (2,3) to (4,5), 9 pixels}

test sprited-palette-click {
    gk::sprited::open sprites/beetle.sprite
    set ::gk::sprited::index 1
    # Color 2 of the C64 is the third swatch of the first row of the grid.
    gk::sprited::paletteClick [expr {2 + 2 * 24 + 5}] 5
    dict get [gk::sprite::load sprites/beetle.sprite] colors mc1
} 2

test sprited-add-frame {
    gk::sprited::open sprites/beetle.sprite
    gk::sprited::addFrame 1
    llength [gk::sprite::frames [gk::sprite::load sprites/beetle.sprite]]
} 2

test sprited-reload {
    gk::sprited::open sprites/beetle.sprite
    set d [gk::sprite::load sprites/beetle.sprite]
    dict set d colors sprite 1
    gk::sprite::save sprites/beetle.sprite $d
    gk::sprited::reload sprites/beetle.sprite
    lindex [gk::sprite::colors $::gk::sprited::d] 2
} #ffffff

# The preview plays the frames of the moth at its speed: a tick shows the
# next frame, and the Speed box writes the fps in the file.
test sprite-preview {
    gk::sprited::open sprites/moth.sprite
    set a0 $gk::sprited::anim
    gk::sprited::tick
    set a1 $gk::sprited::anim
    gk::sprited::togglePlay
    set p $gk::sprited::playing
    gk::sprited::togglePlay
    set gk::sprited::fps 12
    gk::sprited::setFps
    set fps [dict get [gk::sprite::load sprites/moth.sprite] fps]
    set gk::sprited::fps 99
    gk::sprited::setFps
    list $a0 $a1 $p $fps $gk::sprited::fps [image width gk_sprite_preview]
} {0 1 1 12 12 192}

# The words of the editor: the swatches show the plain names of the
# indexes, the frame label counts from 1, and the Speed label reads the
# speed of the sprite.
test sprited-plain-names {
    list [gk::sprited::plainName bg] [gk::sprited::plainName mc1] [gk::sprited::plainName sprite] \
        [gk::sprited::plainName mc2] [gk::sprited::plainName {color RAM}] [gk::sprited::plainName {0 (transparent)}]
} {Background {Shared 1} {Sprite color} {Shared 2} {Character color} 0}

test sprited-picture-label {
    gk::sprited::open sprites/moth.sprite 1
    set ::gk::sprited::frame 0
    gk::sprited::draw
    $gk::sprited::w.main.bar2.frame cget -text
} {Picture 1 of 2}

test sprited-speed-label {
    gk::sprited::open sprites/moth.sprite
    set gk::sprited::fps 12
    gk::sprited::setFps
    set gk::sprited::speedText
} {Speed: 12 pictures a second}

# The first-use hint is for an empty sprite only.
test sprited-empty {
    set ::gk::sprited::d [gk::sprite::new c64multi]
    set a [gk::sprited::isEmpty]
    gk::sprited::open sprites/moth.sprite
    list $a [gk::sprited::isEmpty]
} {1 0}

# A color index of a sprite opened before stays valid: a c64hires sprite
# has two indexes, so a stale index 3 is reset and paints no 3.
test sprited-index-range {
    set rel sprites/w2-hires.sprite
    gk::sprite::save $rel [gk::sprite::new c64hires]
    set ::gk::sprited::index 3
    gk::sprited::open $rel
    gk::sprited::paintAt 0 0
    gk::sprited::save
    set rows [gk::sprite::frames [gk::sprite::load $rel]]
    file delete [gk::files::abs $rel]
    list $gk::sprited::index [string first 3 [join [lindex $rows 0] ""]]
} {0 -1}

# A file that is gone stops the editor: the next stroke writes nothing.
test sprited-reload-deleted {
    set rel sprites/w2-gone.sprite
    gk::sprite::save $rel [gk::sprite::new c64multi]
    gk::sprited::open $rel
    file delete [gk::files::abs $rel]
    gk::sprited::reload $rel
    gk::sprited::press 8 8
    gk::sprited::release 8 8
    list $gk::sprited::path [file exists [gk::files::abs $rel]]
} {{} 0}

# A reload during a stroke keeps the pixels of the stroke.
test sprited-reload-keeps-stroke {
    set rel sprites/w2-stroke.sprite
    gk::sprite::save $rel [gk::sprite::new c64multi]
    gk::sprited::open $rel
    set ::gk::sprited::index 3
    gk::sprited::paintAt 0 0
    gk::sprited::reload $rel
    set px [string index [lindex [gk::sprite::frames $gk::sprited::d] 0 0] 0]
    gk::sprited::save
    file delete [gk::files::abs $rel]
    set px
} 3

# With no sprite open, the frame buttons and the canvas do nothing.
test sprited-no-sprite {
    set ::gk::sprited::d {}
    gk::sprited::addFrame 1
    gk::sprited::deleteFrame
    gk::sprited::step 1
    gk::sprited::press 8 8
    gk::sprited::release 8 8
    dict size $gk::sprited::d
} 0

# Delete on the last picture leaves it and says why.
test sprited-last-picture {
    set rel sprites/w2-one.sprite
    gk::sprite::save $rel [gk::sprite::new c64multi]
    gk::sprited::open $rel
    gk::sprited::deleteFrame
    set n [llength [gk::sprite::frames [gk::sprite::load $rel]]]
    file delete [gk::files::abs $rel]
    list $n [$gk::sprited::w.main.body.tb.c.f.problems cget -text]
} {1 {A sprite needs at least one picture.}}

test sprited-speed-range {
    gk::sprited::open sprites/moth.sprite
    set gk::sprited::fps 99
    gk::sprited::setFps
    $gk::sprited::w.main.body.tb.c.f.problems cget -text
} {Speed is 1 to 30.}

# The Speed box accepts a decimal number only, and the file gets it as a
# plain number.
test sprited-speed-decimal {
    set rel sprites/w3-speed.sprite
    gk::sprite::save $rel [gk::sprite::new c64multi]
    gk::sprited::open $rel
    set out {}
    foreach v {0x10 1e1 12 007} {
        set gk::sprited::fps $v
        gk::sprited::setFps
        lappend out $gk::sprited::fps [dict get [gk::sprite::load $rel] fps]
    }
    file delete [gk::files::abs $rel]
    set out
} {8 8 8 8 12 12 7 7}

# A tile set has no speed: the Speed box goes back to 8 and a message
# explains it.
test sprited-speed-tiles {
    set rel tilesets/w3-speed.tiles
    set t [list [dict create key a name A solid 0 rows [lrepeat 8 00000000]]]
    gk::sprite::save $rel [dict create target c64 palette {0 1 2 3} tiles $t]
    gk::sprited::open $rel
    set gk::sprited::fps 12
    gk::sprited::setFps
    set out [list $gk::sprited::fps [dict exists [gk::sprite::load $rel] fps] \
        [$gk::sprited::w.main.body.tb.c.f.problems cget -text]]
    file delete [gk::files::abs $rel]
    set out
} {8 0 {Tile pictures do not move, so they have no speed.}}

# A fast drag gives few motion events: the stroke paints each pixel of
# the line between them, and also when the pointer leaves the frame and
# comes back. A pixel of this sprite is 10 by 10 on the canvas.
test sprited-fast-stroke {
    set rel sprites/w3-stroke.sprite
    gk::sprite::save $rel [gk::sprite::new c64hires]
    gk::sprited::open $rel
    set ::gk::sprited::zoom 10
    set ::gk::sprited::index 1
    set ::gk::sprited::tool paint
    # Row 0, columns 0 to 6. Then a diagonal in rows 2 to 5.
    foreach {x0 y0 x1 y1} {13 13 73 13 13 33 43 63} {
        gk::sprited::press $x0 $y0
        gk::sprited::motion $x1 $y1
        gk::sprited::release $x1 $y1
    }
    # Row 8 to the left edge and out of the frame, then back in row 10.
    gk::sprited::press 43 93
    gk::sprited::motion -17 93
    gk::sprited::motion -17 113
    gk::sprited::motion 23 113
    gk::sprited::release 23 113
    set f [lindex [gk::sprite::frames [gk::sprite::load $rel]] 0]
    file delete [gk::files::abs $rel]
    lmap y {0 1 2 3 4 5 6 8 9 10} {string range [lindex $f $y] 0 7}
} {11111110 00000000 10000000 01000000 00100000 00010000 00000000 11110000 00000000 11000000}

# A click between two swatches, or above or under them, picks no color.
test sprited-swatch-gaps {
    set rel sprites/w3-swatch.sprite
    gk::sprite::save $rel [gk::sprite::new c64multi]
    gk::sprited::open $rel
    set out {}
    foreach {x y} {46 20 94 20 190 20 2 20 20 1 20 52 20 66 4 4 44 40 120 20 188 20} {
        set ::gk::sprited::index 1
        gk::sprited::swatchClick $x $y
        lappend out $gk::sprited::index
    }
    file delete [gk::files::abs $rel]
    set out
} {1 1 1 1 1 1 1 0 0 2 3}

# The preview stops when the file opened has no pictures.
test sprited-tiles-stop-preview {
    gk::sprited::open sprites/moth.sprite
    gk::sprited::togglePlay
    set rel tilesets/w2-stop.tiles
    set t [list [dict create key a name A solid 0 rows [lrepeat 8 00000000]]]
    gk::sprite::save $rel [dict create target c64 palette {0 1 2 3} tiles $t]
    gk::sprited::open $rel
    set out [list $gk::sprited::playing [$gk::sprited::w.main.body.tb.c.f.anim.play cget -text]]
    file delete [gk::files::abs $rel]
    set out
} {0 Play}

# The palette of a NES sprite has 8 columns of 20 pixels: the cell of
# column 7, row 7 is color 63.
test sprited-palette-nes {
    set rel sprites/w2-nes.sprite
    gk::sprite::save $rel [gk::sprite::new nes]
    gk::sprited::open $rel
    set ::gk::sprited::index 1
    gk::sprited::paletteClick 147 147
    set pal [dict get [gk::sprite::load $rel] palette]
    file delete [gk::files::abs $rel]
    lindex $pal 1
} 63

# A click in the margin right of the palette grid selects no color.
test sprited-palette-margin {
    gk::sprite::save sprites/w2-margin.sprite [gk::sprite::new c64multi]
    gk::sprited::open sprites/w2-margin.sprite
    set ::gk::sprited::index 1
    set before [dict get [gk::sprite::load sprites/w2-margin.sprite] colors mc1]
    gk::sprited::paletteClick 197 5
    set after [dict get [gk::sprite::load sprites/w2-margin.sprite] colors mc1]
    file delete [gk::files::abs sprites/w2-margin.sprite]
    list $before $after
} {2 2}

# The right button of macOS (Button-2) picks a color too.
test sprited-eyedrop-button {
    expr {[bind $gk::sprited::w.main.body.c <ButtonPress-2>] ne ""}
} 1

# A tile set's new tile names stay unique after a frame is added.
test tiles-names-unique {
    set t [list [dict create key a name tile1 solid 0 rows [lrepeat 8 00000000]] \
        [dict create key b name tile2 solid 0 rows [lrepeat 8 00000000]]]
    set d [dict create target c64 palette {0 1 2 3} tiles $t]
    set names {}
    foreach x [dict get [gk::sprite::withFrames $d [lrepeat 3 [lrepeat 8 00000000]]] tiles] {
        lappend names [dict get $x name]
    }
    set names
} {tile1 tile2 tile3}

# A C64 character set: 4 x 8 multicolor characters, 3 shared colors,
# and the color RAM of each character (0 to 7).
proc ::gk::test::charset {} {
    dict create target c64 mode chars palette {0 11 12} tiles [list \
        [dict create key A name brick solid 1 color 2 rows {3333 3113 3113 3333 1331 1221 1331 3333}] \
        [dict create key B name sky solid 0 color 6 rows [lrepeat 8 0000]]]
}

test chars-codec {
    set b [gamekit::sprite encode c64char {0123 3210 0000 1111 2222 3333 0303 1212}]
    binary scan $b cu* bytes
    list $bytes [gamekit::sprite decode c64char $b]
} {{27 228 0 85 170 255 51 102} {0123 3210 0000 1111 2222 3333 0303 1212}}

test chars-check {
    set d [::gk::test::charset]
    set good [gk::sprite::check $d]
    set bad [dict replace $d palette {0 11 12 1}]
    set t [lindex [dict get $bad tiles] 0]
    dict set t color 9
    dict set t rows {33333333 3113}
    dict set bad tiles [lreplace [dict get $bad tiles] 0 0 $t]
    list $good [gk::sprite::check $bad]
} {{} {{frame 0 row 0 col 0: wrong row count} {frame 0 row 0 col 0: wrong row width} {the palette of a character set has 4 colors: it must have 3 (bg, mc1, mc2)} {tile 0: the color RAM of a multicolor character is 0 to 7, because bit 3 turns on multicolor}}}

test chars-colors {
    set d [::gk::test::charset]
    set pal [gamekit::palette c64]
    list [expr {[gk::sprite::colors $d 0] eq [list [lindex $pal 0] [lindex $pal 11] [lindex $pal 12] [lindex $pal 2]]}] \
        [expr {[lindex [gk::sprite::colors $d 1] 3] eq [lindex $pal 6]}] [gk::sprite::wide $d] [gk::sprite::indexNames $d]
} {1 1 2 {bg mc1 mc2 {color RAM}}}

# The editor: a new character set, and the color RAM of a character
# from the palette grid, where only the first 8 colors are allowed.
test chars-editor {
    gk::sprited::create chars
    set rel $gk::sprited::path
    set gk::sprited::index 3
    # The palette grid of the C64 has 8 columns of 24 pixels.
    gk::sprited::paletteClick [expr {2 + 5 * 24 + 4}] 6
    set c1 [dict get [lindex [dict get [gk::sprite::load $rel] tiles] 0] color]
    gk::sprited::paletteClick [expr {2 + 1 * 24 + 4}] [expr {2 + 24 + 4}]
    set c2 [dict get [lindex [dict get [gk::sprite::load $rel] tiles] 0] color]
    set msg [$gk::sprited::w.main.body.tb.c.f.problems cget -text]
    file delete [gk::files::abs $rel]
    list [string match tilesets/new-*.tiles $rel] $c1 $c2 $msg
} {1 5 5 {Only colors 0 to 7 can be the sprite's own color.}}

# A level drawn from a character set exports the characters, the
# screen codes, and the color RAM of each character with bit 3 set.
test chars-level-export {
    gk::sprite::save tilesets/chars.tiles [::gk::test::charset]
    set d [gk::level::new side 40 25]
    dict set d tileset chars
    dict set d layers ground [lrepeat 25 [string repeat B 40]]
    set d [gk::level::box $d ground 0 24 39 24 A 1]
    gk::level::save levels/charlvl.level $d
    set text [gk::c64::exportLevel levels/charlvl.level]
    set files [gk::c64::export]
    file delete [gk::files::abs tilesets/chars.tiles] [gk::files::abs levels/charlvl.level]
    regexp {ztcl::board::data 0xC400 \{([^\}]*)\}} $text -> screen
    regexp {set level_charlvl_colors \{([^\}]*)\}} $text -> colors
    list [llength $screen] [lindex $screen 0] [lindex $screen end] $colors \
        [string match "*ztcl::board::data 0xC800 \{255 215 *" $text] [lsearch -inline $files *charlvl*] \
        [catch {gk::c64::exportLevel levels/garden-1.level} m] $m
} {1000 1 0 {10 14 9 9} 1 build/level-charlvl-c64.tcl 1 {the level garden-1 has no C64 character set: its tile set needs mode chars}}

# Add Frame in a tile set keeps each tile with its own key, name, solid,
# and rows: the new frame gets a tile dict of its own at the same index.
test tiles-add-frame-keeps-tiles {
    set rel tilesets/abc-add.tiles
    set t [list [dict create key a name A solid 1 rows [lrepeat 8 11111111]] \
        [dict create key b name B solid 0 rows [lrepeat 8 22222222]] \
        [dict create key c name C solid 0 rows [lrepeat 8 33333333]]]
    gk::sprite::save $rel [dict create target c64 palette {0 1 2 3} tiles $t]
    gk::sprited::open $rel
    set gk::sprited::frame 0
    gk::sprited::addFrame
    set out [dict get [gk::sprite::load $rel] tiles]
    file delete [gk::files::abs $rel]
    lmap x $out {list [dict get $x key] [dict get $x name] [dict get $x solid] [lindex [dict get $x rows] 0]}
} {{a A 1 11111111} {A tile1 0 00000000} {b B 0 22222222} {c C 0 33333333}}

# Add Frame in a tile set with no free key refuses and leaves the tiles
# and shows the reason in the problems of the editor.
test tiles-add-frame-no-key {
    set rel tilesets/full-add.tiles
    set keys [split ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 ""]
    set t {}
    foreach k $keys {lappend t [dict create key $k name t solid 0 rows [lrepeat 8 0000]]}
    gk::sprite::save $rel [dict create target c64 palette {0 1 2 3} tiles $t]
    gk::sprited::open $rel
    set gk::sprited::frame 0
    set before [llength [dict get [gk::sprite::load $rel] tiles]]
    gk::sprited::addFrame
    set after [llength [dict get [gk::sprite::load $rel] tiles]]
    file delete [gk::files::abs $rel]
    list $before $after [string match "*no free key*" [lindex $gk::sprited::problems 0]]
} {62 62 1}
