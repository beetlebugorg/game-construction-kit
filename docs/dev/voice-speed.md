# The speed and the accuracy of the voice

`./dev voice` measures the voice of Bit from the end of the words of the child to the first word of Bit. The top of `tools/dev/voice.tcl` has the method. This page has the results of 2026-12-21 and 2026-12-22 on an Apple M1 with 8 cores, before and after the change of the listen.

**These voices are not children.** `say` of macOS makes them, in 10 voices, at several rates, with the pitch and the mouth of a smaller speaker. The results compare two versions of gamekit. The voice, the microphone, and the room of a real child can give other numbers.

## The sets

- `tests/voice/requests.txt`: 70 requests. 34 are plain, 17 have a filler, a restart, or a pause of 400 to 1,200 ms, 16 are short commands, and 3 have no words. The rules of the endpoint and of the commands were tuned with this set.
- `tests/voice/held-out.txt`: 28 other requests, written before the last rules and used for no rule. After this measure, "oh" went on the list of the sounds that are no request, because of its one failure.
- With `-noise`, one half of the requests has a hiss and the other half has other voices, 15 dB under the words.

## Results

The builds were ReleaseSafe, both with the ztcl of the pin of ztk. The host was busy with other builds: the load average (1 minute) was 5 to 15. Each time is the median, then the 95th percentile, in ms after the end of the voice. The times leave out the requests that were cut off, so the times before the change leave out its hardest requests.

| `./dev voice` | Before | After |
|---|---|---|
| First live words, after the start of the voice | none | 1,546 / 2,720 |
| Final text | 1,232 / 4,423 | 934 / 1,913 |
| Request sent to the agent | 1,243 / 4,550 | 1,025 / 1,951 |
| First sound of Bit | 2,339 / 5,713 | 1,013 / 1,926 |
| Final text of the 16 short commands | 1,075 / 1,996 | 598 / 1,300 |
| Word accuracy | 56.2% | 91.6% |
| Success | 42 of 70 | 62 of 70 |
| Cut off | 18 of 67 | 1 of 67 |

The load was 8 to 12 in the run before the change and 5 to 8 in the run after it. An earlier run after the change, at a load of 11 to 12 and with two rules less, gave a final text of 1,159 / 2,126 and a first sound of 1,284 / 2,386, with 2 cuts.

| Other runs | Before | After |
|---|---|---|
| `-set held-out`: word accuracy | 57.1% | 97.5% |
| `-set held-out`: success | 16 of 28 | 27 of 28 |
| `-set held-out`: cut off | 10 of 27 | 0 of 27 |
| `-set held-out`: final text | 1,084 / 1,329 | 1,119 / 2,570 |
| `-set held-out`: first sound of Bit | 2,157 / 2,372 | 961 / 2,578 |
| `-noise`: word accuracy | 36.6% | 77.5% |
| `-noise`: success | 26 of 70 | 48 of 70 |
| `-noise`: cut off | 23 of 67 | 2 of 67 |
| `-noise`: final text | 11,800 / 20,967 | 1,155 / 3,410 |
| `-hold`: cut off | not measured | 0 of 67 |

The answer of the agent, with the real program, one run of 3 requests for each version, from the request to the first sound of the answer:

| Request | Before | After |
|---|---|---|
| "What is a sprite?", the first request | 5,126 ms | 1,937 ms |
| "Make the boom sound deeper." | 7,977 ms | 8,017 ms |
| "How do I win the game?" | 5,259 ms | 6,303 ms |

The start of the agent program with the window helps the first request. The time of a request with tools is the time of the tools, and three requests are too few to compare the other two.

## What the measures showed

1. **The language.** With `-language auto` the model took "Um, make the" for Arabic or Japanese. The setting `language` is now `en`.
2. **The cut.** The fixed silence of 400 ms ended 18 of 67 requests in the middle. The words so far now set the silence.
3. **The parts.** A decode of each part between two pauses lost the words at the cuts. A decode of the whole request at each pause does not.
4. **The start of the sound.** 300 ms of silence before the first word made the model add words, such as "I" and "Let's": 84% of the words were right, and 93% with 100 ms.
5. **The voice of Bit.** `say` needs about 1 second to make a sound of one word. The first words are now made before the end of the request.
6. **The microphone** stayed open after the first request. It now closes at the end of each one.
7. **The window.** A block of the microphone costs 0.02 ms on average, and the start of a decode 9 ms for a request of 20 seconds.

## The limits

- One decode of 1 to 3 seconds of sound took 250 to 1,300 ms on the busy host. A decode of live words that runs when the child stops delays the last one. That is most of the time over the silence of the endpoint.
- The model can drop "and" or "um" at a pause ("Make him red and" became "Make him ridden"). The text then looks whole, and the request is cut. A hold of the space bar has no such cut.
- Another person who talks near the microphone adds words. In the noise set, "Oops!" with other voices became "Play the game".
- Bit does not listen while it talks. A press is needed to stop it, because its own voice would reach the microphone: ztcl::audio has no echo cancellation.
- The time from the press to the first sound of a real microphone is not measured here. A child who talks in the same moment as the press can lose the start of the first word.
