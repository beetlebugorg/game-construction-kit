# The row under the map of the Levels tab for the selected objects.
#
# One selected object, or a group (src/level/group.tcl), shows big
# buttons to move it a cell left, right, up, or down, and to delete it.
# An enemy, coin, door, or platform, or a group of one kind, also shows
# a row for each of its settings (src/level/things.tcl): the name and
# the value in plain words, and big Less and More buttons, or a Change
# button for a choice of words, which goes to the next word and back to
# the first. A door has a menu of the levels in place of the buttons.
# A press changes the objects, saves the level, and makes one undo
# step, as a change by Bit does. Another selection empties the row.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::thingsui {}

proc gk::thingsui::build {f} {
    ttk::frame $f
    return $f
}

# The selected objects of the open level: a list of dicts.
proc gk::thingsui::selected {} {
    set sel [gk::sel::get]
    set ids [gk::group::ids $sel $::gk::leveled::path]
    if {![llength $ids]} {return {}}
    return [lmap o [dict get $::gk::leveled::d objects] {if {[dict get $o id] in $ids} {set o} continue}]
}

proc gk::thingsui::show {f} {
    if {![winfo exists $f]} return
    foreach c [winfo children $f] {destroy $c}
    set objs [selected]
    if {![llength $objs]} return
    ttk::frame $f.acts
    set kinds [lsort -unique [lmap o $objs {dict get $o kind}]]
    set what [expr {[llength $objs] == 1 ? "[lindex $kinds 0] #[dict get [lindex $objs 0] id]" : "[llength $objs] picked"}]
    ttk::label $f.acts.what -text $what -font [gk::theme::font title]
    pack $f.acts.what -side left -padx {8 12}
    foreach {name label dx dy} {left Left -1 0 right Right 1 0 up Up 0 -1 down Down 0 1} {
        ttk::button $f.acts.$name -text $label -command [list gk::thingsui::move $dx $dy]
        pack $f.acts.$name -side left -padx 2 -ipady 6 -ipadx 4
    }
    ttk::button $f.acts.delete -text "Delete" -command gk::thingsui::delete
    pack $f.acts.delete -side left -padx {12 2} -ipady 6 -ipadx 6
    pack $f.acts -side top -fill x -pady {4 0}
    if {[llength $kinds] != 1 || ![llength [gk::things::names [lindex $kinds 0]]]} return
    set kind [lindex $kinds 0]
    ttk::frame $f.set
    pack $f.set -side top -fill x -pady 4
    set s [gk::things::settings [lindex $objs 0]]
    set i 0
    foreach key [gk::things::names $kind] {
        set r [gk::things::rule $kind $key]
        set v [dict get $s $key]
        # A group whose values differ shows "mixed".
        foreach o $objs {if {[dict get [gk::things::settings $o] $key] ne $v} {set v mixed}}
        ttk::label $f.set.l$i -text "[string totitle $key]: [expr {$v eq "" ? "none" : $v}]" -font [gk::theme::font title]
        pack $f.set.l$i -side left -padx {8 2}
        if {[lindex $r 0] eq "text"} {
            ttk::menubutton $f.set.m$i -text "Pick a level" -menu $f.set.m$i.m
            menu $f.set.m$i.m -tearoff 0
            foreach rel [gk::files::assets level] {
                set name [file rootname [file tail $rel]]
                $f.set.m$i.m add command -label $name -command [list gk::thingsui::change $key $name]
            }
            pack $f.set.m$i -side left -padx 4 -ipady 6
        } elseif {[lindex $r 0] eq "choice"} {
            ttk::button $f.set.more$i -text "Change" -command [list gk::thingsui::change $key more]
            pack $f.set.more$i -side left -padx 2 -ipady 6 -ipadx 6
        } else {
            set words [expr {$key eq "speed" ? {Slower Faster} : {Less More}}]
            ttk::button $f.set.less$i -text [lindex $words 0] -command [list gk::thingsui::change $key less]
            ttk::button $f.set.more$i -text [lindex $words 1] -command [list gk::thingsui::change $key more]
            pack $f.set.less$i $f.set.more$i -side left -padx 2 -ipady 6 -ipadx 6
        }
        incr i
    }
}

# Saves the new level D, with one undo step, and keeps the objects IDS
# selected. The checkpoint before the save makes each press a step of
# its own, also right after an undo.
proc gk::thingsui::commit {d ids} {
    gk::undo::checkpoint
    set ::gk::leveled::d $d
    gk::level::save $::gk::leveled::path $d
    gk::undo::checkpoint
    gk::leveled::draw
    if {[llength $ids]} {
        gk::leveled::pick $ids
    } else {
        gk::sel::clear
        gk::leveled::markSelection
        gk::leveled::showInfo
    }
}

# Sets KEY of the selected objects to VALUE (a value, more, or less).
proc gk::thingsui::change {key value} {
    gk::leveled::sync
    set objs [selected]
    if {![llength $objs]} return
    set ids [lmap o $objs {dict get $o id}]
    if {$value eq "more"} {
        set o [lindex $objs 0]
        set r [gk::things::rule [dict get $o kind] $key]
        # A choice goes round: after the last word comes the first.
        if {[lindex $r 0] eq "choice" && [dict get [gk::things::settings $o] $key] eq [lindex $r 1 end]} {
            set value [lindex $r 1 0]
        }
    }
    commit [lindex [gk::things::change $::gk::leveled::d $ids $key $value] 0] $ids
}

proc gk::thingsui::move {dx dy} {
    gk::leveled::sync
    set ids [lmap o [selected] {dict get $o id}]
    if {![llength $ids]} return
    commit [gk::group::move $::gk::leveled::d $ids $dx $dy] $ids
}

proc gk::thingsui::delete {} {
    gk::leveled::sync
    set ids [lmap o [selected] {dict get $o id}]
    if {![llength $ids]} return
    commit [gk::group::delete $::gk::leveled::d $ids] {}
}
