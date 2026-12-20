# The colors and the fonts that the editors draw on their canvases: the
# grids, the plots, the marks of the selection, and the labels. The
# window itself uses the theme `pixel` of ztk as it is (gk::app::start);
# these colors are the colors of src/themes/pixel.css of ztk, light and
# dark, and the labels use its font, Press Start 2P. The terminal pane
# and the values of the parameters keep a monospace font.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::theme {
    variable c {}
}

proc gk::theme::init {dark} {
    variable c
    if {$dark} {
        set c {bg #0f1424 canvas #0a0f1d grid #33467a text #f4f1e6 dim #a9b3cf select #f3bd2c hover #6fa8ff
            plot #5cc86e plot2 #f3bd2c plot3 #b48cff axis #33467a panel #1a2950 spawn #5cc86e enemy #ef5a4f
            item #f3bd2c platform #6fa8ff door #d08cf0 trigger #ff9e64 other #f4f1e6}
    } else {
        set c {bg #e9dfc4 canvas #f7f1de grid #c9bd9c text #1d2238 dim #5d5a6e select #e0702c hover #2f5fb8
            plot #2f8a46 plot2 #e0702c plot3 #6a45c4 axis #c9bd9c panel #ffffff spawn #2f8a46 enemy #c83a3a
            item #b58a00 platform #2f5fb8 door #8e44ad trigger #d35400 other #1d2238}
    }
}

proc gk::theme::color {name} {
    variable c
    if {[dict exists $c $name]} {return [dict get $c $name]}
    return [dict get $c other]
}

proc gk::theme::font {kind} {
    switch $kind {
        mono {return {{JetBrains Mono} 11}}
        term {return {{JetBrains Mono} 13}}
        small {return {{Press Start 2P} 7}}
        title {return {{Press Start 2P} 10}}
    }
    return {{Press Start 2P} 8}
}
