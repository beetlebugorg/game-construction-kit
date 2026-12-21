# Lantern Keep: the knight walks the rooms of the keep. The NES game of
# gamekit: the build puts build/nes-lib.tcl (the tiles, the level, the
# knight, and the tune as procs) before this script, and compiles both
# to build/lantern-keep.nes with ztcl::nes. The pad: the arrows walk.

# 1 when the feet of the knight (a box of 10 x 6 pixels at the bottom of
# its 16 x 16 frame) touch no solid tile at x y.
proc free {x y} {
    if {[level_keep_solid [expr {$x + 3}] [expr {$y + 10}]]} {return 0}
    if {[level_keep_solid [expr {$x + 12}] [expr {$y + 10}]]} {return 0}
    if {[level_keep_solid [expr {$x + 3}] [expr {$y + 15}]]} {return 0}
    if {[level_keep_solid [expr {$x + 12}] [expr {$y + 15}]]} {return 0}
    return 1
}

level_keep_show 0
set x $level_keep_spawnx
set y $level_keep_spawny
set flip 0
set frame 0
set steps 0
tune_keep_start
while {1} {
    set p [nes_pad]
    set dx 0
    set dy 0
    if {$p & 1} {
        set dx 1
        set flip 0
    }
    if {$p & 2} {
        set dx -1
        set flip 1
    }
    if {$p & 4} {set dy 1}
    if {$p & 8} {set dy -1}
    if {$dx != 0 && [free [expr {$x + $dx}] $y]} {set x [expr {$x + $dx}]}
    if {$dy != 0 && [free $x [expr {$y + $dy}]]} {set y [expr {$y + $dy}]}
    if {$dx != 0 || $dy != 0} {
        incr steps
        set frame [expr {($steps / 8) % 2}]
    }
    sprite_knight_show 0 $frame [expr {$x - $level_keep_ox}] [expr {$y - $level_keep_oy}] $flip
    tune_keep_tick
    nes_wait
}
