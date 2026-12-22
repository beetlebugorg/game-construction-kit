# The names of the kit and of the project in the words of the child.
#
# The speech model does not have the names that a child makes up: it
# writes "Sorp" for the sprite `zorp`. `fix` changes a word to a name of
# the project only when it is sure:
#   - the word is no common English word (`common`), and no name itself;
#   - the word has the sounds of the name (`sounds`: its consonants, with
#     one letter for each sound), and at most 1 letter of 4 is another;
#   - only one name fits.
# Any other word stays as it is: the agent reads it with the names of the
# project at hand, and a wrong fix would hide what the child said. So
# "night" stays "night" in a game with a knight.
#
# The names of the machines have one form: "N E S" and "C 64" are NES and
# C64.
#
# Copyright (c) 2026 Jeremy Collins
# SPDX-License-Identifier: GPL-3.0-or-later

namespace eval gk::names {
    # Common words of 3 letters or more that a child says to Bit. A word of
    # this list is never changed.
    variable common {
        able about above across add after again air all alone along also always and angry animal another any apple are arm army around ask away
        baby back bad bag ball bar base bat bath bean bear beard bed bee been beep before begin behind bell below best better big bike bird bit bite black blast blob block blood blow blue board boat body bomb bone book boot born boss both bottom bow bowl box boy brave bread break brick bricks bridge bright bring broken brown bug build bump burn bus but button buy buzz
        cake call came can candy cannot cap car card care carry castle cat catch cave chair change chase cheese chest chicken child city claw clean clear climb close cloud clown coat coin coins cold color come cook cool copy corner could count cow crab crash crazy cry cup cut cute
        dad dance danger dark day dead deep deer desk did die different dig dino dirt dish dive does dog dolphin done door dot down dragon draw dream dress drink drive drop drum dry duck during dust
        each eagle ear early earth easy eat edge egg eight elephant else empty end enemy engine enough even ever every everything evil exit eye
        face fairy fall family far farm fast fat fear feather feed feel feet fell fence few field fight fill find fine finger fire first fish five fix flag flame flap flash flat flies floor flower fly follow food foot for forest forget fork found four fox free friend frog from front fruit full fun funny
        game garden gate gave gem gems get ghost giant gift girl give glass glow goal goat goes going gold gone good got grab grandma grandpa grass gray great green grey ground grow guard guess gun guy
        had hair half hammer hand happen happy hard has hat have head hear heart heat heavy heel hello help hen her here hero hey hid hide high hill him his hit hold hole home honey hop horn horse hot house how huge hundred hungry hunt hurry hurt
        ice idea inside into island its
        jail jar jelly job joke juice jump jungle just
        keep key keys kick kid kill kind king kiss kitchen kitten knee knew knife knight knock know
        ladder lady lake lamp land large laser last late laugh lava lazy leaf learn leave left leg less let letter level levels lie life lift light like line lion list listen little live lives lizard long look loop lose lost lot lots loud love low luck lunch
        machine mad made magic main make man many map mask maybe maze mean meat meet melt men metal middle milk mine mirror miss mom monkey monster month moon more morning most mother mouse mouth move much mud music must
        name near neck need nest never new next nice night nine nobody noise none nose not note nothing now number
        ocean off often old once one only open orange other our out outside over own owl
        paint pants paper park part party path pay peace pen people person pet pick picture pie piece pig pink pipe pirate pit place plane planet plant platform play player please pocket point points poison pond pony pool poop pop pot power present press pretty prince princess prize pull pumpkin puppy purple push put puzzle
        queen question quick quiet quit
        rabbit race rain rainbow ran rat reach read ready real really red remove rest ride right ring river road roar robot rock rocket roll roof room rooms root rope rose round row run
        sad safe said salt same sand save saw say scare scary school score sea seat second secret see seed seen sell send seven shadow shake shape shark sharp she sheep shell shield ship shirt shoe shoes shoot shop short should shoulder shout show shut side sign silly silver sing sit six size skate skin skull sky sleep slide slime slow small smart smell smile smoke snail snake sneak snow soap sock soft some something song soon sound sounds soup space spark sparkle speak special speed spell spider spike spikes spin splash spooky spot spring sprite sprites square squid stab stairs stand star stars start stay steal steel step stick still stone stop store storm story straight strange street strong stuff such suit summer sun super sure surprise sweet swim swing switch sword
        table tail take talk tall tank tap teach team tear teeth tell ten than thank that the their them then there these they thick thin thing things think this those three throne through throw thunder ticket tie tiger tile tiles time tiny tired today toe together told tomorrow tongue too took tool top touch towel tower town toy track train trap trash treasure tree trick tricky trip truck true trunk try tube tune turn turtle twelve twenty twice two
        ugly under underwater unicorn until upon upside use
        vampire very village voice
        wait wake walk wall walls want war warm was wash watch water wave way wear weather web week weird well went were wet whale what wheel when where which while white who whole why wide wild will win wind window wing wings winter wish witch with wizard wolf woman wood word work world worm worse would write wrong
        yard year yellow yes yesterday yet you young your
        zebra zero zombie zoo
    }
    variable known {}
}

# The letters of a word by its sounds: the consonants, one letter for
# each sound, with "a" for a vowel at the start.
proc gk::names::sounds {word} {
    set w [string tolower $word]
    regsub {^(kn|gn)} $w n w
    regsub {^wr} $w r w
    regsub -all {gh(?=[^aeiou]|$)} $w "" w
    regsub -all {c(?=[eiy])} $w s w
    set w [string map {ph f sch sk ck k ch C sh S th T qu kw c k q k x ks z s dge j} $w]
    regsub {^[aeiouy]+} $w a w
    set w "[string index $w 0][regsub -all {[aeiouyhw']} [string range $w 1 end] {}]"
    return [regsub -all {(.)\1+} $w {\1}]
}

# The count of letters to change, add, or drop from A to B.
proc gk::names::distance {a b} {
    set row [lseq 0 [string length $b]]
    foreach x [split $a ""] {
        set prev $row
        set row [list [expr {[lindex $prev 0] + 1}]]
        set j 0
        foreach y [split $b ""] {
            incr j
            lappend row [expr {min([lindex $prev $j] + 1, [lindex $row end] + 1, [lindex $prev $j-1] + ($x ne $y))}]
        }
    }
    return [lindex $row end]
}

# The names of the project: each word of the names of its files.
proc gk::names::project {} {
    set out {}
    foreach kind {sprite tiles level sound tune} {
        foreach rel [gk::files::assets $kind] {
            foreach w [regexp -all -inline {[a-z]{4,}} [string tolower [file rootname [file tail $rel]]]] {
                if {$w ni $out} {lappend out $w}
            }
        }
    }
    return $out
}

# The name for the word W of the list NAMES, or W.
proc gk::names::word {w names} {
    variable common
    variable known
    if {![dict size $known]} {foreach c $common {dict set known $c 1}}
    set l [string tolower $w]
    if {[string length $l] < 4 || $l in $names} {return $w}
    foreach form [list $l [string trimright $l s] [regsub {(ing|ed|er|es)$} $l ""]] {
        if {[dict exists $known $form]} {return $w}
    }
    set fits {}
    foreach n $names {
        foreach {form name} [list $l $n [regsub {s$} $l ""] $n] {
            if {$form eq $n || ([sounds $form] eq [sounds $n] && [distance $form $n] <= max(1, [string length $n] / 4))} {
                set end [expr {$form eq $l ? "" : "s"}]
                if {"$n$end" ni $fits} {lappend fits $n$end}
                break
            }
        }
    }
    if {[llength $fits] != 1} {return $w}
    set f [lindex $fits 0]
    if {[string is upper [string index $w 0]]} {set f [string totitle $f]}
    return $f
}

# TEXT with the names that it surely has. NAMES are those of the project.
proc gk::names::fix {text {names ""}} {
    regsub -all -nocase {\mn[ .-]+e[ .-]+s\M} $text NES text
    regsub -all -nocase {\m(c|see|sea)[ -]?(64|sixty[ -]?four)\M} $text C64 text
    if {$names eq ""} {set names [project]}
    if {![llength $names]} {return $text}
    set out ""
    set at 0
    foreach span [regexp -all -inline -indices {[A-Za-z]+(?!['A-Za-z\u2019])} $text] {
        lassign $span a b
        append out [string range $text $at $a-1] [word [string range $text $a $b] $names]
        set at [expr {$b + 1}]
    }
    return $out[string range $text $at end]
}
