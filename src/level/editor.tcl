# The Levels tab: the editor of the levels.
#
# The canvas shows the level as the game has it: the tiles of each
# layer from the tile set, the objects with the first frame of the
# sprite of their `type` when the project has one (else a box with the
# kind), and for a topdown level the grid of the rooms and their exits.
#
# Select (the default tool): a click gives the selection of
# `gk::level::hit` for the cell, marks it, and shows its text under the
# canvas, so the person can click a part and name it to the agent with
# "this". The layer buttons limit the click to one layer. With "Objects"
# off, a click, a drag, and a shift-click skip the objects. Paint: a
# click or a drag sets the cell of the layer to the tile of the strip.
# Fill: a click fills the area of the same tile. Line and Box: a drag
# from one cell to another. Copy: a drag copies the tiles of a box;
# Paste: a click puts them with their top left at the cell. The tools
# change the layer of the layer buttons, or the top layer.
#
# The black and white squares at the right edge, the bottom edge, and
# the corner of the map change its size: a drag puts the edge at the
# cell under the pointer. A drag that would leave an object outside
# stops at the object, and the text under the canvas says why; a
# topdown level changes by whole rooms.
#
# Colors (NES levels): the row of the 4 color sets is under the map.
# Click a set, then click or drag on the map: the area of 2 x 2 tiles
# under the pointer takes that set, as the attribute table of the NES
# does. The map shows each tile in the colors of its area, and with
# Colors on, the number of the set of each area.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::leveled {
    variable w ""
    variable path ""
    variable d {}
    variable ts {}
    variable zoom 3
    variable layer ""
    variable objects 1
    variable tool select
    variable paintkey ""
    variable images {}
    variable tileimg {}
    variable files {}
    variable problems {}
    variable dirty 0
    variable start {}
    variable clip {}
    variable resizing ""
    variable note ""
    variable noColors "Only NES levels have color sets. A C64 level takes its colors from the tile set."
    variable synced {}
    variable colorset 0
    variable cursor {0 0}
}

proc gk::leveled::build {w} {
    set ::gk::leveled::w $w
    ttk::frame $w
    ttk::frame $w.side
    listbox $w.side.list -width 18 -exportselection 0 -activestyle none
    bind $w.side.list <<ListboxSelect>> gk::leveled::pickFile
    ttk::menubutton $w.side.new -text "New" -menu $w.side.new.m
    menu $w.side.new.m -tearoff 0
    $w.side.new.m add command -label "Side scroller" -command {gk::leveled::create side}
    $w.side.new.m add command -label "Top-down rooms" -command {gk::leveled::create topdown}
    $w.side.new.m add command -label "First person" -command {gk::leveled::create firstperson}
    pack $w.side.new -side bottom -fill x -padx 4 -pady 4
    pack $w.side.list -side top -fill both -expand 1 -padx 4 -pady 4

    ttk::frame $w.main
    ttk::frame $w.main.bar
    ttk::label $w.main.bar.name -text "" -font [gk::theme::font bold]
    ttk::frame $w.main.bar2
    ttk::frame $w.main.bar2.layers
    ttk::checkbutton $w.main.bar2.objs -text "Objects" -variable gk::leveled::objects
    ttk::radiobutton $w.main.bar2.select -text Select -value select -variable gk::leveled::tool
    ttk::radiobutton $w.main.bar2.paint -text Paint -value paint -variable gk::leveled::tool
    foreach {t label} {fill Fill line Line box Box copy Copy paste Paste colors Colors} {
        ttk::radiobutton $w.main.bar2.$t -text $label -value $t -variable gk::leveled::tool
    }
    ttk::button $w.main.bar2.zin -text "+" -width 2 -command {gk::leveled::zoomBy 1}
    ttk::button $w.main.bar2.zout -text "-" -width 2 -command {gk::leveled::zoomBy -1}
    pack $w.main.bar.name -side left -padx {0 12}
    # The layers are packed first, so Tk keeps their width when the
    # window is narrow.
    pack $w.main.bar2.layers -side left
    pack $w.main.bar2.zin $w.main.bar2.zout -side right -padx 1
    $w.main.bar2.colors configure -command gk::leveled::pickColors
    pack $w.main.bar2.colors $w.main.bar2.paste $w.main.bar2.copy $w.main.bar2.box $w.main.bar2.line $w.main.bar2.fill $w.main.bar2.paint $w.main.bar2.select $w.main.bar2.objs -side right -padx 4

    ttk::frame $w.main.view
    canvas $w.main.view.c -background [gk::theme::color canvas] -highlightthickness 0 -width 200 -height 100 \
        -xscrollcommand [list $w.main.view.x set] -yscrollcommand [list $w.main.view.y set]
    ttk::scrollbar $w.main.view.x -orient horizontal -command [list $w.main.view.c xview]
    ttk::scrollbar $w.main.view.y -orient vertical -command [list $w.main.view.c yview]
    grid $w.main.view.c -row 0 -column 0 -sticky nsew
    grid $w.main.view.y -row 0 -column 1 -sticky ns
    grid $w.main.view.x -row 1 -column 0 -sticky ew
    grid rowconfigure $w.main.view 0 -weight 1
    grid columnconfigure $w.main.view 0 -weight 1

    canvas $w.main.tiles -height 44 -highlightthickness 0 -background [gk::theme::color panel]
    canvas $w.main.sets -height 64 -highlightthickness 0 -background [gk::theme::color panel]
    bind $w.main.sets <ButtonPress-1> {gk::leveled::setClick %x %y}
    ttk::label $w.main.info -text "Click a tile or an object to select it." -anchor w -justify left -wraplength 900
    # The text wraps to the width of the window, which can be narrower than 900 px.
    bind $w.main.info <Configure> {%W configure -wraplength [expr {max(100, %w - 16)}]}
    pack $w.main.bar -side top -fill x -padx 6 -pady {6 2}
    pack $w.main.bar2 -side top -fill x -padx 6 -pady {0 6}
    gk::thingsui::build $w.main.things
    gk::view3d::build $w.main.fp
    pack $w.main.info -side bottom -fill x -padx 8 -pady 6
    pack $w.main.things -side bottom -fill x -padx 6
    pack $w.main.tiles -side bottom -fill x -padx 6
    pack $w.main.sets -side bottom -fill x -padx 6 -pady {4 0}
    pack $w.main.view -side top -fill both -expand 1 -padx 6

    pack $w.side -side left -fill y
    pack $w.main -side left -fill both -expand 1

    set c $w.main.view.c
    $c configure -takefocus 1
    bind $c <ButtonPress-1> {focus %W; gk::leveled::press %x %y}
    # The keys move a cursor cell; Return or space presses the tool there.
    foreach k {Left Right Up Down Return space} {bind $c <KeyPress-$k> {gk::leveled::key %K}}
    bind $c <B1-Motion> {gk::leveled::motion %x %y}
    bind $c <ButtonRelease-1> {gk::leveled::release %x %y}
    bind $c <Shift-ButtonPress-1> {gk::leveled::shiftClick %x %y}
    bind $c <MouseWheel> {gk::leveled::wheel %D %s}
    bind $w.main.tiles <ButtonPress-1> {gk::leveled::tileClick %x %y}
    refreshList
    return $w
}

proc gk::leveled::refreshList {} {
    variable w
    variable files
    variable path
    set files [gk::files::assets level]
    $w.side.list delete 0 end
    foreach f $files {$w.side.list insert end [file tail $f]}
    set i [lsearch -exact $files $path]
    if {$i >= 0} {$w.side.list selection set $i}
}

proc gk::leveled::pickFile {} {
    variable w
    variable files
    set i [lindex [$w.side.list curselection] 0]
    if {$i eq ""} return
    open [lindex $files $i]
}

proc gk::leveled::create {kind} {
    set n 1
    while {[file exists [gk::files::abs levels/new-$n.level]]} {incr n}
    set size [dict get {side {48 14} topdown {32 22} firstperson {16 16}} $kind]
    set d [gk::level::new $kind {*}$size]
    set tilesets [gk::files::assets tiles]
    if {[llength $tilesets]} {dict set d tileset [file rootname [file tail [lindex $tilesets 0]]]}
    if {$kind eq "firstperson"} {
        # A room with walls of the first tile all around, and the start.
        set key [lindex [dict keys [gk::level::tileIndex [gk::level::tileset $d]]] 0]
        if {$key eq ""} {set key W}
        set d [gk::level::box $d walls 0 0 15 15 $key 0]
        dict set d objects {{id 1 kind spawn x 2 y 2 props {dir east}}}
    }
    gk::level::save levels/new-$n.level $d
    open levels/new-$n.level
}

proc gk::leveled::open {rel} {
    variable path
    variable d
    variable ts
    variable layer
    variable problems
    variable paintkey
    variable note
    # Load first, so a file that is not a level leaves the open level and its path as they were.
    if {[catch {gk::level::load $rel} nd]} {
        gk::log "could not open $rel: $nd"
        set note "I could not open [file tail $rel]. Its file is not a level."
        showInfo
        return
    }
    set note ""
    set path $rel
    set d $nd
    set ts [gk::level::tileset $d]
    if {$layer ni [gk::level::layerNames $d]} {set layer ""}
    set keys [dict keys [gk::level::tileIndex $ts]]
    if {$paintkey ni $keys} {set paintkey [lindex $keys 0]}
    set problems [gk::level::check $d]
    refreshList
    makeTiles
    draw
}

# Loads the open level again when its file differs from the last read or
# write of the window, as after an undo. The watcher does the same on its
# next poll, and an edit before that poll starts from the file too.
# `synced` is the path and the stamp of this load: the poll in the middle
# of a stroke finds the same file, and `reload` then keeps the stroke.
proc gk::leveled::sync {} {
    variable path
    variable dirty
    variable synced
    if {$path eq "" || $dirty} return
    set s [gk::files::stamp $path]
    if {[dict exists $::gk::files::stamps $path] && ![gk::files::differs $path [dict get $::gk::files::stamps $path] $s]} return
    reload $path
    set synced [list $path $s]
}

proc gk::leveled::reload {rel} {
    variable w
    variable path
    variable d
    set kind [gk::files::kindOf $rel]
    variable dirty
    variable synced
    if {$rel eq $path && [file exists [gk::files::abs $rel]]} {
        if {$dirty && [lindex $synced 0] eq $rel && ![gk::files::differs $rel [lindex $synced 1] [gk::files::stamp $rel]]} return
        open $rel
    } elseif {$path ne "" && $kind in {tiles sprite}} {
        open $path
    } elseif {$kind eq "level"} {
        # The open level is gone from the disk: it is closed, so that no
        # save writes it back.
        if {$rel eq $path} {
            set path ""
            set d {}
            variable problems {}
            set dirty 0
            variable start {}
            $w.main.view.c delete all
        }
        refreshList
    }
}

# The photo of each tile key, at the zoom: {key image}.
proc gk::leveled::makeTiles {} {
    variable ts
    variable zoom
    variable tileimg
    variable images
    variable spritecache
    set spritecache {}
    foreach img $images {catch {image delete $img}}
    set images {}
    set tileimg {}
    set wide [gk::sprite::wide $ts]
    set i 0
    variable d
    set sets {}
    if {[nes]} {
        set pal [gamekit::palette nes]
        foreach p [gk::level::palettes $d] {
            lappend sets [lmap n $p {lindex $pal [expr {[gk::sprite::num $n] & 63}]}]
        }
    }
    foreach t [dict get $ts tiles] {
        # An NES tile has a photo for each color set: KEY,SET.
        set k 1
        foreach colors $sets {
            set img [image create photo -width [expr {8 * $zoom}] -height [expr {8 * $zoom}]]
            $img put [gk::sprited::scaled [dict get $t rows] $colors $zoom]
            lappend images $img
            dict set tileimg [dict get $t key],$k $img
            incr k
        }
        set img [image create photo -width [expr {8 * $zoom}] -height [expr {8 * $zoom}]]
        $img put [gk::sprited::scaled [dict get $t rows] [gk::sprite::colors $ts $i] $zoom $wide]
        incr i
        lappend images $img
        dict set tileimg [dict get $t key] $img
    }
}

# The photo of the first frame of the sprite of an object type, or "".
proc gk::leveled::spriteImage {type} {
    variable zoom
    variable images
    variable spritecache
    if {![info exists spritecache]} {set spritecache {}}
    if {[dict exists $spritecache $type,$zoom]} {return [dict get $spritecache $type,$zoom]}
    set rel sprites/$type.sprite
    set img ""
    if {[file exists [gk::files::abs $rel]] && ![catch {gk::sprite::load $rel} sd]} {
        set f [lindex [gk::sprite::frames $sd] 0]
        set wide [expr {[dict get $sd format] eq "c64multi" ? 2 : 1}]
        set colors [gk::sprite::colors $sd]
        set img [image create photo -width [expr {[string length [lindex $f 0]] * $wide * $zoom}] -height [expr {[llength $f] * $zoom}]]
        # Index 0 of a sprite is transparent: the pixels stay unset.
        set y 0
        foreach row $f {
            set x 0
            foreach ch [split $row ""] {
                if {$ch ne "0" && $ch ne "."} {
                    $img put [lindex $colors $ch] -to [expr {$x * $wide * $zoom}] [expr {$y * $zoom}] [expr {($x + 1) * $wide * $zoom}] [expr {($y + 1) * $zoom}]
                }
                incr x
            }
            incr y
        }
        lappend images $img
    }
    dict set spritecache $type,$zoom $img
    return $img
}

proc gk::leveled::draw {} {
    variable w
    variable d
    variable ts
    variable zoom
    variable tileimg
    variable path
    variable layer
    variable problems
    if {$w eq "" || ![dict size $d]} return
    set c $w.main.view.c
    $c delete all
    set s [expr {8 * $zoom}]
    set width [dict get $d width]
    set height [dict get $d height]
    set colors [gk::sprite::colors $ts]
    $c create rectangle 0 0 [expr {$width * $s}] [expr {$height * $s}] -fill [lindex $colors 0] -outline "" -tags bg
    # The layer of the editor goes on top.
    set nes [nes]
    set names [gk::level::layerNames $d]
    if {$layer ne ""} {set names [concat [lsearch -all -inline -exact -not $names $layer] [list $layer]]}
    foreach l $names {
        set rows [dict get $d layers $l]
        set y 0
        foreach row $rows {
            set x 0
            foreach k [split $row ""] {
                set ik $k
                if {$nes && [dict exists $tileimg $k,[expr {[gk::level::areaAt $d $x $y] + 1}]]} {set ik $k,[expr {[gk::level::areaAt $d $x $y] + 1}]}
                if {$k ne "."} {tileItem $c $l $x $y $k $ik $s}
                incr x
            }
            incr y
        }
    }
    if {[dict get $d kind] eq "topdown"} drawRooms
    drawObjects
    drawAreas
    drawSets
    drawGrips
    $c configure -scrollregion [list -4 -4 [expr {$width * $s + 40}] [expr {$height * $s + 40}]]
    set label "$path  [dict get $d name]  [dict get $d kind] [dict get $d width]x[dict get $d height]"
    $w.main.bar.name configure -text $label
    layerButtons
    drawTileStrip
    markSelection
    showInfo
    gk::view3d::show
}

# The canvas item of tile K of layer L at cell x y, with the image of
# key IK: tagged tile, L<layer>, and C<x>,<y>.
proc gk::leveled::tileItem {c l x y k ik s} {
    variable tileimg
    set tags [list tile L$l C$x,$y]
    if {[dict exists $tileimg $ik]} {
        return [$c create image [expr {$x * $s}] [expr {$y * $s}] -image [dict get $tileimg $ik] -anchor nw -tags $tags]
    }
    return [$c create rectangle [expr {$x * $s}] [expr {$y * $s}] [expr {($x + 1) * $s}] [expr {($y + 1) * $s}] -fill #ff00ff -outline "" -tags $tags]
}

# Draws again only the tile of layer L at cell cx cy, after a paint: a
# full draw of a big level is slow, and a drag paints many cells.
# The new item goes right above the other tiles of its layer, so the
# layers keep their order. Gives 0 when it cannot (no other tile of the
# layer), and the caller draws all.
proc gk::leveled::drawCell {l cx cy} {
    variable w
    variable d
    variable zoom
    variable tileimg
    set c $w.main.view.c
    foreach id [$c find withtag C$cx,$cy] {
        if {"L$l" in [$c gettags $id]} {$c delete $id}
    }
    set k [gk::level::tileAt $d $l $cx $cy]
    if {$k eq "."} {return 1}
    set others [$c find withtag L$l]
    if {![llength $others]} {return 0}
    set ik $k
    if {[nes] && [dict exists $tileimg $k,[expr {[gk::level::areaAt $d $cx $cy] + 1}]]} {set ik $k,[expr {[gk::level::areaAt $d $cx $cy] + 1}]}
    set id [tileItem $c $l $cx $cy $k $ik [expr {8 * $zoom}]]
    $c raise $id [lindex $others end]
    return 1
}

proc gk::leveled::drawRooms {} {
    variable w
    variable d
    variable zoom
    set c $w.main.view.c
    set s [expr {8 * $zoom}]
    set rw [dict get $d room w]
    set rh [dict get $d room h]
    set col [gk::theme::color hover]
    for {set x 0} {$x <= [dict get $d width]} {incr x $rw} {
        $c create line [expr {$x * $s}] 0 [expr {$x * $s}] [expr {[dict get $d height] * $s}] -fill #000000 -width 4 -tags room
        $c create line [expr {$x * $s}] 0 [expr {$x * $s}] [expr {[dict get $d height] * $s}] -fill #ffffff -width 2 -dash {6 4} -tags room
    }
    for {set y 0} {$y <= [dict get $d height]} {incr y $rh} {
        $c create line 0 [expr {$y * $s}] [expr {[dict get $d width] * $s}] [expr {$y * $s}] -fill #000000 -width 4 -tags room
        $c create line 0 [expr {$y * $s}] [expr {[dict get $d width] * $s}] [expr {$y * $s}] -fill #ffffff -width 2 -dash {6 4} -tags room
    }
    for {set ry 0} {$ry * $rh < [dict get $d height]} {incr ry} {
        for {set rx 0} {$rx * $rw < [dict get $d width]} {incr rx} {
            set t [$c create text [expr {($rx * $rw + 1) * $s + 6}] [expr {($ry * $rh + 1) * $s + 4}] -text "room $rx,$ry" -anchor nw -fill $col -font [gk::theme::font bold] -tags room]
            lassign [$c bbox $t] bx0 by0 bx1 by1
            $c create rectangle [expr {$bx0 - 3}] [expr {$by0 - 1}] [expr {$bx1 + 3}] [expr {$by1 + 1}] -fill [gk::theme::color panel] -outline $col -tags room
            $c raise $t
        }
    }
    foreach l [dict get $d links] {
        lassign [dict get $l from] fx fy
        set cx [expr {($fx * $rw + $rw / 2.0) * $s}]
        set cy [expr {($fy * $rh + $rh / 2.0) * $s}]
        switch [dict get $l side] {
            east {set tx [expr {($fx + 1) * $rw * $s - $s}]; set ty $cy}
            west {set tx [expr {$fx * $rw * $s + $s}]; set ty $cy}
            north {set tx $cx; set ty [expr {$fy * $rh * $s + $s}]}
            south {set tx $cx; set ty [expr {($fy + 1) * $rh * $s - $s}]}
            default continue
        }
        $c create line [expr {($cx + $tx) / 2}] [expr {($cy + $ty) / 2}] $tx $ty -arrow last -fill $col -width 2 -tags room
    }
}

proc gk::leveled::drawObjects {} {
    variable w
    variable d
    variable zoom
    variable objects
    set c $w.main.view.c
    set s [expr {8 * $zoom}]
    foreach o [dict get $d objects] {
        set x [dict get $o x]
        set y [dict get $o y]
        set ow [expr {[dict exists $o w] ? [dict get $o w] : 1}]
        set oh [expr {[dict exists $o h] ? [dict get $o h] : 1}]
        set kind [dict get $o kind]
        set col [gk::theme::color $kind]
        set img ""
        if {[dict exists $o type]} {set img [spriteImage [dict get $o type]]}
        set tag [list obj o[dict get $o id]]
        if {$img ne ""} {
            # The sprite stands on the bottom of its cell.
            $c create image [expr {($x + $ow / 2.0) * $s}] [expr {($y + $oh) * $s}] -image $img -anchor s -tags $tag
        }
        # The trip of a thing that moves: a dashed line with arrows.
        set p [gk::things::path $o]
        if {[llength $p]} {
            lassign $p px0 py0 px1 py1
            set hx [expr {$ow / 2.0}]
            set hy [expr {$oh / 2.0}]
            $c create line [expr {($px0 + $hx) * $s}] [expr {($py0 + $hy) * $s}] [expr {($px1 + $hx) * $s}] [expr {($py1 + $hy) * $s}] \
                -fill $col -width 2 -dash {6 4} -arrow both -tags [linsert $tag end path]
        }
        $c create rectangle [expr {$x * $s}] [expr {$y * $s}] [expr {($x + $ow) * $s}] [expr {($y + $oh) * $s}] \
            -outline $col -width 2 -dash [expr {$img eq "" ? "" : "3 3"}] -tags $tag
        set label $kind
        if {[dict exists $o type]} {set label [dict get $o type]}
        set t [$c create text [expr {$x * $s + 3}] [expr {$y * $s - 3}] -text "$label #[dict get $o id]" -anchor sw -fill $col -font [gk::theme::font small] -tags $tag]
        lassign [$c bbox $t] bx0 by0 bx1 by1
        $c create rectangle [expr {$bx0 - 2}] $by0 [expr {$bx1 + 2}] $by1 -fill [gk::theme::color panel] -outline "" -tags $tag
        $c raise $t
    }
    if {!$objects} {$c itemconfigure obj -state disabled}
}

proc gk::leveled::layerButtons {} {
    variable w
    variable d
    set f $w.main.bar2.layers
    foreach child [winfo children $f] {destroy $child}
    ttk::radiobutton $f.all -text "All layers" -value "" -variable gk::leveled::layer -command gk::leveled::draw
    pack $f.all -side left -padx 2
    set i 0
    foreach l [gk::level::layerNames $d] {
        ttk::radiobutton $f.l$i -text $l -value $l -variable gk::leveled::layer -command gk::leveled::draw
        pack $f.l$i -side left -padx 2
        incr i
    }
}

proc gk::leveled::drawTileStrip {} {
    variable w
    variable ts
    variable tileimg
    variable paintkey
    set c $w.main.tiles
    $c delete all
    set x 6
    foreach t [dict get $ts tiles] {
        set k [dict get $t key]
        if {![dict exists $tileimg $k]} continue
        set img [dict get $tileimg $k]
        set size [image width $img]
        set scale [expr {min(1.0, 32.0 / $size)}]
        $c create image $x 6 -image $img -anchor nw -tags [list t t$k]
        if {$k eq $paintkey} {
            $c create rectangle [expr {$x - 2}] 4 [expr {$x + $size + 1}] [expr {7 + $size}] -outline [gk::theme::color select] -width 2
        }
        set id [$c create text [expr {$x + $size + 4}] 8 -text "$k [dict get $t name]" -anchor nw -fill [gk::theme::color text] -font [gk::theme::font small] -tags [list t t$k]]
        # The next tile goes after the name, however long it is.
        set x [expr {max($x + $size + 80, [lindex [$c bbox $id] 2] + 16)}]
    }
    $c configure -height [expr {max(30, [llength [dict get $ts tiles]] ? 14 + 8 * $::gk::leveled::zoom : 30)}]
}

proc gk::leveled::cellAt {x y} {
    variable w
    variable zoom
    set c $w.main.view.c
    set s [expr {8 * $zoom}]
    list [expr {int(floor([$c canvasx $x] / $s))}] [expr {int(floor([$c canvasy $y] / $s))}]
}

# The squares that change the size of the map.
proc gk::leveled::drawGrips {} {
    variable w
    variable d
    variable zoom
    set c $w.main.view.c
    set s [expr {8 * $zoom}]
    set mw [expr {[dict get $d width] * $s}]
    set mh [expr {[dict get $d height] * $s}]
    foreach {tag gx gy} [list right $mw [expr {$mh / 2}] bottom [expr {$mw / 2}] $mh corner $mw $mh] {
        $c create rectangle [expr {$gx - 2}] [expr {$gy - 12}] [expr {$gx + 22}] [expr {$gy + 12}] -fill black -outline white -width 3 -tags [list grip grip$tag]
    }
}

# The grip at a point of the window: right, bottom, corner, or "".
proc gk::leveled::gripAt {x y} {
    variable w
    set c $w.main.view.c
    set cx [$c canvasx $x]
    set cy [$c canvasy $y]
    foreach id [$c find overlapping $cx $cy $cx $cy] {
        foreach t [$c gettags $id] {
            if {[string match grip?* $t]} {return [string range $t 4 end]}
        }
    }
    return ""
}

# The size that a drag of a grip to x y gives: {W H}, snapped to rooms
# and kept big enough for each object. Sets `note` when it stops at an
# object.
proc gk::leveled::dragSize {x y} {
    variable d
    variable resizing
    variable note
    lassign [cellAt $x $y] cx cy
    set nw [expr {$resizing eq "bottom" ? [dict get $d width] : max(1, $cx + 1)}]
    set nh [expr {$resizing eq "right" ? [dict get $d height] : max(1, $cy + 1)}]
    if {[dict get $d kind] eq "topdown"} {
        set rw [dict get $d room w]
        set rh [dict get $d room h]
        set nw [expr {max($rw, int(round($nw / double($rw))) * $rw)}]
        set nh [expr {max($rh, int(round($nh / double($rh))) * $rh)}]
    }
    lassign [gk::level::minSize $d] mw mh
    set note ""
    if {$nw < $mw || $nh < $mh} {
        set note "I stopped there so that nothing falls off the map. Move the things at the edge first."
        if {[dict get $d kind] eq "topdown"} {
            set mw [expr {(($mw + $rw - 1) / $rw) * $rw}]
            set mh [expr {(($mh + $rh - 1) / $rh) * $rh}]
        }
        set nw [expr {max($nw, $mw)}]
        set nh [expr {max($nh, $mh)}]
    }
    # The largest size of a topdown level is a whole number of rooms.
    set maxw 1024
    set maxh 1024
    if {[dict get $d kind] eq "topdown"} {
        set maxw [expr {1024 / $rw * $rw}]
        set maxh [expr {1024 / $rh * $rh}]
    }
    if {$nw > $maxw || $nh > $maxh} {set note "A level is 1 to 1024 tiles wide and high."}
    return [list [expr {min($nw, $maxw)}] [expr {min($nh, $maxh)}]]
}

proc gk::leveled::press {x y} {
    variable tool
    variable start
    variable resizing
    variable note
    variable path
    sync
    if {$path eq ""} return
    set resizing [gripAt $x $y]
    if {$resizing ne ""} return
    set note ""
    lassign [cellAt $x $y] cx cy
    set start [list $cx $cy]
    switch $tool {
        paint {paintCell $cx $cy}
        fill {useTool fill $cx $cy}
        colors {colorCell $cx $cy}
        paste {useTool paste $cx $cy}
        line - box - copy {}
        default {selectCell $cx $cy}
    }
}

proc gk::leveled::motion {x y} {
    variable tool
    variable start
    variable w
    variable zoom
    variable resizing
    if {$resizing ne ""} {
        lassign [dragSize $x $y] nw nh
        set c $w.main.view.c
        $c delete drag
        set s [expr {8 * $zoom}]
        gk::theme::mark $c 0 0 [expr {$nw * $s}] [expr {$nh * $s}] drag {6 4}
        return
    }
    lassign [cellAt $x $y] cx cy
    if {$tool eq "paint"} {
        paintCell $cx $cy
    } elseif {$tool eq "colors"} {
        colorCell $cx $cy
    } elseif {$tool eq "select" && [llength $start] && [list $cx $cy] ne $start} {
        # The box of a drag that picks a group, black and white.
        set c $w.main.view.c
        $c delete drag
        set s [expr {8 * $zoom}]
        lassign $start sx sy
        gk::theme::mark $c [expr {min($sx, $cx) * $s}] [expr {min($sy, $cy) * $s}] [expr {(max($sx, $cx) + 1) * $s}] [expr {(max($sy, $cy) + 1) * $s}] drag {4 4}
    } elseif {$tool in {line box copy} && [llength $start]} {
        # The box of the drag, black and white.
        set c $w.main.view.c
        $c delete drag
        set s [expr {8 * $zoom}]
        lassign $start sx sy
        gk::theme::mark $c [expr {min($sx, $cx) * $s}] [expr {min($sy, $cy) * $s}] [expr {(max($sx, $cx) + 1) * $s}] [expr {(max($sy, $cy) + 1) * $s}] drag {4 4}
    }
}

# Moves the cursor cell of the keys by one cell, or presses the tool at
# it. The cursor is drawn as a box of the selection color.
proc gk::leveled::key {k} {
    variable cursor
    variable d
    variable w
    variable zoom
    if {![dict size $d]} return
    lassign $cursor cx cy
    set cx [expr {max(0, min([dict get $d width] - 1, $cx))}]
    set cy [expr {max(0, min([dict get $d height] - 1, $cy))}]
    switch -- $k {
        Left {incr cx -1}
        Right {incr cx}
        Up {incr cy -1}
        Down {incr cy}
        Return - space {
            # The middle of the cell, in canvas pixels, presses and releases.
            set s [expr {8 * $zoom}]
            set x [expr {$cx * $s + $s / 2}]
            set y [expr {$cy * $s + $s / 2}]
            press $x $y
            release $x $y
            return
        }
    }
    set cursor [list [expr {max(0, min([dict get $d width] - 1, $cx))}] [expr {max(0, min([dict get $d height] - 1, $cy))}]]
    lassign $cursor cx cy
    set s [expr {8 * $zoom}]
    $w.main.view.c delete cursor
    gk::theme::mark $w.main.view.c [expr {$cx * $s}] [expr {$cy * $s}] [expr {($cx + 1) * $s}] [expr {($cy + 1) * $s}] cursor {2 2}
}

# The layer of the tools: the layer of the buttons, or the top layer.
proc gk::leveled::toolLayer {} {
    variable d
    variable layer
    return [expr {$layer eq "" ? [lindex [gk::level::layerNames $d] end] : $layer}]
}

# Uses a tool of the tiles at cx cy (fill, paste) or from the start of
# the drag to cx cy (line, box, copy).
proc gk::leveled::useTool {tool cx cy} {
    variable d
    variable start
    variable paintkey
    variable clip
    variable dirty
    set l [toolLayer]
    lassign $start sx sy
    switch $tool {
        fill {if {$paintkey ne ""} {set d [gk::level::fill $d $l $cx $cy $paintkey]}}
        line {if {$paintkey ne ""} {set d [gk::level::line $d $l $sx $sy $cx $cy $paintkey]}}
        box {if {$paintkey ne ""} {set d [gk::level::box $d $l $sx $sy $cx $cy $paintkey]}}
        copy {
            set clip [gk::level::copy $d $l $sx $sy $cx $cy]
            variable note
            set note "Copied [string length [lindex $clip 0]] x [llength $clip] cells. Click Paste, then a cell."
            showInfo
            return
        }
        paste {
            if {[llength $clip]} {
                set d [gk::level::paste $d $l $cx $cy $clip]
            } else {
                variable note
                set note "Copy some cells first."
                showInfo
            }
        }
    }
    set dirty 1
    draw
}

proc gk::leveled::release {{x ""} {y ""}} {
    variable dirty
    variable path
    variable d
    variable problems
    variable tool
    variable start
    variable w
    variable resizing
    variable note
    if {$resizing ne "" && $x ne ""} {
        $w.main.view.c delete drag
        lassign [dragSize $x $y] nw nh
        set resizing ""
        if {$nw != [dict get $d width] || $nh != [dict get $d height]} {
            set d [lindex [gk::level::resize $d $nw $nh] 0]
            set dirty 1
            draw
        }
        showInfo
    }
    set resizing ""
    if {$tool eq "select" && [llength $start] && $x ne "" && [cellAt $x $y] ne $start} {
        $w.main.view.c delete drag
        pickBox {*}$start {*}[cellAt $x $y]
    }
    if {$tool in {line box copy} && [llength $start] && $x ne ""} {
        $w.main.view.c delete drag
        useTool $tool {*}[cellAt $x $y]
    }
    set start {}
    if {$dirty} {
        gk::level::save $path $d
        set dirty 0
        set problems [gk::level::check $d]
        showInfo
    }
}

proc gk::leveled::paintCell {cx cy} {
    variable d
    variable layer
    variable paintkey
    variable dirty
    if {$paintkey eq ""} return
    set l [expr {$layer eq "" ? [lindex [gk::level::layerNames $d] end] : $layer}]
    if {[gk::level::tileAt $d $l $cx $cy] eq $paintkey} return
    set d [gk::level::setTile $d $l $cx $cy $paintkey]
    set dirty 1
    if {[catch {drawCell $l $cx $cy} ok] || !$ok} {
        draw
    } elseif {[dict get $d kind] eq "firstperson"} {
        gk::view3d::show
    }
}

# Selects the cell cx cy: the selection of `gk::level::hit`.
proc gk::leveled::selectCell {cx cy} {
    variable d
    variable path
    variable layer
    variable objects
    set sel [gk::level::hit $d $cx $cy $layer $objects]
    dict set sel file $path
    dict set sel level [dict get $d name]
    dict set sel kind [dict get $d kind]
    gk::sel::put $sel
    markSelection
    showInfo
    return $sel
}

proc gk::leveled::markSelection {} {
    variable w
    variable path
    variable zoom
    variable d
    set c $w.main.view.c
    $c delete sel
    set sel [gk::sel::get]
    if {![dict size $sel] || [dict get $sel editor] ne "level" || [dict get $sel file] ne $path} return
    set s [expr {8 * $zoom}]
    set col [gk::theme::color select]
    switch [dict get $sel what] {
        objects {
            foreach o [dict get $sel objects] {
                set ow [expr {[dict exists $o w] ? [dict get $o w] : 1}]
                set oh [expr {[dict exists $o h] ? [dict get $o h] : 1}]
                gk::theme::mark $c [expr {[dict get $o x] * $s - 3}] [expr {[dict get $o y] * $s - 3}] [expr {([dict get $o x] + $ow) * $s + 3}] [expr {([dict get $o y] + $oh) * $s + 3}] sel
            }
        }
        object {
            set o [dict get $sel object]
            set ow [expr {[dict exists $o w] ? [dict get $o w] : 1}]
            set oh [expr {[dict exists $o h] ? [dict get $o h] : 1}]
            gk::theme::mark $c [expr {[dict get $o x] * $s - 3}] [expr {[dict get $o y] * $s - 3}] [expr {([dict get $o x] + $ow) * $s + 3}] [expr {([dict get $o y] + $oh) * $s + 3}] sel
        }
        tile {
            lassign [dict get $sel run] a b
            set y [dict get $sel y]
            gk::theme::mark $c [expr {$a * $s}] [expr {$y * $s}] [expr {($b + 1) * $s}] [expr {($y + 1) * $s}] sel {4 4}
            set x [dict get $sel x]
            $c create rectangle [expr {$x * $s - 1}] [expr {$y * $s - 1}] [expr {($x + 1) * $s + 1}] [expr {($y + 1) * $s + 1}] -outline $col -width 3 -tags sel
        }
    }
}

proc gk::leveled::showInfo {} {
    variable w
    variable path
    variable problems
    set sel [gk::sel::get]
    set text "Click a tile or an object to select it, then name it to the agent: \"make this longer\"."
    if {[dict size $sel] && [dict get $sel editor] eq "level" && [dict get $sel file] eq $path} {
        set text "Selected: [gk::level::describe $sel]"
        if {[dict exists $sel view] && [dict get $sel view] eq "3d" && [dict get $sel what] eq "tile"} {
            set text "Selected: [gk::view3d::describe $sel]"
        }
        set o [expr {[dict get $sel what] eq "object" ? [dict get $sel object] : {}}]
        if {[llength $o] && ![llength [gk::things::names [dict get $o kind]]] && [dict exists $o props]} {
            append text "\nprops: [dict get $o props]"
        }
    }
    if {[llength $problems]} {append text "\nProblems: [join [lrange $problems 0 3] {; }]"}
    variable note
    if {$note ne ""} {set text "$note\n$text"}
    $w.main.info configure -text $text
    gk::thingsui::show $w.main.things
}

proc gk::leveled::tileClick {x y} {
    variable w
    variable paintkey
    variable tool
    set item [$w.main.tiles find closest $x $y]
    foreach t [$w.main.tiles gettags $item] {
        if {[string match t?* $t] && $t ne "t"} {
            set paintkey [string range $t 1 end]
            set tool paint
            drawTileStrip
            return
        }
    }
}

proc gk::leveled::zoomBy {k} {
    variable zoom
    variable spritecache
    set zoom [expr {max(1, min(8, $zoom + $k))}]
    makeTiles
    set spritecache {}
    draw
}

proc gk::leveled::wheel {delta state} {
    variable w
    set units [expr {$delta > 0 ? -3 : 3}]
    if {$state & 1} {
        $w.main.view.c xview scroll $units units
    } else {
        $w.main.view.c yview scroll $units units
    }
}

# Scrolls the view so the cell x y is in view.
proc gk::leveled::see {x y} {
    variable w
    variable d
    if {![dict size $d]} return
    set fx [expr {max(0.0, ($x - 8.0) / [dict get $d width])}]
    $w.main.view.c xview moveto $fx
}

# 1 for a level of the NES: its tile set is for the NES.
proc gk::leveled::nes {} {
    variable ts
    expr {[dict size $ts] && [gk::sprite::target $ts] eq "nes"}
}

# The row of the 4 color sets of an NES level, under the map.
proc gk::leveled::drawSets {} {
    variable w
    variable d
    variable colorset
    set c $w.main.sets
    $c delete all
    if {![nes]} {
        $c configure -height 1
        return
    }
    $c configure -height 64
    set pal [gamekit::palette nes]
    set k 0
    foreach p [gk::level::palettes $d] {
        set x [expr {8 + $k * 150}]
        $c create text [expr {$x + 4}] 32 -text "Set [expr {$k + 1}]" -anchor w -fill [gk::theme::color text] -font [gk::theme::font bold] -tags [list set s$k]
        set j 0
        foreach n $p {
            set cx [expr {$x + 64 + $j * 18}]
            $c create rectangle $cx 18 [expr {$cx + 16}] 46 -fill [lindex $pal [expr {[gk::sprite::num $n] & 63}]] -outline black -tags [list set s$k]
            incr j
        }
        if {$k == $colorset} {gk::theme::mark $c [expr {$x - 4}] 8 [expr {$x + 140}] 56 {}}
        incr k
    }
    set rule "On the NES, each square of 2 x 2 tiles uses one color set. All 4 tiles of the square change together. Color 0 is the same in every set."
    $c create text [expr {8 + 4 * 150 + 8}] 32 -text $rule -anchor w -width 420 -fill [gk::theme::color text] -font [gk::theme::font small]
}

proc gk::leveled::setClick {x y} {
    variable colorset
    set k [expr {($x - 8) / 150}]
    if {$k < 0 || $k > 3} return
    set colorset $k
    set ::gk::leveled::tool colors
    draw
}

# With the tool Colors: the lines of the areas of 2 x 2 tiles, and the
# number of the set of each area in a black box with white text.
proc gk::leveled::drawAreas {} {
    variable w
    variable d
    variable tool
    variable zoom
    if {$tool ne "colors" || ![nes]} return
    set c $w.main.view.c
    set s [expr {16 * $zoom}]
    lassign [gk::level::areaSize $d] aw ah
    set mw [expr {[dict get $d width] * 8 * $zoom}]
    set mh [expr {[dict get $d height] * 8 * $zoom}]
    for {set ax 0} {$ax <= $aw} {incr ax} {
        set x [expr {min($ax * $s, $mw)}]
        $c create line $x 0 $x $mh -fill black -width 3 -tags area
        $c create line $x 0 $x $mh -fill white -width 1 -dash {4 4} -tags area
    }
    for {set ay 0} {$ay <= $ah} {incr ay} {
        set y [expr {min($ay * $s, $mh)}]
        $c create line 0 $y $mw $y -fill black -width 3 -tags area
        $c create line 0 $y $mw $y -fill white -width 1 -dash {4 4} -tags area
    }
    for {set ay 0} {$ay < $ah} {incr ay} {
        for {set ax 0} {$ax < $aw} {incr ax} {
            set x [expr {$ax * $s + 3}]
            set y [expr {$ay * $s + 3}]
            $c create rectangle $x $y [expr {$x + 14}] [expr {$y + 14}] -fill black -outline white -tags area
            $c create text [expr {$x + 7}] [expr {$y + 7}] -text [expr {[gk::level::areaAt $d [expr {$ax * 2}] [expr {$ay * 2}]] + 1}] -fill white -font [gk::theme::font small] -tags area
        }
    }
}

# The Colors button: the map with the areas, or a note for a level that
# has no color sets.
proc gk::leveled::pickColors {} {
    variable d
    variable note
    if {[dict size $d] && ![nes]} {set note $::gk::leveled::noColors}
    draw
}

# Sets the area of the tile cx cy to the chosen color set.
proc gk::leveled::colorCell {cx cy} {
    variable d
    variable colorset
    variable dirty
    variable note
    if {![nes]} {
        set note $::gk::leveled::noColors
        showInfo
        return
    }
    if {[gk::level::areaAt $d $cx $cy] == $colorset && [dict exists $d attrs]} return
    set d [gk::level::setArea $d $cx $cy $colorset]
    set dirty 1
    makeTiles
    draw
}

# The objects in the box of a drag of the Select tool become the
# selection. With none in the box or with Objects off, the selection
# stays.
proc gk::leveled::pickBox {x0 y0 x1 y1} {
    variable d
    variable path
    variable objects
    if {!$objects} {return {}}
    set ids [gk::group::inBox $d $x0 $y0 $x1 $y1]
    if {![llength $ids]} {return {}}
    pick $ids
    return $ids
}

# Makes the objects IDS the selection.
proc gk::leveled::pick {ids} {
    variable d
    variable path
    gk::sel::put [gk::group::selection $d $path $ids]
    markSelection
    showInfo
}

# Shift and a click: the object at the cell joins the group, or leaves it.
# With Objects off, it changes no selection.
proc gk::leveled::shiftClick {x y} {
    variable d
    variable path
    variable objects
    sync
    if {!$objects || $path eq ""} return
    lassign [cellAt $x $y] cx cy
    set here [gk::level::objectsAt $d $cx $cy]
    if {![llength $here]} return
    set id [dict get [lindex $here end] id]
    set ids [gk::group::ids [gk::sel::get] $path]
    if {$id in $ids} {
        set ids [lsearch -all -inline -exact -not $ids $id]
    } else {
        lappend ids $id
    }
    if {[llength $ids]} {pick $ids} else {gk::sel::clear; markSelection; showInfo}
}

