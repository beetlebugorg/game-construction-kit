# Development process

This page is the work model of gamekit. The owner sets the goals and makes the decisions. AI sessions do the work: one coordinator, and a worker when a platform needs its own machine.

There are no pull requests. A change is a branch, and a land puts it on `main`: `./dev land BRANCH`, or a push of the branch as `land/NAME` for the lander of the host.

## Roles

| Role | Does |
|---|---|
| Owner | Gives the goals and the order of the work. Decides each change of the design, the license, the public text, and the pictures. Approves each release. |
| Coordinator | Plans the work, owns the issues, reviews and tests each branch, lands it, and makes the releases. |
| Worker | Does one item at a time on a branch, tests it on its platform, and pushes it as `land/NAME`. |

## The loop

1. Each item starts from `origin/main` on a branch of its own, in a worktree of its own.
2. The worker writes the change, its tests, its docs, and its entry in `changes/`.
3. `zig build test`, then `./dev land -dry`. Both must pass.
4. The worker pushes the branch as `land/NAME`, or the coordinator runs `./dev land BRANCH`.
5. The lander rebases the branch on `origin/main`, runs the checks of the areas that it changes (`./dev check run -changed origin/main`), and pushes to `main` with a fast-forward. A failed land keeps the branch and writes the faults.

## The checks

The checks are the rows of `tools/dev/check.tcl`. `./dev check list` gives them:

| Check | What it finds |
|---|---|
| `copyright` | A source file with no copyright line or no SPDX line. |
| `size` | A source file of more than 2,000 lines. |
| `layers` | A model that calls Tk, or a Zig model that imports ztk. |
| `private` | A local path, a session link, or an attribution line in a tracked file. |
| `writing` | An em dash in a page of the docs. |
| `changes` | A branch that changes `src/` with no file in `changes/`. |
| `test` | A failure of `zig build test`. |

## Research

A task in an area new to the project starts with a page in `docs/dev/research/AREA.md`: the sources with their licenses, the rules that the code keeps, and the tests that measure the parts that no document covers. Each comment that keeps a rule cites its source.

The code of gamekit is GPL-3.0-or-later. The emulators of milestone 2 (VICE and Nestopia UE) come in as pinned upstream releases, built from source, and stay outside `src/`. Code of another project is never copied into `src/`.

## Pictures

A change of the UI comes with new screenshots (`./dev shots`). The screenshots use the demo projects and show no real name, user name, or path. The owner sees each picture before it goes into the README.

## Releases

`./dev release VERSION` makes the release commit and a local tag, and `-build` makes the programs ([docs/dev/release.md](docs/dev/release.md)). The owner decides when a tag is pushed and where the programs go.
