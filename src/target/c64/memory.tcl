# The memory map of the C64 library: the place of each level, of the
# tables of the first person levels, and of each sprite frame.
#
# The VIC-II shows one screen at $C400 with one character set at $C800,
# so all levels show at the same address. A level that is alone in the
# library has its bytes there, and it costs no copy. With more than one
# level, each level has its bytes in the RAM of the program, and
# level_NAME_show copies them to $C400 and $C800. The tables of the first
# person levels are the same for each level, so the library has them once.
#
# memTake gives out the RAM of the program from $BFFF down, first fit, and
# steps over the `ztcl::board::data` lines of game.tcl. It stops at $5000,
# so the code has the memory below. The frames of the sprites are at $C000
# to $C3FF: 16 frames, first fit too. A picture has one frame, and each
# level that shows it uses that frame.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::c64 {
    # used    the ranges that have an owner: a list of {FROM END}
    # frames  the first frame of each picture: type:SPRITE or kind:KIND
    # tables  the addresses of the tables of the first person levels, ""
    #         before the first level
    variable mem {used {} frames {} tables {}}
}

# Starts a memory map: GAME is the text of game.tcl, and its data lines
# keep their places.
proc gk::c64::memNew {{game ""}} {
    variable mem
    set used {}
    foreach {all addr bytes} [regexp -all -inline -lineanchor {^\s*ztcl::board::data\s+(\S+)\s+\{([^\}]*)\}} $game] {
        if {![string is integer -strict $addr]} continue
        set from [expr {$addr & 0xFFFF}]
        lappend used [list $from [expr {$from + [llength $bytes]}]]
    }
    set mem [dict create used $used frames {} tables {}]
}

# The range with an owner that has a byte of FROM up to END, or "".
proc gk::c64::memClash {from end} {
    variable mem
    foreach r [dict get $mem used] {
        lassign $r a b
        if {$from < $b && $a < $end} {return $r}
    }
    return ""
}

# The address of SIZE free bytes in the RAM of the program, a multiple of
# ALIGN.
proc gk::c64::memTake {size {align 1}} {
    variable mem
    set end 0xC000
    while {1} {
        set from [expr {($end - $size) / $align * $align}]
        if {$from < 0x5000} {error "the C64 has no memory left for it"}
        set r [memClash $from [expr {$from + $size}]]
        if {$r eq ""} break
        set end [lindex $r 0]
    }
    dict lappend mem used [list $from [expr {$from + $size}]]
    return $from
}

# The number of free sprite frames in a row, at most N, and the first of
# them: {FIRST COUNT}. The first place with N frames wins, else the
# longest one.
proc gk::c64::memFrames {n} {
    variable mem
    set best {16 0}
    set run 0
    for {set f 0} {$f < 16 && [lindex $best 1] < $n} {incr f} {
        if {[memClash [expr {0xC000 + 64 * $f}] [expr {0xC040 + 64 * $f}]] ne ""} {set run 0; continue}
        incr run
        if {$run > [lindex $best 1]} {set best [list [expr {$f - $run + 1}] $run]}
    }
    lassign $best first count
    if {$count} {dict lappend mem used [list [expr {0xC000 + 64 * $first}] [expr {0xC000 + 64 * ($first + $count)}]]}
    return $best
}

# ADDR as an int of the 6502 subset, for an expr: 16 bits with a sign.
proc gk::c64::memInt {addr} {
    if {$addr == 0x8000} {return "-32767 - 1"}
    expr {$addr > 0x7FFF ? $addr - 0x10000 : $addr}
}

# The places of a level that is alone: it has the screen, the characters,
# and the fixed tables of maze.tcl.
proc gk::c64::memAlone {} {
    return {stored 0 map 0x5000 rays 0x5100 heights 0x6000 products 0x8000 columns 0xCA00}
}

# 1 when the level D can have the places of memAlone: no data line of
# game.tcl is there.
proc gk::c64::memAloneFree {d} {
    set ranges {0xC400 0xD000}
    if {[dict get $d kind] eq "firstperson"} {lappend ranges 0x5000 0x5700 0x6000 0x6800 0x8000 0x8880}
    foreach {from end} $ranges {
        if {[memClash $from $end] ne ""} {return 0}
    }
    return 1
}

# The places of the tables of the first person levels in the RAM of the
# program. `new` is 1 for the first level: its text has the tables.
proc gk::c64::memTables {} {
    variable mem
    set t [dict get $mem tables]
    if {$t ne ""} {return [dict replace $t new 0]}
    set t [dict create stored 1 columns [memTake 0x500] products [memTake 0x880] heights [memTake 0x800 256] rays [memTake 0x600]]
    dict set mem tables $t
    return [dict replace $t new 1]
}
