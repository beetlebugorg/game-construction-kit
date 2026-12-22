# The grown-ups' menu: the voice settings, the log, and the download of
# the speech model. A child needs none of it to start: the defaults work
# offline after the first download.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::grownups {
    variable button ""
    variable timers {}
    variable opened 0
    variable stt auto
    variable tts auto
    variable cloud 0
}

# The small button in the corner of the status bar: a hold of 3 s opens
# the menu, and a shorter press does nothing, so a child does not open
# it by chance. The button counts down while it is held. Ctrl+Shift+G
# opens it from the keyboard.
proc gk::grownups::build {corner} {
    variable button $corner
    ::menu .grownups -tearoff 0
    .grownups add command -label "Settings..." -accelerator Ctrl+, -command gk::access::show
    .grownups add command -label "Voice settings..." -command gk::grownups::settings
    .grownups add command -label "Show or hide What Bit did" -accelerator Ctrl+L -command gk::drawer::toggle
    .grownups add command -label "Type instead of talking" -accelerator Return -command gk::talk::type
    .grownups add command -label "Download the speech model" -command gk::grownups::fetch
    .grownups add separator
    .grownups add command -label "Bit's look..." -command gk::looked::show
    .grownups add command -label "Bit's voice..." -command gk::voiced::show
    .grownups add command -label "C64 ROMs folder..." -command gk::grownups::roms
    .grownups add command -label "Restart the agent program" -command gk::grownups::restart
    ttk::label $corner -text "Grown-ups" -foreground [gk::theme::color dim] -cursor hand2
    bind $corner <ButtonPress-1> gk::grownups::press
    bind $corner <ButtonRelease-1> gk::grownups::release
    bind all <Control-l> gk::drawer::toggle
    # The keys of the menu for a grown-up with no mouse: Ctrl+Shift+G
    # opens it, and Ctrl+comma opens the settings (Command+comma on a
    # Mac), as in other programs.
    bind all <Control-Shift-KeyPress-G> gk::grownups::open
    bind all <Control-comma> gk::access::show
    catch {bind all <Command-comma> gk::access::show}
    return $corner
}

proc gk::grownups::press {} {
    variable timers
    variable button
    release
    foreach {ms text} {0 "Hold 3" 1000 "Hold 2" 2000 "Hold 1"} {
        lappend timers [after $ms [list $button configure -text $text]]
    }
    lappend timers [after 3000 gk::grownups::open]
}

proc gk::grownups::release {} {
    variable timers
    variable button
    foreach t $timers {after cancel $t}
    set timers {}
    if {[winfo exists $button]} {$button configure -text "Grown-ups"}
}

# Opens the menu at the corner button. Gives the menu.
proc gk::grownups::open {} {
    variable button
    variable opened
    release
    incr opened
    # The button is narrower while it counts down: the place of its left
    # edge is right only after the text is "Grown-ups" again. The menu
    # ends at the top of the button.
    update idletasks
    set y [expr {[winfo rooty $button] - [winfo reqheight .grownups]}]
    catch {tk_popup .grownups [winfo rootx $button] [expr {max(0, $y)}]}
    return .grownups
}

# Stops the agent program and starts it again, with no request.
proc gk::grownups::restart {} {
    gk::agent::stop
    if {![gk::agent::available]} return
    if {[catch gk::agent::start m]} {
        gk::log "agent: $m"
        gk::drawer::add error $m
    }
}

proc gk::grownups::fetch {} {
    if {![gk::voice::stt::speech::fetch]} {
        gk::bit::say [expr {[gk::voice::stt::speech::cached] ? "I have my ears already." : "I can't download my ears here."}]
    }
}

# The window of the voice settings: the backend of each kind, in the
# order, with the reason when one does not work, and the cloud switch.
proc gk::grownups::settings {} {
    variable stt
    variable tts
    variable cloud
    set w .voice
    if {[winfo exists $w]} {destroy $w}
    toplevel $w
    wm title $w "Voice settings"
    set stt [gk::voice::setting stt]
    set tts [gk::voice::setting tts]
    set cloud [gk::voice::setting cloud]
    foreach {kind title} {stt "Listening (speech to text)" tts "Talking (text to speech)"} {
        ttk::labelframe $w.$kind -text $title
        ttk::radiobutton $w.$kind.auto -text "Automatic: [gk::grownups::name $kind [gk::voice::pick $kind]]" \
            -value auto -variable gk::grownups::$kind -command [list gk::grownups::changed $kind]
        pack $w.$kind.auto -anchor w -padx 8 -pady 2
        foreach {name why} [gk::voice::backends $kind] {
            set text [name $kind $name]
            if {$why ne ""} {append text " ($why)"}
            ttk::radiobutton $w.$kind.$name -text $text -value $name -variable gk::grownups::$kind \
                -command [list gk::grownups::changed $kind]
            if {$why ne ""} {$w.$kind.$name state disabled}
            pack $w.$kind.$name -anchor w -padx 8 -pady 2
        }
        pack $w.$kind -fill x -padx 12 -pady 8
    }
    ttk::checkbutton $w.cloud -text "Allow voice services on the internet (off by default)" \
        -variable gk::grownups::cloud -command [list gk::grownups::cloudChanged $w]
    ttk::button $w.close -text "Close" -command [list destroy $w]
    # The switch shows only when a service on the internet works in this
    # build: with none, it has no effect.
    set any 0
    foreach kind {stt tts} {
        foreach {name why} [gk::voice::backends $kind] {
            if {$name eq "cloud" && $why eq ""} {set any 1}
        }
    }
    if {$any} {pack $w.cloud -anchor w -padx 12 -pady 4}
    pack $w.close -anchor e -padx 12 -pady 8
    return $w
}

proc gk::grownups::changed {kind} {
    gk::voice::setting $kind [set ::gk::grownups::$kind]
}

proc gk::grownups::name {kind name} {
    set names {
        stt,speech "ztcl::speech, on this computer"
        stt,system "the recognizer of the system"
        stt,cloud "a service on the internet"
        tts,ours "the voice model of ztcl, on this computer"
        tts,system "the voices of the system"
        tts,cloud "a service on the internet"
    }
    if {$name eq ""} {return "none works now"}
    return [dict get $names $kind,$name]
}

# The cloud switch changed: the setting, and the Automatic lines show
# the backend of now.
proc gk::grownups::cloudChanged {w} {
    gk::voice::setting cloud $::gk::grownups::cloud
    foreach kind {stt tts} {
        $w.$kind.auto configure -text "Automatic: [name $kind [gk::voice::pick $kind]]"
    }
}

# Asks for the folder of the C64 ROMs (KERNAL, BASIC, character) and
# keeps it in the settings. A folder without the three ROMs clears the
# setting, and the ROMs come from VICE on this computer.
proc gk::grownups::roms {} {
    set dir [tk_chooseDirectory -title "The folder of the C64 ROMs" -mustexist 1]
    if {$dir eq ""} return
    if {[llength [gk::c64::roms $dir]] < 3} {
        tk_messageBox -title "C64 ROMs" -message "That folder has no kernal, basic, and chargen files. The C64 ROMs come from VICE on this computer (brew install vice)."
        set dir ""
    }
    gk::voice::setting c64roms $dir
    gk::voice::save
}
