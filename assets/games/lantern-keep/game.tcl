# Lantern Keep: the knight looks for the lantern of the keep. The NES
# game of gamekit: the build puts build/nes-lib.tcl (the tiles, the
# level, the sprites, and the tune as procs) before this script, and
# compiles both to build/lantern-keep.nes with ztcl::nes.
#
# The pad: the arrows walk. A walk into a locked door opens it with a
# key. The lantern ends the game, and Start plays it again.
#
# The keep has 2 screens of 2 x 2 rooms. The feet of the knight give the
# screen that shows. The keys and the lantern have the places of the
# objects of the level, so a move of one in the Levels tab moves it here.

set x 0
set y 0
# The screen that shows.
set screen 0
# The keys in the hand, and one bit for each key that is gone.
set keys 0
set taken 0
# 1 after the knight has the lantern.
set won 0

# The feet of the knight are a box of 6 x 6 pixels at the bottom of its
# 16 x 16 frame. Gives the solid corner: 0 for none, else 1 to 4.
proc blocked {x y} {
    if {[level_keep_solid [expr {$x + 5}] [expr {$y + 10}]]} {return 1}
    if {[level_keep_solid [expr {$x + 10}] [expr {$y + 10}]]} {return 2}
    if {[level_keep_solid [expr {$x + 5}] [expr {$y + 15}]]} {return 3}
    if {[level_keep_solid [expr {$x + 10}] [expr {$y + 15}]]} {return 4}
    return 0
}

# Opens the locked door at corner C of the feet, when there is one and a
# key for it.
proc unlock {x y c} {
    global keys
    if {$keys == 0} {return 0}
    set px [expr {($c & 1) ? $x + 5 : $x + 10}]
    set py [expr {$c < 3 ? $y + 10 : $y + 15}]
    set door [level_keep_doorAt $px $py]
    if {$door < 0} {return 0}
    level_keep_open $door
    incr keys -1
    sound_swoop_play
    hand
    return 1
}

# Moves the knight by DX DY, when no wall is there.
proc walk {dx dy} {
    global x y
    set nx [expr {$x + $dx}]
    set ny [expr {$y + $dy}]
    set c [blocked $nx $ny]
    if {$c} {
        unlock $nx $ny $c
        return 0
    }
    set x $nx
    set y $ny
    return 1
}

# The hardware sprites, 4 for each picture: 0 the knight, 4 to 12 the
# keys in the hand, and from 16 the keys, then the lantern, in the order
# of the level.

# Shows the keys in the hand below the rooms, 3 at most.
proc hand {} {
    global keys
    sprite_hide 4 12
    for {set i 0} {$i < $keys && $i < 3} {incr i} {
        sprite_key_show [expr {4 + $i * 4}] 0 [expr {16 + $i * 20}] 184 0
    }
}

# Shows the keys and the lantern of this screen.
proc items {} {
    global taken level_keep_x level_keep_y level_keep_ox level_keep_oy level_keep_keys level_keep_goals
    set slot 16
    for {set i 0} {$i < $level_keep_keys && $slot < 64} {incr i} {
        level_keep_key $i
        if {(($taken >> $i) & 1) == 0 && [here]} {
            sprite_key_show $slot 0 [expr {$level_keep_x - $level_keep_ox}] [expr {$level_keep_y - $level_keep_oy}] 0
        }
        incr slot 4
    }
    for {set i 0} {$i < $level_keep_goals && $slot < 64} {incr i} {
        level_keep_goal $i
        if {[here]} {
            sprite_lantern_show $slot 0 [expr {$level_keep_x - $level_keep_ox}] [expr {$level_keep_y - $level_keep_oy}] 0
        }
        incr slot 4
    }
}

# Is the object of level_keep_x and level_keep_y on this screen?
proc here {} {
    global screen level_keep_x level_keep_y
    return [expr {[level_keep_screenAt $level_keep_x $level_keep_y] == $screen}]
}

# Does the knight touch that object?
proc touch {} {
    global x y level_keep_x level_keep_y
    set dx [expr {$x - $level_keep_x}]
    set dy [expr {$y - $level_keep_y}]
    return [expr {$dx > -12 && $dx < 12 && $dy > -12 && $dy < 12}]
}

# Shows screen S, with the picture off while it changes.
proc show {s} {
    global screen
    set screen $s
    sprite_hide 0 64
    level_keep_show $s
    hand
    nes_wait
    items
    nes_wait
}

# Shows the screen of the feet. The knight goes 6 pixels in, so one step
# back does not change the screen again.
proc follow {dx dy} {
    global x y screen
    set s [level_keep_screenAt [expr {$x + 8}] [expr {$y + 13}]]
    if {$s == $screen} {return 0}
    nes_wait
    set nx [expr {$x + $dx * 6}]
    set ny [expr {$y + $dy * 6}]
    if {[blocked $nx $ny] == 0} {
        set x $nx
        set y $ny
    }
    show $s
    return 1
}

# Picks up the key or the lantern under the knight. The sprites have room
# for 12 keys.
proc pick {} {
    global keys taken won level_keep_keys level_keep_goals
    for {set i 0} {$i < $level_keep_keys && $i < 12} {incr i} {
        if {(($taken >> $i) & 1) == 0} {
            level_keep_key $i
            if {[touch]} {
                set taken [expr {$taken | (1 << $i)}]
                incr keys
                sound_coin_play
                sprite_hide [expr {16 + $i * 4}] 4
                hand
            }
        }
    }
    for {set i 0} {$i < $level_keep_goals} {incr i} {
        level_keep_goal $i
        if {[touch]} {
            set won 1
            sound_coin_play
            sprite_hide 16 48
        }
    }
}

# The start of a game: the doors shut, and the keys in their places.
proc start {} {
    global x y keys taken won level_keep_opened level_keep_spawnx level_keep_spawny
    set x $level_keep_spawnx
    set y $level_keep_spawny
    set keys 0
    set taken 0
    set won 0
    set level_keep_opened 0
    show [level_keep_screenAt [expr {$x + 8}] [expr {$y + 13}]]
    tune_keep_start
}

# The light of the lantern: the 4 colors of the 4 color sets of the
# background go to $3F00 through the update list of the NMI. The colors
# go from dark to bright with STEP 0 to 3.
proc light {step} {
    ztcl::board::poke 0x300 0x3F
    ztcl::board::poke 0x301 0
    ztcl::board::poke 0x302 16
    for {set i 0} {$i < 16} {incr i 4} {
        ztcl::board::poke [expr {0x303 + $i}] 0x0F
        ztcl::board::poke [expr {0x304 + $i}] [expr {0x07 + $step * 16}]
        ztcl::board::poke [expr {0x305 + $i}] [expr {$step < 2 ? 0x17 + $step * 16 : 0x37}]
        ztcl::board::poke [expr {0x306 + $i}] 0x30
    }
    ztcl::board::poke 0x313 255
    ztcl::board::poke 1 1
}

set flip 0
set frame 0
set steps 0
start
while {1} {
    set p [nes_pad]
    if {$won} {
        # The knight holds the lantern up, and its light grows.
        sprite_lantern_show 16 0 [expr {$x - $level_keep_ox}] [expr {$y - $level_keep_oy - 15}] 0
        if {$won < 64} {
            if {$won % 16 == 1} {light [expr {$won / 16}]}
            incr won
        } elseif {$p & 16} {
            start
        }
    } else {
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
        if {$dx != 0} {walk $dx 0}
        if {$dy != 0} {walk 0 $dy}
        if {$dx != 0 || $dy != 0} {
            incr steps
            set frame [expr {($steps / 8) % 2}]
            follow $dx $dy
            pick
        }
    }
    sprite_knight_show 0 $frame [expr {$x - $level_keep_ox}] [expr {$y - $level_keep_oy}] $flip
    tune_keep_tick
    nes_wait
}
