# The 3D view of a first person level, beside its map in the Levels tab.
#
# The view is a photo of 320 x 200 pixels at twice the size, drawn by
# `gamekit::ray` (src/level/raycast.zig) from the walls, the textures of
# the tile set, and the objects as sprites. The arrow keys walk and turn
# when the view has the focus; a click gives it the focus. The map
# shows the camera: a ring at its place and a line in its direction. A
# click on a wall selects that cell of the map and the face of the wall,
# as a click on the map does, so "make this red bricks" works in the 3D
# view too. The camera starts at the spawn, and stays where it is while
# the same level changes.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::view3d {
    variable f ""
    variable cam {}
    variable level ""
    variable W 320
    variable H 200
    variable scale 2
    variable texcache {}
}

proc gk::view3d::build {frame} {
    variable f $frame
    variable W
    variable H
    variable scale
    ttk::frame $f
    image create photo gk_fpview -width [expr {$W * $scale}] -height [expr {$H * $scale}]
    canvas $f.c -width [expr {$W * $scale}] -height [expr {$H * $scale}] -highlightthickness 3 \
        -highlightcolor [gk::theme::color select] -highlightbackground [gk::theme::color panel] -background black
    $f.c create image 0 0 -image gk_fpview -anchor nw
    ttk::label $f.help -text "Click here, then walk with the arrow keys. Click a wall to pick it." -wraplength [expr {$W * $scale}]
    pack $f.c -side top
    pack $f.help -side top -fill x -pady 4
    bind $f.c <ButtonPress-1> {gk::view3d::click %x %y}
    bind $f.c <Up> {gk::view3d::walk 0.25; break}
    bind $f.c <Down> {gk::view3d::walk -0.25; break}
    bind $f.c <Left> {gk::view3d::spin -15; break}
    bind $f.c <Right> {gk::view3d::spin 15; break}
    return $f
}

proc gk::view3d::active {} {
    expr {[dict size $::gk::leveled::d] && [dict get $::gk::leveled::d kind] eq "firstperson"}
}

# Shows or hides the view for the open level, and draws it.
proc gk::view3d::show {} {
    variable f
    variable cam
    variable level
    if {$f eq "" || ![winfo exists $f]} return
    if {![active]} {
        pack forget $f
        return
    }
    if {![winfo ismapped $f]} {pack $f -side right -anchor n -padx 6 -before $::gk::leveled::w.main.view}
    set d $::gk::leveled::d
    if {$level ne $::gk::leveled::path || ![llength $cam] || ![gk::fp::free $d [lindex $cam 0] [lindex $cam 1]]} {
        set cam [gk::fp::start $d]
        set level $::gk::leveled::path
    }
    render
}

proc gk::view3d::render {} {
    variable cam
    variable W
    variable H
    variable scale
    variable texcache
    set d $::gk::leveled::d
    set ts $::gk::leveled::ts
    if {[lindex $texcache 0] ne $ts} {set texcache [list $ts [gk::fp::textures $ts]]}
    lassign [lindex $texcache 1] keys textures
    lassign [gk::fp::sprites $d [llength $textures]] sprites more
    set colors [gk::sprite::colors $ts]
    gamekit::ray show gk_fpview $scale $W $H [dict get $d layers walls] $keys [concat $textures $more] \
        [list {*}$cam [hex [lindex $colors 0]] [hex [lindex $colors 1]]] $sprites
    drawCamera
}

proc gk::view3d::hex {c} {
    if {![string match #* $c]} {return 0x303040}
    return 0x[string range $c 1 end]
}

# The camera on the map: a ring, and a line where it looks, black under
# white so it shows on each color.
proc gk::view3d::drawCamera {} {
    variable cam
    set c $::gk::leveled::w.main.view.c
    $c delete cam
    set s [expr {8 * $::gk::leveled::zoom}]
    lassign $cam x y a
    set px [expr {$x * $s}]
    set py [expr {$y * $s}]
    set r [expr {$a * acos(-1) / 180.0}]
    set ex [expr {$px + cos($r) * $s * 1.2}]
    set ey [expr {$py + sin($r) * $s * 1.2}]
    set rr [expr {$s * 0.35}]
    foreach {col wd} {black 5 white 2} {
        $c create line $px $py $ex $ey -fill $col -width $wd -arrow last -tags cam
        $c create oval [expr {$px - $rr}] [expr {$py - $rr}] [expr {$px + $rr}] [expr {$py + $rr}] -outline $col -width $wd -tags cam
    }
}

proc gk::view3d::walk {n} {
    variable cam
    if {![active]} return
    set cam [gk::fp::step $::gk::leveled::d $cam $n]
    render
}

proc gk::view3d::spin {deg} {
    variable cam
    if {![active]} return
    set cam [gk::fp::turn $cam $deg]
    render
}

# A click on the view: the focus for the keys, and the wall under it.
proc gk::view3d::click {x y} {
    variable f
    variable cam
    variable W
    variable H
    variable scale
    focus $f.c
    set d $::gk::leveled::d
    set hit [gamekit::ray pick $W $H [dict get $d layers walls] "" $cam [expr {$x / $scale}] [expr {$y / $scale}]]
    if {![llength $hit]} {return ""}
    lassign $hit cx cy face
    gk::leveled::selectCell $cx $cy
    set sel [gk::sel::get]
    dict unset sel n
    dict set sel face $face
    dict set sel view 3d
    gk::sel::put $sel
    gk::leveled::showInfo
    return $hit
}
