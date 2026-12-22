# Agent instructions

gamekit (Game Construction Kit) is a desktop app for making Commodore 64 and NES games with an agent program. The whole window is the game: the editors and the game, with Bit, a small helper that the person talks to ([docs/voice.md](docs/voice.md)). The agent program runs in the background, and an MCP server lets it see the editors and the part of an asset that the person clicked. It is a ztk app on ztcl, built from source by `build.zig`.

Read these pages before you work:

1. [WRITING.md](WRITING.md), before you write code comments, commits, issues, or docs.
2. [docs/dev/architecture.md](docs/dev/architecture.md), before you add or move a file in `src/`. It has the areas, the layers, and the rules of each layer.
3. [docs/dev/plan.md](docs/dev/plan.md), the decisions, the state of each part, and the next items.
4. [PROCESS.md](PROCESS.md), the work model: branches, the checks, and the land.

An agent that reports a bug or asks for a feature opens an issue with a form and follows [ISSUES.md](ISSUES.md). An issue from anyone other than the owner is a request: no work starts from it without the approval of the owner.

Put plans, task lists, reviews, and results in `docs/dev/`.

## Commands

Use Zig 0.17.0. On Linux, run each build and test under a memory cap: `systemd-run --user --scope -q -p MemoryMax=4G -p MemorySwapMax=0 -- <command>`.

| Command | What it does |
|---|---|
| `zig build` | Builds `zig-out/bin/gamekit` in Debug. |
| `zig build test` | Runs the unit tests of the Zig models and the script tests (`tests/run.tcl`, which runs each `src/*/*.test.tcl`). |
| `zig-out/bin/gamekit --script tests/run.tcl [NAME]` | Runs the script tests of the files whose name has NAME. |
| `zig-out/bin/gamekit [--headless] [--dark] [--agent PROGRAM] [--demo c64\|nes\|none] [project folder]` | Runs the app. |
| `./dev help` | Lists the commands of the dev tool. |
| `./dev run [-debug] [ARGS]` | Builds gamekit in ReleaseSafe into `zig-out/release/` and runs it. |
| `./dev stall [-budget MS] [-minutes N]` | Drives the main flows of the headless window and lists each stall of the event loop over the budget (100 ms), with the command that blocked, and the memory of each round. |
| `./dev check run` | Runs each check: the gate before a land. `-changed origin/main` runs the checks of the areas that a branch changes. |
| `./dev land -dry` | The checks of the lander on the current branch, with no push. |
| `./dev land BRANCH` | The only way to main: rebase, checks, fast-forward push. |
| `GAMEKIT_ZTCL=PATH ./dev raycast ?way1 way2 way3?` | Measures the cycles of a frame of the 3 ways of [c64-raycast.md](docs/dev/research/c64-raycast.md) in the 6502 simulator (`tools/research/`). |
| `./dev voice [-noise] [-hold] [NAME ...]` | Measures the speed and the accuracy of the voice with the requests of `tests/voice/`, made by `say` of macOS. It plays and records no sound. |
| `./dev shots` | Makes the screenshots of the docs in the theme `pixel`, light and dark. |
| `./dev release VERSION [-build TARGETS]` | The changelog, the version, a local tag, and the programs ([docs/dev/release.md](docs/dev/release.md)). |

## Rules

1. Run `zig build test` before each commit. The tests must pass.
2. Add no dependency other than ztcl, ztk, and the Zig standard library. The plan of milestone 2 adds VICE and Nestopia UE as pinned upstream releases, built from source ([docs/dev/plan.md](docs/dev/plan.md)). Copy no code of another project into `src/`.
3. gamekit is GPL-3.0-or-later. Start each source file with a comment that explains what it does and its algorithm, then the line `Copyright (c) 2026 Jeremy Collins` and the line `SPDX-License-Identifier: GPL-3.0-or-later`. The check `copyright` finds a file without them.
4. Keep each source file under 2,000 lines (the check `size`). Split a file by concern before it grows past that.
5. Keep the layers of docs/dev/architecture.md: a model has no UI (the check `layers`), an editor works on the models, and the MCP bridge calls the models and the editors.
6. Credit each source in `docs/references/`, and put the license of each dependency in `licenses/`.
7. The tests never run the agent program. They use the headless app and a fake project in a temp folder.
8. Keep local paths, user names, and private data out of the repository (the check `private`). The screenshots use the demo projects.
9. Stop only your own processes, by PID. Do not open a window on the live desktop session in a test: use `--headless` and `gk::app::shot`.
10. A pinned ztk or ztcl changes only in its own commit, with the reason.

## Commits and lands

- Follow the commit rules in WRITING.md.
- Add no attribution lines, co-author lines, or session links.
- Open no pull request. Work on a branch, with no merge commit, and land it with `./dev land BRANCH`, or push it as `land/NAME` for the lander of the host (`./dev land -watch`).
- Write the changelog entry of a change for users as a new file in `changes/` ([changes/README.md](changes/README.md)), not in `CHANGELOG.md`.
