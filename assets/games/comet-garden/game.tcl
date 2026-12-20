# Comet Garden: the title tune. The 6502 subset of Tcl (ztcl::c64).
puts "comet garden"
ztcl::board::sid volume 15
ztcl::board::sid adsr 1 0 6 0 4
ztcl::board::sid wave 1 pulse
ztcl::board::sid pulse 1 1800
foreach n {262 330 392 523} {
    ztcl::board::sid freq 1 $n
    ztcl::board::sid gate 1 1
    after 120
    ztcl::board::sid gate 1 0
}
puts "press fire"
