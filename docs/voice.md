# Talking to Bit

gamekit has no terminal. You talk to Bit, the small robot at the bottom left of the window, and Bit talks back. Behind Bit, the agent (Claude Code) changes the game.

1. Click the thing that you want to change: a sprite, a platform, a sound.
2. Hold the space bar, or hold Bit, and say what you want: "Make this longer."
3. Bit says "OK, making it longer!" at once, and changes it. Then Bit says what it did.

A tap of the space bar or of Bit works too: Bit listens until you are done, and a second tap says that you are done. Your words show next to Bit while you talk. You can stop to think: after "um", "and", or "make the...", Bit waits about 2 seconds for the rest.

Press while Bit talks, and Bit stops at once and listens.

## The words that work at once

Bit does these itself, with no wait for the agent:

| Say | It does |
|---|---|
| "Undo", "oops", "put it back" | The same as the **Oops!** button: it puts back the last change. |
| "Stop" | Stops the work of the agent. With no work, it pauses the game. |
| "Be quiet" | Stops Bit's voice. |
| "Play", "play the game", "let's play" | Plays the game. In the Sound tab and the Music tab, the words go to the agent. |
| "Pause the game" | Pauses the game. |
| "Go to the sprites", "show me the levels", "open the music" | Opens the tab. |

The words must be the whole request. "Stop the monster" and "play a happy song" go to the agent.

When Bit hears no words, it says so and does nothing. After the second time it says what helps.

With no microphone, press Return and type a line, then Return again.

## What Bit shows

| Bit | It means |
|---|---|
| A dim light, and a blink now and then | Bit waits. |
| A green light, big eyes, and bars at its sides | Bit listens. |
| A yellow light that blinks, and eyes that look around | Bit works on your request. The game keeps running. |
| A pink light and a mouth that moves | Bit talks. |
| Eyes down | That did not work. Try again with other words. |
| A bar under Bit | Bit downloads its ears (the speech model), at the first launch. |

## The grown-ups' menu

The menu of the grown-ups opens from the small **Grown-ups** button at the bottom right: hold it for 3 seconds (it counts down), or press Ctrl+Shift+G. A shorter press has no effect. The menu has:

- **Settings** (Ctrl+comma, or Command+comma on a Mac): how much Bit explains (Simple, More detail, or Expert), bigger text and buttons, slower speech, captions only (Bit does not talk aloud), and how long a caption stays. You can also ask Bit: "tell me more", "just do it", "talk slower".
- **Voice settings**: the backend that listens and the backend that talks, and the switch for voice services on the internet (off by default).
- **Show or hide What Bit did** (Ctrl+L): the turns of the talk, with the tools that the agent used and the errors.
- **Type instead of talking**, **Download the speech model**, and **Restart the agent program**.
- **Bit's look** and **Bit's voice**: how Bit looks and sounds.
- **C64 ROMs folder**: the folder of the KERNAL, BASIC, and character ROMs. A folder without the three ROMs clears the setting.

The settings go in `settings.tcl` in the data folder of gamekit (on macOS, `~/Library/Application Support/gamekit`). The project does not hold them.

## The backends

Each kind of backend has an order. gamekit uses the first one that works, and a grown-up can choose one in the voice settings. The backends of the internet come last, and only when the switch is on. Each backend is one file of `src/voice/`.

### Listening (speech to text)

| Order | Backend | File | State |
|---|---|---|---|
| 1 | `ztcl::speech`: the speech models of ztcl on the CPU of the computer (Cohere Transcribe 2 nano by default, set by `model`) | `stt_speech.tcl` | Works. The model downloads at the first launch, in the background, into the cache folder of ztcl::speech. After that it needs no network. |
| 2 | The recognizer of the system, on the device (macOS Speech, Windows) | `stt_system.tcl` | Not yet: ztk and ztcl have no binding for it. |
| 3 | A service on the internet | `stt_cloud.tcl` | Not yet. Off by default. |

The microphone is the input of `ztcl::audio listen` (CoreAudio on macOS, ALSA on Linux, WASAPI on Windows). It is on from the press to the end of the words, and the sound stays on the computer. The sound of the game is off while Bit listens.

The model decodes while the child talks: the live words come from it. The language is English (setting `language`: a language of the model, or `auto`, which takes some short words for another language).

#### The end of a request

While the child holds the button, only the release ends the request. A tap has no release, so the silence after the words ends the request. `src/voice/endpoint.tcl` picks the silence from the words so far:

| The words | The silence |
|---|---|
| "undo", "stop", "be quiet" | 300 ms |
| Another command, such as "go to the sprites" | 450 ms |
| "Play", which can go on as "play a happy song" | 750 ms |
| A request that starts with a verb or a question, such as "make this longer" | 700 ms |
| Another sentence, such as "I want a ghost", or one or two other words | 1,300 ms |
| "Um", "and", "with", "make the", "make the platform": the sentence is not done | 1,900 ms |

A new word in the silence goes on with the same request. A listen with no words ends after 7 seconds, and each listen ends after 25 seconds.

A steady noise in the room does not hold the request open: gamekit measures the level of the room, and gives the model silence in the pauses. Another person who talks near the microphone can still hold it open or add words.

#### Names

`src/voice/names.tcl` puts a name of the project in place of a word that sounds the same, such as "zorp" for "sorp". It changes a word only when the word is no common English word and only one name fits.

### Talking (text to speech)

| Order | Backend | File | State |
|---|---|---|---|
| 1 | A local voice model of ztcl | `tts_ours.tcl` | Not yet: ztcl has no voice model. The order goes on to the next backend. |
| 2 | The voices of the system: `say` on macOS, PowerShell with System.Speech (SAPI) on Windows, `espeak-ng` on Linux when it is installed | `tts_system.tcl` | Works on macOS. gamekit runs the program of the system; it links no library. The program needs about a second for each text, so gamekit makes the first words of the answer while the child still talks, and keeps the words that Bit says often in memory. |
| 3 | A service on the internet | `tts_cloud.tcl` | Not yet. Off by default. |

### Bit's own voice

The voice of Bit is a base voice of a backend above, with its pitch, speed, and character. The child changes it by talking to Bit ("Bit, talk like a robot"), and a grown-up can fine-tune it in the voice editor. The mouth of Bit moves with each voice. [docs/avatars.md](avatars.md) has the format, the lip sync, and the tools.

### The interface of a backend

```tcl
namespace eval gk::voice::stt::NAME {}
proc gk::voice::stt::NAME::available {}   ;# "" when it works now, else a short reason
proc gk::voice::stt::NAME::start {cmd}    ;# cmd gets: partial TEXT, final TEXT, or error MSG
proc gk::voice::stt::NAME::stop {}        ;# ends the utterance; its final text comes from the event loop
proc gk::voice::stt::NAME::keep {on}      ;# optional: with 1, only stop ends the utterance (a hold)

namespace eval gk::voice::tts::NAME {}
proc gk::voice::tts::NAME::available {}
proc gk::voice::tts::NAME::say {text cmd} ;# speaks, then runs cmd; a second text waits in a queue
proc gk::voice::tts::NAME::stop {}        ;# stops and empties the queue
proc gk::voice::tts::NAME::prepare {text} ;# optional: makes the sound for a say that comes soon
proc gk::voice::tts::NAME::warm {}        ;# optional: makes the sounds of the words that Bit says often
```

The state of a backend is the state of Bit: `gk::talk` sets it from the calls and the results.

## Speed

`./dev voice` measures each step with made-up voices ([voice-speed.md](dev/voice-speed.md)).

## The agent

The agent is `claude -p` with JSON lines in and out (`--input-format stream-json --output-format stream-json`), one long session for each project: the id of the session is in `.gamekit/session`, and the next launch resumes it. Each request has a state line, what you clicked last, and your words ([prompting.md](dev/prompting.md)). The agent may read and edit the files of the project and use the MCP tools of gamekit; it runs no shell command. Its answers are one or two short spoken sentences, in plain words or, when you ask for it, with the numbers of the hardware. A request runs in the background: the window and the game never wait for it. The program starts with the window, so the first request does not wait for its start. Bit says the first sentence of the answer when it is whole, while the agent writes the rest. `--agent PROGRAM` names another program, and `--agent -` none.
