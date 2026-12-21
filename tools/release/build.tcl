# The programs of a release: one file for each target, as dockyard's
# Build does for an app. Each goes into dist/VERSION/gamekit-VERSION-
# TARGET/ with README.md, LICENSE, licenses/, and NOTES.md, and then
# into a .tar.gz (a .zip for Windows) with its SHA-256 in SHA256SUMS.
#
# A Linux program of another host has the direct and the headless
# backends of ztk, with musl, so the file is static. A macOS program
# made off a Mac has only the headless backend. The Wayland and the
# AppKit windows need a build on that system.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval release {
    variable triples {
        x86_64-linux x86_64-linux-musl aarch64-linux aarch64-linux-musl
        x86_64-macos x86_64-macos aarch64-macos aarch64-macos
        x86_64-windows x86_64-windows-gnu aarch64-windows aarch64-windows-gnu
    }
}

proc release::build {version targets notes} {
    variable triples
    if {$targets eq "all"} {set targets [dict keys $triples]}
    set dist [file join dist $version]
    file mkdir $dist
    set sums {}
    foreach t $targets {
        if {![dict exists $triples $t]} {error "unknown target $t: [join [dict keys $triples] {, }]"}
        set prefix [file normalize [file join $dist build-$t]]
        set cmd [list zig build -Doptimize=ReleaseFast -Dtarget=[dict get $triples $t] --prefix $prefix]
        if {[string match *linux $t]} {lappend cmd -Dbackends=direct,headless}
        if {[string match *macos $t] && $::tcl_platform(os) ne "Darwin"} {lappend cmd -Dbackends=headless}
        dev::say "build $t"
        exec {*}$cmd 2>@1
        set name gamekit-$version-$t
        set dir [file join $dist $name]
        file mkdir $dir $dir/licenses
        set exe [expr {[string match *windows $t] ? "gamekit.exe" : "gamekit"}]
        file copy -force $prefix/bin/$exe $dir/$exe
        file copy -force README.md LICENSE $dir
        foreach f [glob licenses/*] {file copy -force $f $dir/licenses}
        # The assets (share/gamekit): gk::files::asset finds them beside the program.
        file mkdir $dir/share
        file copy -force $prefix/share/gamekit $dir/share/gamekit
        gk::files::write [file join [pwd] $dir NOTES.md] $notes
        # No ROM goes in a bundle (dev::romFile).
        set roms {}
        set todo [list $dir]
        while {[llength $todo]} {
            set todo [lassign $todo d]
            foreach p [glob -nocomplain -directory $d *] {
                if {[file isdirectory $p]} {lappend todo $p} elseif {[dev::romFile $p]} {lappend roms $p}
            }
        }
        if {[llength $roms]} {error "the bundle $name has a ROM: [join $roms {, }]"}
        if {[string match *windows $t]} {
            exec sh -c "cd [list $dist] && zip -qr $name.zip $name"
            set archive $name.zip
        } else {
            exec tar -C $dist -czf $dist/$name.tar.gz $name
            set archive $name.tar.gz
        }
        set sum [lindex [exec shasum -a 256 $dist/$archive] 0]
        append sums "$sum  $archive\n"
        file delete -force $prefix
    }
    gk::files::write [file join [pwd] $dist SHA256SUMS] $sums
    dev::say "The programs are in $dist."
}
