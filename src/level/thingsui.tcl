# The settings of the selected object, under the map of the Levels tab.
#
# A selected enemy, coin, door, or platform shows a row for each of its
# settings (src/level/things.tcl): the name and the value in plain
# words, and big Less and More buttons, or a Change button for a choice of
# words, which goes to the next word and back to the first. A door has a menu of the levels
# in place of the buttons. A press changes the object, saves the level,
# and makes one undo step, as a change by Bit does. Another selection,
# or an object of another kind, empties the row.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::thingsui {}

proc gk::thingsui::build {f} {
    ttk::frame $f
    return $f
}

# The selected object of the open level, or {}.
proc gk::thingsui::selected {} {
    set sel [gk::sel::get]
    if {![dict size $sel] || [dict get $sel editor] ne "level" || [dict get $sel what] ne "object"} {return {}}
    if {[dict get $sel file] ne $::gk::leveled::path} {return {}}
    return [dict get $sel object]
}

proc gk::thingsui::show {f} {
    if {![winfo exists $f]} return
    foreach c [winfo children $f] {destroy $c}
    set o [selected]
    if {![llength $o] || ![llength [gk::things::names [dict get $o kind]]]} return
    set s [gk::things::settings $o]
    set i 0
    foreach key [gk::things::names [dict get $o kind]] {
        set r [gk::things::rule [dict get $o kind] $key]
        set v [dict get $s $key]
        ttk::label $f.l$i -text "[string totitle $key]: [expr {$v eq "" ? "none" : $v}]" -font [gk::theme::font title]
        pack $f.l$i -side left -padx {8 2}
        if {[lindex $r 0] eq "text"} {
            ttk::menubutton $f.m$i -text "Pick a level" -menu $f.m$i.m
            menu $f.m$i.m -tearoff 0
            foreach rel [gk::files::assets level] {
                set name [file rootname [file tail $rel]]
                $f.m$i.m add command -label $name -command [list gk::thingsui::change $key $name]
            }
            pack $f.m$i -side left -padx 4 -ipady 6
        } elseif {[lindex $r 0] eq "choice"} {
            ttk::button $f.more$i -text "Change" -command [list gk::thingsui::change $key more]
            pack $f.more$i -side left -padx 2 -ipady 6 -ipadx 6
        } else {
            set words [expr {$key eq "speed" ? {Slower Faster} : {Less More}}]
            ttk::button $f.less$i -text [lindex $words 0] -command [list gk::thingsui::change $key less]
            ttk::button $f.more$i -text [lindex $words 1] -command [list gk::thingsui::change $key more]
            pack $f.less$i $f.more$i -side left -padx 2 -ipady 6 -ipadx 6
        }
        incr i
    }
}

# Sets KEY of the selected object to VALUE (a value, more, or less).
proc gk::thingsui::change {key value} {
    if {$value eq "more"} {
        set o [selected]
        set r [expr {[llength $o] ? [gk::things::rule [dict get $o kind] $key] : {}}]
        # A choice goes round: after the last word comes the first.
        if {[lindex $r 0] eq "choice" && [dict get [gk::things::settings $o] $key] eq [lindex $r 1 end]} {
            set value [lindex $r 1 0]
        }
    }
    set o [selected]
    if {![llength $o]} return
    set d [lindex [gk::things::change $::gk::leveled::d [dict get $o id] $key $value] 0]
    set ::gk::leveled::d $d
    set rel $::gk::leveled::path
    gk::level::save $rel $d
    gk::undo::checkpoint
    gk::leveled::draw
    gk::leveled::selectCell [dict get $o x] [dict get $o y]
}
