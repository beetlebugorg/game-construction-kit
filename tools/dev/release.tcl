# `./dev release VERSION`: the steps of a release, on a clean main.
#
# 1. The entries of changes/ go into a section of CHANGELOG.md for the
#    version, and their files move to changes/VERSION/.
# 2. The version goes into build.zig.zon and src/main.zig.
# 3. One commit, "Release VERSION", and the tag vVERSION, both local.
# 4. With -build, the program of each target goes into dist/VERSION/,
#    as gamekit-VERSION-TARGET with its notes and licenses
#    (tools/release/build.tcl).
#
# The push of the tag and the upload of the programs are the decision
# of the owner (docs/dev/release.md), so this command does neither.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval dev::release {}

# The entries of changes/, each a list item, in the order of the names.
proc dev::release::entries {} {
    set out {}
    foreach f [lsort [glob -nocomplain changes/*.md]] {
        if {[file tail $f] eq "README.md"} continue
        set text [string trim [dev::readFile $f]]
        regsub -all {<!--[^>]*-->\n?} $text {} text
        lappend out [list $f [string trim $text]]
    }
    return $out
}

proc dev::release::notes {version} {
    set out "## $version\n\n"
    foreach e [entries] {append out "[lindex $e 1]\n"}
    return $out
}

proc dev::cmd::release {args} {
    set version [lindex $args 0]
    if {![regexp {^\d+\.\d+\.\d+(-[a-z]+\.\d+)?$} $version]} {error "usage: release VERSION ?-build TARGETS?, such as 0.2.0"}
    set build [expr {[lindex $args 1] eq "-build" ? [lindex $args 2] : ""}]
    if {[string trim [dev::git status --porcelain]] ne ""} {error "the tree has changes: commit or stash them first"}
    # Checked before any write: the tag comes last, and an existing tag
    # fails after the release commit.
    if {![catch {dev::git rev-parse -q --verify refs/tags/v$version}]} {error "the tag v$version exists: choose another version"}
    if {[file exists changes/$version]} {error "changes/$version exists: choose another version"}
    set notes [dev::release::notes $version]
    set log [dev::readFile CHANGELOG.md]
    set mark "## Unreleased\n"
    set at [string first $mark $log]
    if {$at < 0} {error "CHANGELOG.md has no \"## Unreleased\" section"}
    set at [expr {$at + [string length $mark]}]
    set log "[string range $log 0 [expr {$at - 1}]]\n$notes[string range $log $at end]"
    gk::files::write CHANGELOG.md $log
    file mkdir changes/$version
    foreach e [dev::release::entries] {dev::git mv [lindex $e 0] changes/$version/}
    foreach {file re} {build.zig.zon {(\.version = ")[^"]*(")} src/main.zig {(pub const version = ")[^"]*(")}} {
        set text [dev::readFile $file]
        regsub $re $text "\\1$version\\2" text
        gk::files::write $file $text
    }
    dev::git add CHANGELOG.md build.zig.zon src/main.zig changes
    dev::git commit -q -m "Release $version"
    dev::git tag -a v$version -m "gamekit $version"
    dev::say "Committed and tagged v$version (local). The notes:\n$notes"
    if {$build ne ""} {
        uplevel #0 [list source [file join $::dev::root tools/release/build.tcl]]
        ::release::build $version [split $build ,] $notes
    }
    return 0
}
