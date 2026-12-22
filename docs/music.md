# Music

The Music tab makes tunes for the C64 (the SID chip) and the NES (the APU chip).

![The Music tab with a happy tune: the notes of the tune are full boxes, and the drums are empty boxes](images/music-light.png)

## Make a tune

Click a big mood button: Happy, Sad, Spooky, Fast, or Calm. gamekit writes a short tune for that mood and opens it. You can also ask Bit: "play a happy song". Bit uses the tool `tune` and plays the tune.

Press Play to hear the tune. A black and white line moves over the grid while it plays. Press Stop to stop it.

## Change the notes

The grid has a column for each step and a row for each note. A C row has its name at the left, such as C4. Four steps make one beat, and the thick lines mark the beats.

- Click a track button to pick a track: Tune, Bass, or Drums (an NES tune also has Harmony).
- Click an empty cell to put a note there. You hear it.
- Drag to the right to make the note longer.
- Click a note to remove it.
- Higher and Lower move the grid by one octave, from C0 to B7.
- Speed sets the beats a minute.

The notes of the track that you picked are full boxes. The notes of the other tracks are empty boxes with dashes. A track plays one note at a time, so a new note removes the notes of its track that it overlaps.

## Put it in the game

The tool `tune` with action `export` (or "put the song in the game") writes two files:

- `build/music-c64.tcl`: for each SID tune, a list of the notes in the variable `tune_NAME`, and two procs, `tune_NAME_setup` and `tune_NAME_play`, for `game.tcl`. Call setup once, then play.
- `build/music-nes.txt`: the timer of each note of each channel. The NES game cannot play it yet, because ztcl has no NES board.

The file format is in [formats.md](formats.md#tunes).
