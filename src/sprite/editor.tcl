# The Sprites tab: the editor of the sprites and the tile sets.
#
# The list at the left has each sprite and each tile set. The canvas has
# the pixels of one frame (or one tile), at the zoom of the editor; a
# pixel of a C64 multicolor sprite is two wide, as on the screen. The
# four swatches are the color indexes, and the grid under them is the
# palette of the target: click an index, then a color of the grid, to
# set the color of that index. The strip at the bottom has each frame.
#
# Paint: button 1 sets pixels to the index of the swatch, and button 3
# picks the index of a pixel. Select: a drag of button 1 makes a
# rectangle, and the selection gets the frame, the rectangle, and its
# pixels. The editor writes the file at the end of each stroke.
#
# The preview at the right plays the frames at the speed of the sprite
# (`fps`, frames a second): the big Play button starts and stops it, and
# the Speed box sets the speed, which goes in the file. A tile set has no
# animation and no preview.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::sprited {
    variable w ""
    variable path ""
    variable d {}
    variable frame 0
    variable index 1
    variable tool paint
    variable zoom 16
    variable start {}
    # The last point of a paint stroke, in pixels of the frame.
    variable last {}
    variable dirty 0
    variable problems ""
    variable files {}
    variable images {}
    # The preview: the frame that it shows, its timer, and its scale.
    variable anim 0
    variable timer ""
    variable playing 0
    variable fps 8
    # The text of the Speed label: the speed of the sprite, in words.
    variable speedText ""
}

proc gk::sprited::build {w} {
    set ::gk::sprited::w $w
    ttk::frame $w
    ttk::frame $w.side
    listbox $w.side.list -width 18 -exportselection 0 -activestyle none
    bind $w.side.list <<ListboxSelect>> gk::sprited::pick
    ttk::menubutton $w.side.new -text "New" -menu $w.side.new.m
    menu $w.side.new.m -tearoff 0
    foreach {label fmt} {"Monster or hero (8 colors)" c64multi "Simple picture (1 color)" c64hires "NES monster or hero" nes "Tile pictures for a world" tiles "Letters and numbers" chars} {
        $w.side.new.m add command -label $label -command [list gk::sprited::create $fmt]
    }
    pack $w.side.new -side bottom -fill x -padx 4 -pady 4
    pack $w.side.list -side top -fill both -expand 1 -padx 4 -pady 4

    ttk::frame $w.main
    ttk::frame $w.main.bar
    ttk::label $w.main.bar.name -text "" -font [gk::theme::font bold]
    ttk::frame $w.main.bar2
    ttk::button $w.main.bar2.prev -text "Back" -command {gk::sprited::step -1}
    ttk::label $w.main.bar2.frame -text "" -anchor center
    ttk::button $w.main.bar2.next -text "Next" -command {gk::sprited::step 1}
    ttk::button $w.main.bar2.add -text "+ New picture" -command gk::sprited::addFrame
    ttk::button $w.main.bar2.dup -text "Copy picture" -command {gk::sprited::addFrame 1}
    ttk::button $w.main.bar2.del -text "Delete picture" -command gk::sprited::deleteFrame
    pack $w.main.bar.name -side left -padx {0 12}
    foreach b {prev frame next add dup del} {pack $w.main.bar2.$b -side left -padx 1}

    ttk::frame $w.main.body
    canvas $w.main.body.c -background [gk::theme::color canvas] -highlightthickness 0 -width 200 -height 160
    # The tools scroll when the window is short.
    gk::scroll::column $w.main.body.tb
    ttk::frame $w.main.body.tb.c.f.mode
    ttk::radiobutton $w.main.body.tb.c.f.mode.paint -text Paint -value paint -variable gk::sprited::tool
    ttk::radiobutton $w.main.body.tb.c.f.mode.select -text Select -value select -variable gk::sprited::tool
    pack $w.main.body.tb.c.f.mode.paint $w.main.body.tb.c.f.mode.select -side left -padx 4
    ttk::label $w.main.body.tb.c.f.mode.zl -text "Zoom"
    ttk::button $w.main.body.tb.c.f.mode.zin -text "Bigger" -command {gk::sprited::zoomBy 2}
    ttk::button $w.main.body.tb.c.f.mode.zout -text "Smaller" -command {gk::sprited::zoomBy 0.5}
    pack $w.main.body.tb.c.f.mode.zin $w.main.body.tb.c.f.mode.zout -side right -padx 1
    pack $w.main.body.tb.c.f.mode.zl -side right -padx {12 4}
    canvas $w.main.body.tb.c.f.sw -width 200 -height 70 -highlightthickness 0 -background [gk::theme::color canvas]
    ttk::label $w.main.body.tb.c.f.help -text "1. Click a box.  2. Click a color." -font [gk::theme::font body]
    canvas $w.main.body.tb.c.f.pal -width 200 -height 120 -highlightthickness 0 -background [gk::theme::color canvas]
    ttk::label $w.main.body.tb.c.f.hint -text "Click a box to paint it. Right-click a box to take its color. Try Play to see it move." -wraplength 200 -justify left -font [gk::theme::font body]
    ttk::label $w.main.body.tb.c.f.problems -text "" -wraplength 200 -justify left -font [gk::theme::font body]
    pack $w.main.body.tb.c.f.mode $w.main.body.tb.c.f.sw $w.main.body.tb.c.f.help $w.main.body.tb.c.f.pal -side top -anchor w -pady 2
    pack $w.main.body.tb.c.f.hint -side top -anchor w -pady 2
    pack $w.main.body.tb.c.f.problems -side top -anchor w -pady 8 -fill x
    ttk::frame $w.main.body.tb.c.f.anim
    image create photo gk_sprite_backdrop -width 192 -height 192
    makeBackdrop
    image create photo gk_sprite_preview -width 192 -height 192
    ttk::label $w.main.body.tb.c.f.anim.img -image gk_sprite_preview
    ttk::button $w.main.body.tb.c.f.anim.play -text "Play" -style Big.TButton -command gk::sprited::togglePlay
    ttk::spinbox $w.main.body.tb.c.f.anim.fps -from 1 -to 30 -width 4 -textvariable gk::sprited::fps -command gk::sprited::setFps
    bind $w.main.body.tb.c.f.anim.fps <Return> gk::sprited::setFps
    ttk::label $w.main.body.tb.c.f.anim.sl -textvariable gk::sprited::speedText
    grid $w.main.body.tb.c.f.anim.img - -sticky w
    grid $w.main.body.tb.c.f.anim.play $w.main.body.tb.c.f.anim.fps -sticky w -padx 2 -pady 4
    grid $w.main.body.tb.c.f.anim.sl - -sticky w -padx 2
    pack $w.main.body.tb.c.f.anim -side top -anchor w -pady 8
    pack $w.main.body.tb -side right -fill y -padx 8
    pack $w.main.body.c -side left -fill both -expand 1

    canvas $w.main.strip -height 90 -highlightthickness 0 -background [gk::theme::color panel]
    pack $w.main.bar -side top -fill x -padx 6 -pady {6 2}
    pack $w.main.bar2 -side top -fill x -padx 6 -pady {0 6}
    pack $w.main.strip -side bottom -fill x -padx 6 -pady 6
    ttk::label $w.main.stripl -text "Pictures that make the movie" -font [gk::theme::font body]
    pack $w.main.stripl -side bottom -anchor w -padx 6
    pack $w.main.body -side top -fill both -expand 1 -padx 6

    pack $w.side -side left -fill y
    pack $w.main -side left -fill both -expand 1

    set c $w.main.body.c
    bind $c <ButtonPress-1> {gk::sprited::press %x %y}
    bind $c <B1-Motion> {gk::sprited::motion %x %y}
    bind $c <ButtonRelease-1> {gk::sprited::release %x %y}
    bind $c <ButtonPress-3> {gk::sprited::eyedrop %x %y}
    bind $c <ButtonPress-2> {gk::sprited::eyedrop %x %y}
    bind $c <Configure> gk::sprited::resized
    bind $w.main.body.tb.c.f.sw <ButtonPress-1> {gk::sprited::swatchClick %x %y}
    bind $w.main.body.tb.c.f.pal <ButtonPress-1> {gk::sprited::paletteClick %x %y}
    bind $w.main.strip <ButtonPress-1> {gk::sprited::stripClick %x %y}
    refreshList
    return $w
}

proc gk::sprited::refreshList {} {
    variable w
    variable files
    variable path
    set files [concat [gk::files::assets sprite] [gk::files::assets tiles]]
    $w.side.list delete 0 end
    foreach f $files {$w.side.list insert end [file tail $f]}
    set i [lsearch -exact $files $path]
    if {$i >= 0} {$w.side.list selection set $i}
}

proc gk::sprited::pick {} {
    variable w
    variable files
    set i [lindex [$w.side.list curselection] 0]
    if {$i eq ""} return
    open [lindex $files $i]
}

proc gk::sprited::open {rel {frame 0}} {
    variable path $rel
    variable d
    set ::gk::sprited::frame $frame
    variable problems
    variable index
    set d [gk::sprite::load $rel]
    set n [llength [gk::sprite::frames $d]]
    if {$frame >= $n} {set ::gk::sprited::frame [expr {max(0, $n - 1)}]}
    set problems [gk::sprite::check $d]
    # A color index of the last sprite can be out of range for this one.
    if {$index >= [llength [gk::sprite::indexNames $d]]} {set index 0}
    if {![dict exists $d frames]} stopPlay
    set ::gk::sprited::fps [expr {[dict exists $d fps] ? [dict get $d fps] : 8}]
    set ::gk::sprited::anim 0
    setSpeedText
    refreshList
    variable fit 1
    fitZoom
    draw
}

# A new size of the canvas fits the frame again, until a zoom button
# sets the zoom by hand.
proc gk::sprited::resized {} {
    variable fit
    if {[info exists fit] && $fit && [dict size $::gk::sprited::d]} {fitZoom}
    draw
}

# Reads the file again after a change on the disk.
proc gk::sprited::reload {rel} {
    variable path
    variable d
    variable dirty
    # A stroke in progress keeps its pixels: release saves them.
    if {$rel eq $path && $dirty} return
    if {$rel eq $path && [file exists [gk::files::abs $rel]]} {
        open $rel $::gk::sprited::frame
    } elseif {$rel eq $path} {
        # The open file is gone: no later stroke or Save may write it back.
        set path ""
        set d {}
        refreshList
    } elseif {[gk::files::kindOf $rel] in {sprite tiles}} {
        refreshList
    }
}

proc gk::sprited::create {fmt} {
    set dir [expr {$fmt in {tiles chars} ? "tilesets" : "sprites"}]
    set ext [expr {$fmt in {tiles chars} ? ".tiles" : ".sprite"}]
    set n 1
    while {[file exists [gk::files::abs $dir/new-$n$ext]]} {incr n}
    if {$fmt eq "chars"} {
        set d [dict create target c64 mode chars palette {0 11 12} tiles [list [dict create key A name char0 solid 0 color 1 rows [lrepeat 8 0000]]]]
    } elseif {$fmt eq "tiles"} {
        set target [dict get [gk::files::project] target]
        set pal [expr {$target eq "nes" ? {0x0f 0x00 0x10 0x30} : {0 11 12 1}}]
        set d [dict create target $target palette $pal tiles [list [dict create key A name tile0 solid 0 rows [lrepeat 8 00000000]]]]
    } else {
        set d [gk::sprite::new $fmt]
    }
    gk::sprite::save $dir/new-$n$ext $d
    open $dir/new-$n$ext
}

# The size of a pixel on the canvas: {width height}.
proc gk::sprited::cell {} {
    variable d
    variable zoom
    if {[gk::sprite::wide $d] == 2} {return [list [expr {$zoom * 2}] $zoom]}
    return [list $zoom $zoom]
}

proc gk::sprited::fitZoom {} {
    variable d
    variable zoom
    set f [lindex [gk::sprite::frames $d] 0]
    set h [llength $f]
    set wpx [string length [lindex $f 0]]
    set wpx [expr {$wpx * [gk::sprite::wide $d]}]
    # Fit the frame in the canvas, with the origin margin of 8 on each side.
    variable w
    set cw 420
    set ch 420
    if {[winfo exists $w.main.body.c] && [winfo width $w.main.body.c] > 50} {
        set cw [expr {[winfo width $w.main.body.c] - 16}]
        set ch [expr {[winfo height $w.main.body.c] - 16}]
    }
    set zoom [expr {max(4, min(32, $cw / max($wpx, 1), $ch / max($h, 1)))}]
}

proc gk::sprited::zoomBy {k} {
    variable zoom
    variable fit 0
    set zoom [expr {max(2, min(48, int($zoom * $k)))}]
    draw
}

proc gk::sprited::current {} {
    variable d
    variable frame
    lindex [gk::sprite::frames $d] $frame
}

proc gk::sprited::draw {} {
    variable w
    variable d
    variable frame
    variable path
    variable problems
    if {$w eq "" || ![dict size $d]} return
    if {!$::gk::sprited::playing} {
        set ::gk::sprited::anim $frame
        showPreview
    }
    set c $w.main.body.c
    $c delete all
    lassign [cell] cw ch
    set colors [gk::sprite::colors $d $frame]
    set f [current]
    set grid [gk::theme::color grid]
    set y 0
    foreach row $f {
        set x 0
        foreach ch_ [split $row ""] {
            set ix [expr {$ch_ eq "." ? 0 : $ch_}]
            set fill [lindex $colors $ix]
            $c create rectangle [expr {8 + $x * $cw}] [expr {8 + $y * $ch}] [expr {8 + ($x + 1) * $cw}] [expr {8 + ($y + 1) * $ch}] \
                -fill $fill -outline $grid -tags [list px p$x,$y]
            incr x
        }
        incr y
    }
    # The lines between the 8 x 8 tiles of an NES frame.
    if {[gk::sprite::target $d] eq "nes" || [dict exists $d tiles]} {
        set fw [string length [lindex $f 0]]
        set fh [llength $f]
        for {set x 8} {$x < $fw} {incr x 8} {$c create line [expr {8 + $x * $cw}] 8 [expr {8 + $x * $cw}] [expr {8 + $fh * $ch}] -fill [gk::theme::color dim] -width 2}
        for {set y 8} {$y < $fh} {incr y 8} {$c create line 8 [expr {8 + $y * $ch}] [expr {8 + $fw * $cw}] [expr {8 + $y * $ch}] -fill [gk::theme::color dim] -width 2}
    }
    markSelection
    set n [llength [gk::sprite::frames $d]]
    set kind [expr {[dict exists $d tiles] ? "tile" : "frame"}]
    set word [expr {$kind eq "tile" ? "Tile" : "Picture"}]
    $w.main.bar2.frame configure -text "$word [expr {$frame + 1}] of $n"
    set label "$path  [expr {[dict exists $d tiles] ? "tiles [dict get $d target]" : [dict get $d format]}]"
    if {[dict exists $d tiles]} {
        set t [lindex [dict get $d tiles] $frame]
        append label "  key [dict get $t key] [dict get $t name][expr {[dict get $t solid] ? " solid" : ""}]"
    }
    $w.main.bar.name configure -text $label
    $w.main.body.tb.c.f.problems configure -text [expr {[llength $problems] ? "Oops, look here:\n[join [lrange $problems 0 5] \n]" : "Looks good!"}]
    $w.main.body.tb.c.f.hint configure -text [expr {[isEmpty] ? "Click a box to paint it. Try Play to see it move." : ""}]
    drawSwatches
    drawPalette
    drawStrip
}

proc gk::sprited::markSelection {} {
    variable w
    variable path
    set c $w.main.body.c
    $c delete sel
    set s [gk::sel::get]
    if {![dict size $s] || [dict get $s editor] ne "sprite" || [dict get $s file] ne $path || [dict get $s frame] != $::gk::sprited::frame} return
    lassign [dict get $s rect] x0 y0 x1 y1
    lassign [cell] cw ch
    gk::theme::mark $c [expr {8 + $x0 * $cw}] [expr {8 + $y0 * $ch}] [expr {8 + ($x1 + 1) * $cw}] [expr {8 + ($y1 + 1) * $ch}] sel
}

proc gk::sprited::drawSwatches {} {
    variable w
    variable d
    variable index
    set c $w.main.body.tb.c.f.sw
    $c delete all
    set colors [gk::sprite::colors $d $::gk::sprited::frame]
    set names [gk::sprite::indexNames $d]
    for {set i 0} {$i < [llength $names]} {incr i} {
        set x [expr {4 + $i * 48}]
        $c create rectangle $x 4 [expr {$x + 40}] 40 -fill [lindex $colors $i] -outline [expr {$i == $index ? [gk::theme::color select] : [gk::theme::color grid]}] -width [expr {$i == $index ? 3 : 1}]
    }
    # The name of the selected index: the names are too long for a box.
    $c create text 4 52 -text "Color: [plainName [lindex $names $index]]" -anchor nw -fill [gk::theme::color text] -font [gk::theme::font small]
}

# The name of a color index, in words a child reads. The
# file keeps the model name of the index (gk::sprite::indexNames).
proc gk::sprited::plainName {key} {
    switch -- $key {
        bg {return "Background"}
        mc1 {return "Shared 1"}
        mc2 {return "Shared 2"}
        sprite {return "Sprite color"}
        {color RAM} {return "Character color"}
    }
    return [lindex $key 0]
}

# True while every pixel of the sprite is index 0.
proc gk::sprited::isEmpty {} {
    variable d
    foreach f [gk::sprite::frames $d] {
        foreach row $f {
            if {[string trim $row {0.}] ne ""} {return 0}
        }
    }
    return 1
}

# The checkered backdrop of the preview: 8 pixel squares of the canvas
# and panel colors, drawn once.
proc gk::sprited::makeBackdrop {} {
    set a [gk::theme::color canvas]
    set b [gk::theme::color panel]
    set rows {}
    for {set y 0} {$y < 192} {incr y} {
        set line {}
        for {set x 0} {$x < 192} {incr x} {
            lappend line [expr {((($x / 8) + ($y / 8)) % 2) ? $a : $b}]
        }
        lappend rows $line
    }
    gk_sprite_backdrop put $rows
}

# The color numbers of the palette grid of the target.
proc gk::sprited::targetColors {} {
    variable d
    if {[gk::sprite::target $d] eq "nes"} {return [gamekit::palette nes]}
    return [gamekit::palette c64]
}

proc gk::sprited::drawPalette {} {
    variable w
    set c $w.main.body.tb.c.f.pal
    $c delete all
    set colors [targetColors]
    set cols 8
    set size [expr {[llength $colors] == 16 ? 24 : 20}]
    set i 0
    foreach col $colors {
        set x [expr {2 + ($i % $cols) * $size}]
        set y [expr {2 + ($i / $cols) * $size}]
        $c create rectangle $x $y [expr {$x + $size - 1}] [expr {$y + $size - 1}] -fill $col -outline [gk::theme::color grid]
        incr i
    }
    $c configure -height [expr {4 + ([llength $colors] / $cols) * $size}]
}

proc gk::sprited::drawStrip {} {
    variable w
    variable d
    variable frame
    set c $w.main.strip
    $c delete all
    variable images
    foreach img $images {image delete $img}
    set images {}
    set colors [gk::sprite::colors $d]
    set x 8
    set i 0
    set wide [gk::sprite::wide $d]
    foreach f [gk::sprite::frames $d] {
        set fh [llength $f]
        set fw [expr {[string length [lindex $f 0]] * $wide}]
        set s [expr {max(1, min(3, 72 / max($fh, $fw, 1)))}]
        set img [image create photo -width [expr {$fw * $s}] -height [expr {$fh * $s}]]
        lappend images $img
        $img put [scaled $f [gk::sprite::colors $d $i] $s $wide]
        $c create image $x 8 -image $img -anchor nw -tags [list frame f$i]
        if {$i == $frame} {
            $c create rectangle [expr {$x - 3}] 5 [expr {$x + $fw * $s + 2}] [expr {11 + $fh * $s}] -outline [gk::theme::color select] -width 3
        }
        incr x [expr {$fw * $s + 12}]
        incr i
    }
}

# The data of a photo of a frame: each pixel is `s` by `s`, and `wide`
# times wider.
proc gk::sprited::scaled {f colors s {wide 1}} {
    set data {}
    foreach row $f {
        set line {}
        foreach ch [split $row ""] {
            set col [lindex $colors [expr {$ch eq "." ? 0 : $ch}]]
            for {set k 0} {$k < $s * $wide} {incr k} {lappend line $col}
        }
        for {set k 0} {$k < $s} {incr k} {lappend data $line}
    }
    return $data
}

# The pixel position of a point of the canvas. It can be outside the
# frame.
proc gk::sprited::gridAt {x y} {
    lassign [cell] cw ch
    set c $::gk::sprited::w.main.body.c
    list [expr {int(floor(([$c canvasx $x] - 8) / $cw))}] [expr {int(floor(([$c canvasy $y] - 8) / $ch))}]
}

# The pixel of a point of the canvas, or {} outside the frame.
proc gk::sprited::pixelAt {x y} {
    variable d
    if {![dict size $d]} {return {}}
    set f [current]
    lassign [gridAt $x $y] px py
    if {$px < 0 || $py < 0 || $py >= [llength $f] || $px >= [string length [lindex $f 0]]} {return {}}
    return [list $px $py]
}

proc gk::sprited::press {x y} {
    variable tool
    variable start
    variable last
    set p [pixelAt $x $y]
    if {$p eq ""} return
    set start $p
    set last $p
    if {$tool eq "paint"} {paintAt {*}$p}
}

proc gk::sprited::motion {x y} {
    variable tool
    variable start
    variable d
    if {$start eq "" || ![dict size $d]} return
    if {$tool eq "paint"} {
        variable last
        set p [gridAt $x $y]
        paintLine {*}$last {*}$p
        set last $p
    } else {
        set p [pixelAt $x $y]
        if {$p eq ""} return
        variable w
        lassign $start x0 y0
        lassign $p x1 y1
        lassign [cell] cw ch
        set c $w.main.body.c
        $c delete sel
        gk::theme::mark $c [expr {8 + min($x0, $x1) * $cw}] [expr {8 + min($y0, $y1) * $ch}] [expr {8 + (max($x0, $x1) + 1) * $cw}] [expr {8 + (max($y0, $y1) + 1) * $ch}] sel {4 4}
    }
}

proc gk::sprited::release {x y} {
    variable tool
    variable start
    variable dirty
    if {$start eq ""} return
    set p [pixelAt $x $y]
    if {$p eq ""} {set p $start}
    if {$tool eq "paint"} {
        if {$dirty} save
    } else {
        lassign $start x0 y0
        lassign $p x1 y1
        selectRect [expr {min($x0, $x1)}] [expr {min($y0, $y1)}] [expr {max($x0, $x1)}] [expr {max($y0, $y1)}]
    }
    set start {}
}

# Paints the pixels of a line that are in the frame. A fast drag gives
# few motion events, so the line joins the points of two events. It has
# one pixel for each step of its longer axis.
proc gk::sprited::paintLine {x0 y0 x1 y1} {
    set f [current]
    set fw [string length [lindex $f 0]]
    set fh [llength $f]
    set n [expr {max(abs($x1 - $x0), abs($y1 - $y0))}]
    for {set i 0} {$i <= $n} {incr i} {
        set px [expr {$n ? int(round($x0 + double($x1 - $x0) * $i / $n)) : $x0}]
        set py [expr {$n ? int(round($y0 + double($y1 - $y0) * $i / $n)) : $y0}]
        if {$px >= 0 && $py >= 0 && $px < $fw && $py < $fh} {paintAt $px $py}
    }
}

proc gk::sprited::paintAt {px py} {
    variable d
    variable frame
    variable index
    variable dirty
    variable w
    set frames [gk::sprite::frames $d]
    set f [lindex $frames $frame]
    if {[gk::sprite::pixel $f $px $py] eq $index} return
    lset frames $frame [gk::sprite::setPixel $f $px $py $index]
    set d [gk::sprite::withFrames $d $frames]
    set dirty 1
    $w.main.body.tb.c.f.hint configure -text ""
    $w.main.body.c itemconfigure p$px,$py -fill [lindex [gk::sprite::colors $d $::gk::sprited::frame] $index]
}

proc gk::sprited::eyedrop {x y} {
    variable index
    set p [pixelAt $x $y]
    if {$p eq ""} return
    set v [gk::sprite::pixel [current] {*}$p]
    set index [expr {$v eq "." ? 0 : $v}]
    drawSwatches
}

proc gk::sprited::save {} {
    variable path
    variable d
    variable dirty
    variable problems
    gk::sprite::save $path $d
    set dirty 0
    set problems [gk::sprite::check $d]
    draw
}

# Sets the selection to a rectangle of the current frame.
proc gk::sprited::selectRect {x0 y0 x1 y1} {
    variable path
    variable frame
    variable d
    set f [current]
    set sel [dict create editor sprite file $path frame $frame rect [list $x0 $y0 $x1 $y1] \
        format [gk::sprite::codecFormat $d] pixels [gk::sprite::region $f $x0 $y0 $x1 $y1]]
    if {$x0 == $x1 && $y0 == $y1} {
        set v [gk::sprite::pixel $f $x0 $y0]
        set ix [expr {$v eq "." ? 0 : $v}]
        dict set sel index $ix
        dict set sel indexname [lindex [gk::sprite::indexNames $d] $ix]
    }
    if {[dict exists $d tiles]} {
        set t [lindex [dict get $d tiles] $frame]
        dict set sel tile [dict get $t key]
        dict set sel tilename [dict get $t name]
    }
    gk::sel::put $sel
    markSelection
    return $sel
}

proc gk::sprited::step {k} {
    variable frame
    variable d
    if {![dict size $d]} return
    set n [llength [gk::sprite::frames $d]]
    if {!$n} return
    set frame [expr {($frame + $k + $n) % $n}]
    draw
}

proc gk::sprited::addFrame {{copy 0}} {
    variable d
    variable frame
    variable problems
    if {![dict size $d]} return
    set frames [gk::sprite::frames $d]
    set f [lindex $frames $frame]
    if {!$copy} {set f [lrepeat [llength $f] [string repeat 0 [string length [lindex $f 0]]]]}
    if {[dict exists $d tiles]} {
        # A tile set pairs its frames with its tile dicts by index, so the
        # new frame needs its own tile dict at the same index.
        set tiles [dict get $d tiles]
        if {[catch {gk::sprite::nextKey $tiles} key]} {
            set problems [list "a tile set has no free key for a new tile: delete a tile first"]
            draw
            return
        }
        set t [dict create key $key name [gk::sprite::nextName $tiles] solid 0]
        if {[gk::sprite::chars $d]} {dict set t color 1}
        dict set d tiles [linsert $tiles [expr {$frame + 1}] $t]
    }
    set frames [linsert $frames [expr {$frame + 1}] $f]
    set d [gk::sprite::withFrames $d $frames]
    incr frame
    save
}

proc gk::sprited::deleteFrame {} {
    variable d
    variable frame
    if {![dict size $d]} return
    set frames [gk::sprite::frames $d]
    if {[llength $frames] < 2} {
        variable w
        $w.main.body.tb.c.f.problems configure -text "A sprite needs at least one picture."
        return
    }
    set frames [lreplace $frames $frame $frame]
    if {[dict exists $d tiles]} {
        dict set d tiles [lreplace [dict get $d tiles] $frame $frame]
    }
    set d [gk::sprite::withFrames $d $frames]
    set frame [expr {min($frame, [llength $frames] - 1)}]
    save
}

# A click on a swatch selects its index. The boxes are those of
# drawSwatches: 40 pixels wide with a gap of 8, from y 4 to 40.
proc gk::sprited::swatchClick {x y} {
    variable index
    variable d
    if {$x < 4 || ($x - 4) % 48 > 40 || $y < 4 || $y > 40} return
    set i [expr {int(($x - 4) / 48)}]
    if {$i < 0 || $i >= [llength [gk::sprite::indexNames $d]]} return
    set index $i
    drawSwatches
}

proc gk::sprited::paletteClick {x y} {
    variable d
    variable index
    set colors [targetColors]
    set cols 8
    set size [expr {[llength $colors] == 16 ? 24 : 20}]
    set col [expr {int(($x - 2) / $size)}]
    set row [expr {int(($y - 2) / $size)}]
    if {$col < 0 || $col >= $cols || $row < 0} return
    set n [expr {$row * $cols + $col}]
    if {$n >= [llength $colors]} return
    variable problems
    if {[gk::sprite::chars $d] && $index == 3} {
        # The color RAM of a multicolor character: 0 to 7 only.
        if {$n > 7} {
            variable w
            $w.main.body.tb.c.f.problems configure -text "Only colors 0 to 7 can be the sprite's own color."
            return
        }
        variable frame
        set tiles [dict get $d tiles]
        lset tiles $frame [dict replace [lindex $tiles $frame] color $n]
        dict set d tiles $tiles
    } elseif {[dict exists $d colors]} {
        set key [lindex [gk::sprite::indexNames $d] $index]
        dict set d colors $key $n
    } else {
        set pal [dict get $d palette]
        while {[llength $pal] < 4} {lappend pal 0}
        lset pal $index [expr {[gk::sprite::target $d] eq "nes" ? [format 0x%02x $n] : $n}]
        dict set d palette $pal
    }
    save
}

proc gk::sprited::stripClick {x y} {
    variable w
    variable frame
    set item [$w.main.strip find closest $x $y]
    foreach t [$w.main.strip gettags $item] {
        if {[regexp {^f(\d+)$} $t -> i]} {
            set frame $i
            draw
            return
        }
    }
}

# Starts or stops the preview.
proc gk::sprited::togglePlay {} {
    variable playing
    variable w
    variable timer
    set playing [expr {!$playing}]
    after cancel $timer
    $w.main.body.tb.c.f.anim.play configure -text [expr {$playing ? "Stop" : "Play"}]
    if {$playing} tick
}

# Stops the preview and sets the Play button to Play.
proc gk::sprited::stopPlay {} {
    variable w
    variable playing
    variable timer
    set playing 0
    after cancel $timer
    $w.main.body.tb.c.f.anim.play configure -text Play
}

# Shows the next frame in the preview, and comes back after 1/fps s
# while the preview plays.
proc gk::sprited::tick {} {
    variable d
    variable anim
    variable playing
    variable timer
    variable fps
    if {![dict size $d] || ![dict exists $d frames]} return
    set frames [gk::sprite::frames $d]
    set anim [expr {($anim + 1) % max(1, [llength $frames])}]
    showPreview
    if {$playing} {set timer [after [expr {int(1000 / max(1, $fps))}] gk::sprited::tick]}
}

# Puts frame `anim` in the photo of the preview, as big as fits 96 pixels.
proc gk::sprited::showPreview {} {
    variable d
    variable anim
    if {![dict exists $d frames]} {gk_sprite_preview copy gk_sprite_backdrop; return}
    set frames [gk::sprite::frames $d]
    set f [lindex $frames [expr {$anim % max(1, [llength $frames])}]]
    set wide [gk::sprite::wide $d]
    set fw [expr {[string length [lindex $f 0]] * $wide}]
    # The picture is as big as fits in 192 pixels, in whole pixels, and
    # it is centered on the checkered backdrop.
    set s [expr {max(1, 192 / max([llength $f], $fw, 1))}]
    set x0 [expr {(192 - $fw * $s) / 2}]
    set y0 [expr {(192 - [llength $f] * $s) / 2}]
    gk_sprite_preview copy gk_sprite_backdrop
    gk_sprite_preview put [scaled $f [gk::sprite::colors $d [expr {$anim % max(1, [llength $frames])}]] $s $wide] -to $x0 $y0
}

# The Speed label reads the speed of the sprite.
proc gk::sprited::setSpeedText {} {
    variable d
    variable fps
    variable speedText
    set n [expr {[dict exists $d fps] ? [dict get $d fps] : $fps}]
    set speedText "Speed: $n pictures a second"
}

# The speed of the Speed box goes in the file, as a decimal number.
proc gk::sprited::setFps {} {
    variable d
    variable fps
    variable w
    if {![regexp {^0*([1-9][0-9]?)$} $fps -> n] || $n > 30} {
        $w.main.body.tb.c.f.problems configure -text "Speed is 1 to 30."
        set fps [expr {[dict exists $d fps] ? [dict get $d fps] : 8}]
        setSpeedText
        return
    }
    if {![dict exists $d frames]} {
        set fps 8
        setSpeedText
        if {[dict exists $d tiles]} {
            $w.main.body.tb.c.f.problems configure -text "Tile pictures do not move, so they have no speed."
        }
        return
    }
    set fps $n
    dict set d fps $n
    setSpeedText
    save
}
