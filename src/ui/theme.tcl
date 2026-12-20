# The colors and the fonts of the editors that the theme of ztk does not
# give: the canvases, the grids, and the marks of the selection.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::theme {
    variable c {}
}

proc gk::theme::init {dark} {
    variable c
    if {$dark} {
        set c {canvas #1c1d22 grid #34363d text #d7d9de dim #8a8f99 select #ffcf3a hover #66b3ff
            plot #66d19e plot2 #ffb454 plot3 #b48cff axis #4a4d55 panel #24262c spawn #3ddc84 enemy #ff5d5d
            item #ffd23f platform #4fc3f7 door #c792ea trigger #ff9e64 other #d7d9de}
    } else {
        set c {canvas #f4f4f6 grid #d0d2d8 text #23252b dim #6b707a select #e0a100 hover #2f7de1
            plot #1f9d63 plot2 #d9770b plot3 #7a4fd6 axis #b9bcc4 panel #ffffff spawn #12a150 enemy #d93636
            item #c99a00 platform #1688c9 door #8e44ad trigger #d35400 other #23252b}
    }
}

proc gk::theme::color {name} {
    variable c
    if {[dict exists $c $name]} {return [dict get $c $name]}
    return [dict get $c other]
}

proc gk::theme::font {kind} {
    switch $kind {
        small {return {Helvetica 10}}
        bold {return {Helvetica 11 bold}}
        mono {return TkFixedFont}
        title {return {Helvetica 13 bold}}
    }
    return {Helvetica 11}
}
