# Process

How we work on this project. **Read this before changing anything, and follow it before every commit and every review.** It applies to people and to AI assistants.

What we are building and why is in [SPEC.md](SPEC.md).

## Every time

1. **Before you start:** check that the change fits [SPEC.md](SPEC.md), and look for code that already does it.
2. **While you work:** make one change at a time, and follow the standards below.
3. **Before you commit or review:** run this and fix everything it reports.

   ```bash
   sh scripts/check.sh
   ```

   It takes about a minute. It checks the code rules, runs the core tests, builds with no warnings allowed, and runs the whole app with a simulated camera. `sh scripts/check.sh rules` runs only the quick code rules.
4. **If a screen changed:** look at its pictures in `build/check/results/pictures`, including the small window.
5. **Go through the [review list](#review-list).** Then commit.

A check that fails is never skipped, weakened or deleted to get a commit through.

## Code standards

**Layers.** Each one may only use the ones below it.

```text
App/Features     screens. They show state and call services, with no file or camera work
App/Services     camera, recording, topics, windows, shortcuts
TeleprompterCore rules, file safety and saving. No UI, tested on its own
```

- **Rules go in the core.** If it can be decided without a screen or a camera, it belongs in `Packages/TeleprompterCore`, with a test.
- **All styling is in `Theme.swift`.** No color, font or size is written directly in a screen.
- **Keep it small.** One job for each type and function. Split a file before it reaches about 500 lines.
- **Clear names over comments.** Comments are short, in plain English, and say *why*. Add the feature ID when there is one (`H7`, `D2`).
- **Match the code around you:** Swift 6, `@Observable`, `async`/`await`, main thread by default.
- **No outside libraries.**
- **Buttons with only an icon** need a tooltip and a label for VoiceOver.

## DRY: say it once

Before writing something new, look here first:

| You need | Use |
|---|---|
| A color, font, size or animation | `App/DesignSystem/Theme.swift` |
| A button, picker, slider, card or empty state | `App/DesignSystem/Components/` |
| File names and safe folders | `Naming/FileNaming` in the core |
| Saving, replacing or trashing takes | `Storage/TopicStore` in the core |
| Recording state and its wording | `RecordingStatus` |
| Teleprompter controls | `PrompterControls` (shared by Record and Settings) |

- The same logic in two places becomes one function. Two things that only *look* alike may stay apart.
- A rule or number has one home. Everything else reads it from there.
- This covers the documents too: link to a fact, don't copy it.
- Delete code that nothing uses. Git remembers it.

## Errors that must never be there

**Losing someone's work**
- Deleting or replacing a video without being asked, or skipping the Trash. Only the app's own temporary files may be removed directly.
- Trashing the old video before the new one is safely saved.
- Writing over a file that already exists, or over a `topic.json` that couldn't be read.

**Hiding a problem**
- Ignoring an error from saving, moving, exporting or recording. Tell the user what happened and what was kept. `try?` is only for waiting, cleaning up temporary files, and details we can do without.
- Showing "Recording", "Paused" or "Saved" before macOS confirms it.
- Letting one missing macOS message block the buttons. There must always be a way to stop and save.

**Crashing or freezing**
- `try!`, `as!`, forced unwrapping (`!`) of something that can be missing, or `fatalError`.
- Slow work on the main thread.

**Breaking a promise**
- Any network code, tracking or audio processing.
- Changing the bundle ID. It resets everyone's permissions.
- Settings or topics from an older version that no longer open. New values need a default.

**Leaving a mess**
- Compiler warnings, `print`, `TODO`, or code that is commented out.
- Passwords, keys, personal paths, videos or installers in Git.

## Tests

- **New rule in the core:** add a test for the normal case, the edge cases and the failure.
- **New behavior in the app:** add a check to `App/AppShell/SelfTest.swift`, and a picture if there is a new screen or state.
- **Bug:** first write a test that fails because of it, then fix it.
- **Camera, microphone, screens or shortcuts:** the simulated camera proves nothing about real hardware. Also do the steps in [testing.md](testing.md).
- **Always say what was tested and what was not.** A build that works doesn't prove that recording works.

## Review list

- [ ] `sh scripts/check.sh` passes.
- [ ] The change does one thing, and it fits [SPEC.md](SPEC.md).
- [ ] No recording can be lost, also when it fails halfway.
- [ ] Every error reaches the user in plain words.
- [ ] Nothing is written twice, and nothing unused is left behind.
- [ ] New behavior has a test or a self-test check.
- [ ] Changed screens were looked at, also in the small window.
- [ ] The README and the files in `docs/` are still true.
- [ ] What was not tested is written down.

## Commits

- **Never credit Claude or any other AI tool.** No `Co-Authored-By: Claude`, and no "Generated with Claude Code", in commits, pull requests or release notes. The author is the person who owns the change. The check script looks for this.
- One change for each commit. The first line says what it does, in under 70 characters: `Add a start delay to moving text`.
- If the reason isn't obvious, explain it below that line.
- Commit or push only when the owner of the project asks.
- Never force-push `main` unless the owner asks for it.

## When something isn't possible

Say so, explain why, and suggest another way before changing the plan. Use the feature IDs from [reference.md](reference.md) when you report progress.
