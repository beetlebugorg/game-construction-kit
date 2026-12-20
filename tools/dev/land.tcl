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
# tree of the person stays as it is.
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
    dev::git fetch -q origin
    set tree [file join [dev::git rev-parse --git-common-dir] land-tree]
    set tree [file normalize $tree]
    catch {dev::git worktree remove --force $tree}
    dev::git worktree add -q --detach $tree $ref
    set old [pwd]
    cd $tree
    try {
        set has_main [expr {![catch {dev::git rev-parse -q --verify origin/main}]}]
        if {$has_main} {
            if {[catch {dev::git rebase -q origin/main} msg]} {
                catch {dev::git rebase --abort}
                dev::say "land $ref: the rebase on origin/main failed:\n$msg"
                return 1
            }
            set merges [string trim [dev::git rev-list --merges origin/main..HEAD]]
            if {$merges ne ""} {
                dev::say "land $ref: the branch has a merge commit"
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

proc dev::land::watchOnce {} {
    catch {dev::git fetch -q --prune origin}
    set refs [split [string trim [dev::git for-each-ref --format=%(refname:short) refs/remotes/origin/land/]] \n]
    foreach r $refs {
        if {$r eq ""} continue
        set name [string range $r [string length origin/land/] end]
        set log [file join [dev::git rev-parse --git-common-dir] land-$name.log]
        if {[dev::land::one $r] == 0} {
            catch {dev::git push -q origin --delete land/$name}
        } else {
            set f [open $log a]
            puts $f "[clock format [clock seconds]]: the land of $r failed"
            close $f
        }
    }
}
