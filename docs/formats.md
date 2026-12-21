# File formats

Each asset is a Tcl dict in a text file: a key, a space, and a value on each line, with braces around a value that has spaces. Lines that start with `#` are comments. The editors write the keys in a fixed order, with one row of pixels or tiles on each line, so a diff of git shows each change.

## project.gk

```tcl
name {Comet Garden}
target c64
main game.tcl
```

`target` is `c64` or `nes`. `main` is the game script.

## Sprite: sprites/NAME.sprite

```tcl
format c64multi
colors {bg 0 mc1 11 sprite 10 mc2 7}
fps 6
frames {
    {
        000000000000
        300000000003
        ...
    }
}
```

| Key | Value |
|---|---|
| `format` | `c64multi` (12 x 21), `c64hires` (24 x 21), or `nes` (W x H, each a multiple of 8). |
| `colors` | C64: `bg`, `mc1`, `sprite`, and `mc2`, each a color from 0 to 15. Hires uses `bg` and `sprite`. |
| `palette` | NES: four color numbers from `0x00` to `0x3f`. Index 0 is transparent. |
| `fps` | The frames per second of the animation. |
| `frames` | A list of frames. A frame is a list of rows. A row has one character for each pixel: `0` to `3` (or `.` for 0). |

In `c64multi`, the index of a pixel is the pair of bits of the VIC-II: 1 is mc1 ($D025), 2 is the sprite color ($D027 and up), and 3 is mc2 ($D026).

## Tile set: tilesets/NAME.tiles

```tcl
target c64
palette {6 5 9 13}
tiles {
    {key G name grass solid 1 rows {
        33333333
        ...
    }}
}
```

| Key | Value |
|---|---|
| `target` | `c64` or `nes`. |
| `palette` | The four colors of the indexes: C64 colors 0 to 15, or NES numbers. |
| `tiles` | A list of tiles. Each tile has `key` (one character other than `.`, used in the rows of a level), `name`, `solid` (0 or 1), and `rows` (8 rows of 8 indexes). |
| `mode` | `chars` for a C64 character set: each tile has 8 rows of 4 indexes (the pixels are 2 wide), `palette` has 3 colors (bg $D021, mc1 $D022, mc2 $D023), and each tile has `color`, 0 to 7, the color RAM for index 3. At most 256 characters. |

## Level: levels/NAME.level

```tcl
name {Garden 1}
kind side
tileset garden
width 48
height 14
layers {
    back {
        ................................................
        ...
    }
    ground {
        ...
    }
}
objects {
    {id 1 kind spawn x 1 y 10}
    {id 3 kind platform x 18 y 8 w 3 h 1 props {moves up-down range 3 speed 1}}
}
```

| Key | Value |
|---|---|
| `kind` | `side`, `topdown`, or `firstperson`. A `firstperson` level has one layer, `walls`, and its `spawn` has `dir` in its props ([levels.md](levels.md)). |
| `tileset` | The name of a file in `tilesets/`, with no extension. |
| `palettes` | NES only: the 4 color sets of the background, each 4 colors $00 to $3F, with the same color 0. With none, the first set is the palette of the tile set, and the other three are fixed defaults. |
| `attrs` | NES only: the color set (0 to 3) of each square of 2 x 2 tiles: a row of characters for each 2 rows of tiles. |
| `width`, `height` | The size of the map in tiles. |
| `room` | `topdown`: `{w 16 h 11}`, the size of one room. The map is a whole number of rooms. |
| `layers` | The name of each layer and its rows, from the back to the front. A row has one tile key for each cell, and `.` is no tile. |
| `objects` | A list of dicts. Each has `id`, `kind`, `x`, and `y` in tiles, and can have `w`, `h`, `type`, and `props`. The kinds of the editor are `spawn`, `enemy`, `coin`, `item`, `platform`, `door`, and `trigger`. Another word is fine. The settings of an enemy (`speed`, `moves`, `range`), a coin (`points`), a door (`to`, `locked`), and a platform (`moves`, `speed`, `range`) are keys of `props` ([levels.md](levels.md)). A `type` that names a sprite file shows that sprite. |
| `links` | `topdown`: a list of `{from {RX RY} side east to {RX RY}}`, the exits of the rooms. |

## Sound: sounds/NAME.sound

```tcl
chip sid
name Jump
description {a short springy jump, rising}
wave pulse
freq 300
freq_end 900
sweep_ms 120
attack 0
decay 7
sustain 0
release 4
gate_ms 90
```

`chip` is `sid` or `apu`. `name`, `description`, and `notes` are text. The other keys are the parameters of the chip ([Sound](sound.md)). A key that the chip does not have is an error, and a missing key has its default.

## Tunes

A tune is `music/NAME.tune` ([Music](music.md)):

```tcl
chip sid
name {Happy song}
description {a happy song}
bpm 140
steps 32
tracks {
    {
        name Tune
        sound {wave pulse pw 1024 attack 0 decay 6 sustain 9 release 4}
        notes {
            0 C5 2  2 E5 2  4 G5 2
        }
    }
}
```

`bpm` is the speed in beats a minute, 40 to 300, and a beat is 4 steps. `steps` is the length, 1 to 256. A SID tune has at most 3 tracks, and an APU tune at most 4: the `channel` of the sound of each track (pulse1, pulse2, triangle, noise). `sound` has the parameters of a sound of the chip, with no `freq`: the note gives it. `notes` is a list of STEP NOTE LENGTH. A note is a letter A to G, maybe `#`, and an octave 0 to 7: A4 is 440 Hz. A track plays one note at a time.
