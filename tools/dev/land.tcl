# `./dev land`: the only way to main. There are no pull requests: a
# change is a branch, and a land puts it on main.
#
#   ./dev land BRANCH     rebase BRANCH on origin/main, run the checks of
#                         the areas that it changes, and push it to main
#                         with a fast-forward
#   ./dev land -dry       the same checks on the current branch, with no
#                         rebase and no push
#   ./dev land -watch     land each branch land/NAME of origin, then
#                         delete it; a failed land keeps the branch and
#                         writes the faults to .git/land-NAME.log
#
# The lander works in a worktree of its own in .git/land-tree, so the
# tree of the person stays as it is. One land runs at a time: a land
# holds the folder .git/land-lock, with the PID of its process in it,
# and a second land waits for it. A lock of a process that has ended is
# stale, and the next land takes it.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval dev::land {}

proc dev::git {args} {
    exec git {*}$args 2>@1
}

proc dev::cmd::land {args} {
    if {[lindex $args 0] eq "-dry"} {
        catch {dev::git fetch -q origin}
        set ::dev::base origin/main
        if {[catch {dev::git rev-parse -q --verify origin/main}]} {set ::dev::base ""}
        return [dev::runChecks]
    }
    if {[lindex $args 0] eq "-watch"} {
        while 1 {
            dev::land::watchOnce
            after 60000
        }
    }
    if {[llength $args] != 1} {error "usage: land ?-dry? BRANCH | land -watch"}
    return [dev::land::one [lindex $args 0]]
}

# Lands one ref. Gives 0 on a push, else 1.
proc dev::land::one {ref} {
    dev::land::lock
    try {
        return [dev::land::locked $ref]
    } finally {
        dev::land::unlock
    }
}

# Waits until this process holds the lock of the lander.
proc dev::land::lock {} {
    set dir [file normalize [file join [dev::git rev-parse --git-common-dir] land-lock]]
    set said 0
    while {[catch {file mkdir $dir; set f [open [file join $dir pid] {WRONLY CREAT EXCL}]}]} {
        set pid ""
        catch {set p [open [file join $dir pid]]; set pid [string trim [read $p]]; close $p}
        if {$pid ne "" && [catch {exec kill -0 $pid}]} {
            dev::say "land: the lock of process $pid is stale: take it"
            file delete -force $dir
            continue
        }
        if {!$said} {dev::say "land: another land (process $pid) runs: wait"; set said 1}
        after 5000
    }
    puts $f [pid]
    close $f
    set ::dev::land::lockdir $dir
}

proc dev::land::unlock {} {
    if {[info exists ::dev::land::lockdir]} {
        file delete -force $::dev::land::lockdir
        unset ::dev::land::lockdir
    }
}

proc dev::land::locked {ref} {
    dev::git fetch -q origin
    set tree [file join [dev::git rev-parse --git-common-dir] land-tree]
    set tree [file normalize $tree]
    catch {dev::git worktree remove --force $tree}
    # A land that stopped before its end can leave the folder with no
    # worktree of git: delete it and prune, so worktree add can make it.
    file delete -force $tree
    catch {dev::git worktree prune}
    dev::git worktree add -q --detach $tree $ref
    set old [pwd]
    cd $tree
    try {
        set has_main [expr {![catch {dev::git rev-parse -q --verify origin/main}]}]
        # Checked before the rebase: a rebase replays the commits of a merge
        # as a line, so the rebased branch has no merge to find.
        set merges [string trim [dev::git rev-list --merges [expr {$has_main ? "origin/main..HEAD" : "HEAD"}]]]
        if {$merges ne ""} {
            dev::say "land $ref: the branch has a merge commit"
            return 1
        }
        if {$has_main} {
            if {[catch {dev::git rebase -q --force-rebase origin/main} msg]} {
                catch {dev::git rebase --abort}
                dev::say "land $ref: the rebase on origin/main failed:\n$msg"
                return 1
            }
            set ::dev::base origin/main
        } else {
            set ::dev::base ""
        }
        if {[dev::runChecks]} {
            dev::say "land $ref: a check failed; main did not change"
            return 1
        }
        dev::git push -q origin HEAD:refs/heads/main
        dev::say "land $ref: main is now [string range [dev::git rev-parse HEAD] 0 11]"
        return 0
    } finally {
        cd $old
        catch {dev::git worktree remove --force $tree}
    }
}

# Lands each branch land/NAME of origin. A land that fails, or raises an
# error such as a rejected push, writes its lines and the error to the
# log, keeps the branch, and the next branch still lands.
proc dev::land::watchOnce {} {
    catch {dev::git fetch -q --prune origin}
    set refs [split [string trim [dev::git for-each-ref --format=%(refname:short) refs/remotes/origin/land/]] \n]
    foreach r $refs {
        if {$r eq ""} continue
        set name [string range $r [string length origin/land/] end]
        set log [file join [dev::git rev-parse --git-common-dir] land-$name.log]
        set ::dev::sayLog ""
        set code [catch {dev::land::one $r} result]
        set text $::dev::sayLog
        unset ::dev::sayLog
        if {$code == 0 && $result == 0} {
            catch {dev::git push -q origin --delete land/$name}
        } else {
            if {$code != 0} {append text "$result\n"}
            set f [open $log a]
            puts $f "[clock format [clock seconds]]: the land of $r failed"
            puts -nonewline $f $text
            close $f
        }
    }
}
