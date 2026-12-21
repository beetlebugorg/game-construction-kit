# The colors and the fonts that the editors draw on their canvases: the
# grids, the plots, the marks of the selection, and the labels. The
# window itself uses the theme `pixel` of ztk (gk::app::start), with the
# overrides of `fixes` (gk::theme::css): the colors of pixel.css that do
# not meet the contrast bar below, until ztk changes them. The canvas
# colors follow pixel.css, light and dark, and the labels use its font,
# Press Start 2P.
#
# The contrast bar (WCAG 2.2 AA, light and dark): text 4.5:1, and 7:1 for
# the body text; UI parts (lines, focus rings, plot lines, marks, the
# lights of Bit) 3:1 against what is next to them. `pairs` lists each
# pair with its minimum; `./dev check contrast` measures them. The
# palette of the C64 and the NES is hardware and is not in the bar. The terminal pane
# and the values of the parameters keep a monospace font.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::theme {
    variable c {}
    # The variables of pixel.css that gamekit sets, for each scheme.
    variable fixes {
        light {
            --focus #b0561f --ring #b0561f --focus-ring #b0561f --safe #256c37 --danger #ae3232
            --off-fg #716b5c --rule #7d7560 --track #7d7560
        }
        dark {
            --off-fg #7f8aad --rule #6c7aa1 --track #6c7aa1
        }
    }
    # FOREGROUND BACKGROUND MINIMUM: a name with -- is a variable of the
    # window (pixel.css and fixes), else a canvas color of `init`, or
    # bit:STATE for a light of Bit (assets/bit/bit.txt).
    variable pairs {
        --fg --bg 7  --fg --surface 7  --fg --field 7  --fg --control 7
        --muted --bg 4.5  --muted --surface 4.5
        --accent-fg --accent 4.5  --danger-fg --danger 4.5  --safe-fg --safe 4.5
        --warn-fg --warn 4.5  --safe --bg 4.5  --danger --bg 4.5
        --off-fg --off-bg 3  --focus --bg 3  --focus --surface 3  --focus --field 3
        --rule --bg 3  --track --bg 3  --line --bg 3  --border --field 3
        text bg 7  dim bg 4.5  text canvas 7  dim canvas 4.5
        grid canvas 3  axis canvas 3  select canvas 3  hover canvas 3
        plot canvas 3  plot2 canvas 3  plot3 canvas 3
        canvas go 4.5  canvas stop 4.5
        hover panel 4.5  dim panel 4.5  text panel 7
        spawn canvas 3  enemy canvas 4.5  item canvas 3  coin canvas 3  platform canvas 3
        door canvas 3  trigger canvas 3  other canvas 3
        bit:idle bg 3  bit:listening bg 3  bit:thinking bg 3
        bit:speaking bg 3  bit:sorry bg 3
    }
}

# The CSS of the fixes, for `ztk::style add`.
proc gk::theme::css {} {
    variable fixes
    set css ":root {"
    foreach {k v} [dict get $fixes light] {append css " $k: $v;"}
    append css " }\n@media (prefers-color-scheme: dark) { :root {"
    foreach {k v} [dict get $fixes dark] {append css " $k: $v;"}
    append css " } }\n"
    return $css
}

proc gk::theme::init {dark} {
    variable c
    if {$dark} {
        set c {bg #0f1424 canvas #0a0f1d grid #54648f text #f4f1e6 dim #a9b3cf select #f3bd2c hover #6fa8ff
            plot #5cc86e plot2 #f3bd2c plot3 #b48cff axis #54648f panel #1a2950 spawn #5cc86e enemy #ef5a4f
            item #f3bd2c coin #f3bd2c platform #6fa8ff door #d08cf0 trigger #ff9e64 other #f4f1e6
            go #5cc86e stop #ef5a4f}
    } else {
        set c {bg #e9dfc4 canvas #f7f1de grid #8f866f text #1d2238 dim #5d5a6e select #b0561f hover #2f5fb8
            plot #2f8a46 plot2 #b0561f plot3 #6a45c4 axis #8f866f panel #ffffff spawn #2f8a46 enemy #c83a3a
            item #8a6a00 coin #8a6a00 platform #2f5fb8 door #8e44ad trigger #d35400 other #1d2238
            go #256c37 stop #a8302e}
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

# A mark of the selection or the hover on the pixels of a game: a black
# line of 4 pixels under a white line of 2, so that it shows on each
# color of the C64 and NES palettes. DASH makes the white line dashed
# (marching ants: black and white). Gives the ids of the two items.
proc gk::theme::mark {c x0 y0 x1 y1 tags {dash {}}} {
    set a [$c create rectangle $x0 $y0 $x1 $y1 -outline #000000 -width 4 -tags $tags]
    set b [$c create rectangle $x0 $y0 $x1 $y1 -outline #ffffff -width 2 -dash $dash -tags $tags]
    return [list $a $b]
}
