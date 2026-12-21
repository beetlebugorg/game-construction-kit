# The tests of the dev tool (tools/dev/): the lander (land.tcl), the eval
# set (eval.tcl), and the release (release.tcl). `./dev` runs
# tools/dev/main.tcl, which dispatches one command and exits, so this file
# loads the procs of those files instead. Each git test makes a repository
# in a temp folder, with a bare origin, and the lander runs in that folder.
# The checks of the lander are a stub, and no test pushes to the repository
# of the tree.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval dtest {variable checks 0 mode check}

# The same contract as dev::say of main.tcl: the text goes to the log of
# ::dev::sayLog while that variable exists. The output is not printed.
namespace eval dev {}
set ::dev::root [file normalize [file join $gk::test::root ..]]
proc dev::say {text} {
    if {[info exists ::dev::sayLog]} {append ::dev::sayLog $text\n}
}
foreach f {check.tcl eval.tcl land.tcl release.tcl} {source [file join $::dev::root tools dev $f]}

# The checks are a stub: the tests of the lander do not run the checks.
proc dev::runChecks {{names {}}} {
    incr ::dtest::checks
    return 0
}

# A land of the stub: one failed land, with a line of its faults. In the
# error mode it also fails with an error, as a rejected push does.
proc dev::land::one {ref} {
    dev::say "land $ref: a check failed; main did not change"
    if {$::dtest::mode eq "error"} {error "push rejected"}
    return 1
}

proc dtest::git {args} {
    exec git -c user.name=Test -c user.email=test@example.invalid {*}$args
}

proc dtest::write {rel text} {
    file mkdir [file dirname $rel]
    set f [open $rel w]
    puts -nonewline $f $text
    close $f
}

# Runs BODY with the folder DIR as the cwd, and gives its value.
proc dtest::in {dir body} {
    set old [pwd]
    cd $dir
    try {return [uplevel 1 $body]} finally {cd $old}
}

# A new repository on main with one pushed commit. It has the files of
# the release: the version and the changelog. Gives its folder.
proc dtest::repo {} {
    set d [gk::test::tempdir]
    set origin [file join $d origin.git]
    set work [file join $d work]
    exec git init -q --bare $origin
    exec git init -q -b main $work
    dtest::in $work {
        dtest::git remote add origin $origin
        dtest::write build.zig.zon ".version = \"0.1.0\",\n"
        dtest::write src/main.zig "pub const version = \"0.1.0\";\n"
        dtest::write CHANGELOG.md "# Changelog\n\n## Unreleased\n\n- **First** item.\n"
        dtest::git add -A
        dtest::git commit -q -m one
        dtest::git push -q origin main
    }
    return $work
}

# The commit of main on the origin.
proc dtest::originMain {} {
    lindex [dtest::git ls-remote origin refs/heads/main] 0
}

test land-merge-commit-refused {
    set work [dtest::repo]
    dtest::in $work {
        dtest::git checkout -q -b side
        dtest::write b.txt "b\n"
        dtest::git add -A
        dtest::git commit -q -m side
        dtest::git checkout -q -b feature main
        dtest::write c.txt "c\n"
        dtest::git add -A
        dtest::git commit -q -m feature
        dtest::git merge -q --no-ff -m "Merge side" side
        set before [dtest::originMain]
        set ::dtest::checks 0
        set ::dev::sayLog ""
        set r [dev::land::locked feature]
        set moved [expr {[dtest::originMain] ne $before}]
        list $r $moved $::dtest::checks [string match "*merge commit*" $::dev::sayLog]
    }
} {1 0 0 1}

test land-watch-keeps-running-after-error {
    set work [dtest::repo]
    dtest::in $work {
        dtest::git push -q origin HEAD:refs/heads/land/x
        set log [file join [dev::git rev-parse --git-common-dir] land-x.log]
        set ::dtest::mode check
        set code1 [catch {dev::land::watchOnce} err1]
        set text1 [dev::readFile $log]
        set ::dtest::mode error
        set code2 [catch {dev::land::watchOnce} err2]
        set text2 [dev::readFile $log]
        list $code1 [string match "*a check failed*" $text1] $code2 [string match "*push rejected*" $text2]
    }
} {0 1 0 1}

test eval-unknown-case-fails {
    set err [catch {dev::cmd::eval prompts no-such-case} msg]
    list $err [string match "*no-such-case*" $msg]
} {1 1}

test eval-jobs-validated {
    set r {}
    foreach v {0 x -1} {lappend r [catch {dev::eval::jobs $v}]}
    lappend r [dev::eval::jobs 3]
    set r
} {1 1 1 3}

test eval-sentence-initial-word-not-a-name {
    set c [dict create say "My name is Sam." style private]
    set ok [dev::eval::score $c [dict create state done answer "My plan is a maze with ten rooms." tools {}]]
    set name [dev::eval::score $c [dict create state done answer "Sam is a fine name." tools {}]]
    list [llength $ok] [string match "*says Sam*" $name]
} {0 1}

test release-existing-tag-writes-nothing {
    set work [dtest::repo]
    dtest::in $work {
        dtest::git tag v0.2.0
        set before [dtest::git rev-list --count HEAD]
        set err [catch {gk::test::in $work {dev::cmd::release 0.2.0}} msg]
        list $err [string match "*v0.2.0*" $msg] \
            [expr {[dtest::git rev-list --count HEAD] == $before}] \
            [expr {[string trim [dtest::git status --porcelain]] eq ""}]
    }
} {1 1 1 1}
