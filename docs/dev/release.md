# Releases

A release is a version, a section of `CHANGELOG.md`, a tag, and a program for each target. The owner decides when a release comes out and where its programs go.

## Steps

1. On a clean `main`, run `./dev check run`. Each check must pass.
2. Run `./dev release VERSION`. It:
   - copies the entries of `changes/` into a section of `CHANGELOG.md` for VERSION, and moves their files to `changes/VERSION/`;
   - writes VERSION into `build.zig.zon` and `src/main.zig`;
   - makes the commit `Release VERSION` and the annotated tag `vVERSION`, both local.
3. Build the programs: `./dev release VERSION -build all`, or a list such as `-build aarch64-macos,x86_64-linux`. The command makes `dist/VERSION/`, with a folder and an archive for each target, and `SHA256SUMS`. Each archive has the program, `README.md`, `LICENSE`, `licenses/`, and `NOTES.md` (the section of the changelog).
4. Test the program of each platform on that platform: the window, the terminal pane, each tab with a demo project, and the MCP tools with an agent program.
5. With the approval of the owner: push the commit and the tag, and upload the archives to the release of the tag.

## The targets

| Target | Zig target | Backends of ztk |
|---|---|---|
| `aarch64-macos`, `x86_64-macos` | `*-macos` | AppKit and headless, when the build runs on a Mac. Off a Mac, headless only. |
| `x86_64-linux`, `aarch64-linux` | `*-linux-musl` | direct (DRM and KMS) and headless, static. A Wayland build needs a build on Linux with `-Dbackends=wayland,direct,headless`. |
| `x86_64-windows`, `aarch64-windows` | `*-windows-gnu` | The backends of ztk for Windows. |

## The license of a program

gamekit is GPL-3.0-or-later. Each archive has the license and the notices of the code in the program. The source of a release is the tag. From milestone 2, a program has VICE and Nestopia UE in it, and the archive gives the URL and the hash of their sources, from `build.zig.zon`.
