# Changes

Each change for users writes its entry of the changelog as a new file in this folder, not in `CHANGELOG.md`. Two branches never change the same file, so their entries never conflict.

- Name the file with a few words, and the issue number first when there is one: `12-sprite-mirror.md` or `sound-plots.md`.
- Write one list item in the form of `CHANGELOG.md`: a bold start, then the change.
- A change with nothing for users has no file.

`./dev release VERSION` copies the entries into a section of `CHANGELOG.md` for the version and moves the files into `changes/VERSION/`.
