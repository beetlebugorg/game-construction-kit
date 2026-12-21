# Sound

The Sound editor is driven by words. Type what you want in "Describe the sound", such as "a coin pickup, bright, with a short ring", and click "Ask Bit". gamekit sends the request to the agent with the name of the file. The agent writes the parameters of the chip, and keeps your words in `description`.

![The Sound editor with a SID laser zap and its plots](images/sound-light.png)

The editor then shows each attribute of the sound:

- the list of parameters: each value, with its range and meaning in the tooltip of its name. The list shows only the parameters that change the sound: the pulse width only with the pulse wave, the cutoff only with a filter, and the noise period only on the noise channel. An empty `pw_end` means no sweep of the pulse width;
- the waveform: one cycle of the oscillator (for noise, the steps of the noise register);
- the envelope over the length of the sound, with the attack, decay, sustain, and release phases of the SID;
- the pitch over time, with the sweep;
- the response of the filter of the SID, from 20 Hz to 20 kHz, or the duty and the sweep of an APU pulse channel;
- the level of the output.

Play renders the sound and plays it. The synthesis and the plots come from the same code (`src/sound/`). The plots show the sound that Play renders.

## Point at it

Click a plot or the name of a parameter. A click on the envelope gives the phase at that time and the parameter that shapes it, such as "envelope plot, release phase at 180 ms, parameter release = 6". Say "make this shorter", and the agent knows which value to change.

## The chips

| Chip | Target | Parameters |
|---|---|---|
| `sid` | C64 | `wave` (triangle, saw, pulse, noise), `freq` and `freq_end` with `sweep_ms`, `pw` and `pw_end`, `attack` `decay` `sustain` `release` (0 to 15), `gate_ms`, `filter` (none, low, band, high), `cutoff` (0 to 2047), `resonance` (0 to 15), `volume`, `vibrato_hz`, `vibrato_cents` |
| `apu` | NES | `channel` (pulse1, pulse2, triangle, noise), `duty` (0 to 3), `freq`, `noise_period` (0 to 15), `noise_short`, `volume`, `constant`, `envelope`, `loop`, `sweep`, `sweep_period`, `sweep_negate`, `sweep_shift`, `length_ms`, `duration_ms` |

The models follow the behavior of the chips from their documentation: the attack, decay, and release times of the SID data sheet, the 24-bit oscillator and the 23-bit noise register, the duty sequences and the timer of the APU, its noise periods, its envelope at 240 Hz and its sweep at 120 Hz. The output is a model of the chip, built from its data sheet. The filter of a real 6581 differs from chip to chip. The repository does not measure it.

When the program has `ztcl::audio`, Play sends the sound to it. Otherwise Play writes `.gamekit/play.wav` and runs the first of `afplay`, `aplay`, or `paplay` that the system has.
