# Writing

These rules apply to commit messages, PR bodies, code comments, and docs.

Say what changed and why. Leave out summaries of the work, reflection on it, and statements of its significance.

## Write for a reader who was not there

A title, a message, an issue, or a page must make sense to a person who has not seen the work. This comes before every other rule here. When a short sentence is not clear, write a longer one.

- **A title says what was wrong or what is new, and where.** A person who reads only the title knows what changed.
- **Name a thing as a user knows it.** The name of a function or of a test goes in the body.
- **Do not hide the subject behind a small verb.** Titles that start with Give, Take, Put, Keep, or Let often say nothing. Fix, Add, Remove, Show, and Speed up say more.
- **Before you publish, read the title alone.** If it is a riddle, write it again.

| Not clear | Clear |
|---|---|
| Take a buoy for the Lab test of a changed picture | Fix a Lab test that no longer saw the picture change |
| Give the handle of a gone widget to the next one | Reuse the handles of deleted widgets, so that long runs do not stop |
| Show the press of a tap between two steps | Fix quick taps that a game missed |

## Avoid these constructions

- Reversals: "Pinned, not changed." State the thing and drop the contrast.
- Dramatic negatives: "And ran nothing."
- Aphorisms and figures of speech.
- Fragments for emphasis. Write the full sentence.
- Personified subjects: "The fix buys us."
- Filler verbs: carries, takes, brings, lands, sits. Use has, is, or goes in.
- Editorial asides: "Worth noting."
- Lists of three built for rhythm.
- Human verbs for code. Code does not know, say, want, decide, or refuse. Name the mechanism.

## Voice

Use US English. Use present tense for what the code does and past tense for what it did. Keep sentences short and active, with one idea in each. Do not use em dashes. Do not join two clauses with a semicolon for effect.

## Names

Use one name for one thing. gamekit uses the names of ztk and these names:

| Name | Meaning |
|---|---|
| gamekit | The program, and this repository. "Game Construction Kit" is the title of the window. |
| project | One game: a folder with `project.gk` and its asset files. |
| target | The machine of a game: `c64` or `nes`. |
| asset | One file of a project: a sprite, a tile set, a level, or a sound. |
| editor | The tab of one kind of asset: Sprites, Levels, Sound, or Game. |
| frame | One picture of a sprite. A tile of a tile set is a frame too. |
| index | A color index of a pixel, 0 to 3. The palette of the asset gives its color. |
| selection | The part of an asset that the person clicked last. |
| model | The code of a kind of asset with no UI: its format, its checks, and its queries. |
| bridge | The socket of the window that the MCP server calls. |
| the agent program | The program in the terminal pane. The default is `claude`. |
| widget | One node of the widget tree of ztk. Tk calls it a window. |

Name the agent program only where the code or the docs run it or install it. Do not name an AI model in the repository.

## Terms

The limit of CPU work of ztcl is the compute limit, and it counts compute units. Use these two terms. Do not call the limit a step limit or fuel.

## Commit messages

Keep the subject under 72 characters. Wrap the body at 72. Give what changed and the one fact a reviewer needs. Add no attribution trailers or session links, and no references to ignored paths.

## PR bodies

Do not hard wrap. Put one paragraph on each line.

## Before you publish

Search for these strings. Justify or remove each hit: the em dash (U+2014), `, not `, `nothing`, `would`, `carries`, `takes`, `worth`, `which is`.

## Scope

Do what the task asks. Ask before you fix an adjacent problem.

## Claims

Write only facts that you checked. If you cannot check a fact, say so in the sentence. Give each number with the command that measured it. A number of five or more digits, and a round number such as 1,000, uses commas between groups of three digits (37,413), never spaces.
