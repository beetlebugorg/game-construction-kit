# Issues

An issue is a request, and the owner approves each request before the work starts.

This page is for a person or an AI agent who opens an issue of gamekit to report a bug, give an idea, or ask a question.

## Before you write

- Search the issues first. If your topic is there, add to it.
- Give each issue one topic. Two bugs are two issues.
- Pick the form: **Bug**, **Idea**, or **Question**.
- Follow [WRITING.md](WRITING.md): short sentences, one fact each.
- Paste text as text. A picture is for a fault of a drawing only, and it shows a demo project.
- Leave out private data: names of people, user names, host names, paths of your home folder, tokens, and keys.

## A bug

| Field | What to give |
|---|---|
| Version | The line of `gamekit --version`. |
| System | The OS, its version, and the CPU, such as `macOS 15, arm64`. |
| Steps | The steps from the start of the app, with a demo project (`--demo c64` or `--demo nes`) or the smallest asset file that shows the fault. |
| Expected | What you expect, as text. |
| Got | What you got, as text: the message, and the output of the `log` tool or of the terminal. |
| How often | Each time, or how many runs of how many. |

## An idea

| Field | What to give |
|---|---|
| The problem | Who needs it, and what they do today in its place. |
| The editor | The tab, the asset kind, or the MCP tool that it changes. |
| The target | C64, NES, or both, with the facts of the hardware that the idea needs. |
| Alternatives | What you tried. |

## A question

Say what you read first, then ask the question. The answer can become a change of that page.

## What happens next

1. A new issue has the label **needs-triage**. The coordinator gives it **needs-info**, **ready**, **duplicate**, or **declined**.
2. For an issue that is ready, the coordinator writes the scope and the checks that show the work is done.
3. The owner approves it or not. With the approval, the issue goes into a milestone.
