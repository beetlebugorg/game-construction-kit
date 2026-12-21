# The machine of the game, C64 or NES, where a child sees it and picks
# it: two big buttons with a picture each, in the bar over the tabs.
# The button of the machine of the project is pressed. A press of the
# other one opens a card with a big button for each machine, with its
# picture and one plain line of what it means.
# The first run shows the same card after the game type (`ask` with a
# done command), and the words "for the NES" or "the C64" pick it by
# voice (`heard`).
#
# A switch writes the key `target` of project.gk with an undo step, and
# the Game tab shows the new machine. The sprites, tiles, and sounds of
# the other machine stay as they are; Bit can redo them.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::machine {
    # The value of the buttons: the target of the project.
    variable target c64
    variable bar ""
    # The command of the card when it closes, from the first run.
    variable done ""
    variable names {c64 "C64" nes "NES"}
    variable lines {
        c64 "The Commodore 64: big blocky pixels, 16 colors, and a sprite with 3 colors of its own."
        nes "The Nintendo NES: small sharp tiles, more colors, and 4 colors for each block of 2 x 2 tiles."
    }
}

# Builds the buttons in frame W.
proc gk::machine::build {w} {
    variable bar $w
    ttk::frame $w
    ttk::label $w.l -text "Machine:" -font [gk::theme::font title]
    pack $w.l -side left -padx {8 6}
    foreach t {c64 nes} {
        ttk::radiobutton $w.$t -text [dict get $::gk::machine::names $t] -image [picture $t 44 26] -compound left \
            -style Toolbutton -value $t -variable gk::machine::target -command [list gk::machine::pressed $t]
        pack $w.$t -side left -padx 4 -pady 2 -ipadx 6
    }
    refresh
    return $w
}

# Sets the buttons from project.gk.
proc gk::machine::refresh {} {
    variable target [dict get [gk::files::project] target]
}

proc gk::machine::pressed {t} {
    set now [dict get [gk::files::project] target]
    refresh
    if {$t ne $now} {ask $t}
}

# The picture of machine T, W x H: what a game looks like on it. The C64
# has its light border and blue screen with big pixels, and the NES a
# dark screen with small bright tiles.
proc gk::machine::picture {t w h} {
    set img gk_machine_${t}_${w}x$h
    if {$img in [image names]} {return $img}
    image create photo $img -width $w -height $h
    switch $t {
        c64 {
            set b [expr {max(3, $w / 10)}]
            $img put #6c5eb5 -to 0 0 $w $h
            $img put #352879 -to $b $b [expr {$w - $b}] [expr {$h - $b}]
            # Big pixels: a sprite of 4 x 4 blocks.
            set p [expr {max(2, $h / 9)}]
            foreach {x y c} {1 1 #f0e86c 2 1 #f0e86c 1 2 #f0e86c 2 2 #f0e86c 0 2 #ffffff 3 2 #ffffff 1 3 #cc5500 2 3 #cc5500} {
                set x0 [expr {$w / 2 - 2 * $p + $x * $p}]
                set y0 [expr {$h / 2 - 2 * $p + $y * $p}]
                $img put $c -to $x0 $y0 [expr {$x0 + $p}] [expr {$y0 + $p}]
            }
        }
        nes {
            $img put #000000 -to 0 0 $w $h
            set s [expr {max(2, $h / 12)}]
            set cols {#f83800 #00b800 #0078f8 #f8b800 #d800cc #3cbcfc}
            set i 0
            for {set y [expr {$h / 2}]} {$y + $s <= $h} {incr y $s} {
                for {set x 0} {$x + $s <= $w} {incr x $s} {
                    $img put [lindex $cols [expr {($x / $s + $y / $s) % 2 ? 0 : 3}]] -to $x $y [expr {$x + $s - 1}] [expr {$y + $s - 1}]
                }
            }
            for {set k 0} {$k < 4} {incr k} {
                set x [expr {$w / 5 * ($k + 1) - $s}]
                $img put [lindex $cols [expr {$k + 1}]] -to $x [expr {$h / 4}] [expr {$x + 2 * $s}] [expr {$h / 4 + 2 * $s}]
            }
        }
    }
    return $img
}

# Opens the card that asks to switch to machine T. DONE, when given,
# runs when the card closes (the first run). With T the machine of now,
# the card asks which machine to use.
proc gk::machine::ask {t {done ""}} {
    variable names
    variable lines
    set ::gk::machine::done $done
    set now [dict get [gk::files::project] target]
    if {[winfo exists .machine]} {destroy .machine}
    ttk::frame .machine -padding 24 -relief solid -borderwidth 4
    if {$t eq $now} {
        set text "This game is for the [dict get $names $now]. Which machine do you want?"
    } else {
        set text "Make this game for the [dict get $names $t]?"
    }
    ttk::label .machine.text -text $text -font [gk::theme::font title] -wraplength 640 -justify left
    ttk::frame .machine.choices
    foreach m {c64 nes} {
        ttk::frame .machine.choices.$m
        ttk::button .machine.choices.$m.b -text [expr {$m eq $now ? "Keep the [dict get $names $m]" : "Use the [dict get $names $m]"}] \
            -style Big.TButton -compound top -image [picture $m 200 120] -command [list gk::machine::choose $m]
        ttk::label .machine.choices.$m.l -text [dict get $lines $m] -wraplength 220 -justify left
        pack .machine.choices.$m.b -side top
        pack .machine.choices.$m.l -side top -pady {8 0}
        pack .machine.choices.$m -side left -padx 12 -anchor n
    }
    ttk::label .machine.note -text "Your sprites and sounds stay as they are. Bit can make them again for the new machine." \
        -wraplength 640 -justify left
    pack .machine.text -side top -anchor w -pady {0 16}
    pack .machine.choices -side top
    pack .machine.note -side top -anchor w -pady {16 0}
    place .machine -in .main -relx 0.5 -y 48 -anchor n
    raise .machine
    focus .machine.choices.$t.b
    gk::talk::speak "$text [dict get $lines $t]"
    return .machine
}

# The child picked machine T on the card.
proc gk::machine::choose {t} {
    variable done
    if {[winfo exists .machine]} {destroy .machine}
    set now [dict get [gk::files::project] target]
    if {$t ne $now} {
        setTarget $t
        gk::talk::speak "OK! Now the game is for the [dict get $::gk::machine::names $t]."
    }
    set d $done
    set done ""
    if {$d ne ""} {uplevel #0 $d}
}

# Writes target T in project.gk, with an undo step, and shows it.
proc gk::machine::setTarget {t} {
    if {$t ni {c64 nes}} {error "bad machine \"$t\": must be c64 or nes"}
    set p {}
    if {[file exists [gk::files::abs project.gk]]} {set p [gk::files::readDict project.gk]}
    dict set p target $t
    gk::undo::checkpoint
    gk::files::write project.gk [gk::files::formatDict $p]
    gk::files::snapshot
    changed
}

# project.gk changed: the buttons and the Game tab follow.
proc gk::machine::changed {} {
    refresh
    catch gk::game::refresh
}

# The words of the child about the machine: "for the NES", "the C64",
# "commodore", "nintendo". Gives the machine, or "".
proc gk::machine::heard {text} {
    set t [string tolower $text]
    if {[regexp {\m(nes|nintendo)\M} $t]} {return nes}
    if {[regexp {\m(c64|c 64|commodore|c-64)\M} $t]} {return c64}
    return ""
}
