# Star Maze: the title. The 6502 subset of Tcl (ztcl::c64).
puts "star maze"
ztcl::board::sid volume 15
ztcl::board::sid adsr 1 0 4 0 3
ztcl::board::sid wave 1 triangle
foreach n {392 494 587 784} {
    ztcl::board::sid freq 1 $n
    ztcl::board::sid gate 1 1
    after 100
    ztcl::board::sid gate 1 0
}
puts "find the star"
