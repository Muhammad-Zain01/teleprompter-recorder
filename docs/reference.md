# Reference

The exact rules behind the app: feature IDs, how files are kept safe, and how it behaves in special cases. The goal is in [SPEC.md](SPEC.md), and how we work is in [PROCESS.md](PROCESS.md).

## Feature IDs

Comments, tests and commits use these IDs.

| IDs | Feature |
|---|---|
| A1, A2, A6 | Topics with their own folders, renaming a topic |
| A3 | Choosing the save folder |
| A4, A5 | Recent topics, Show in Finder |
| B1 | Add, rename, delete, restore and reorder sections |
| B2–B5 | Script text, pasted outlines, auto-save, section states |
| C1, C4, C6 | Teleprompter at the notch, back to the notch, on top of other apps |
| C2, C10 | Free position, and remembering it |
| C3, C11 | Second screen, unplugged screen |
| C5 | Resizing the teleprompter |
| C7, C8 | Background, text size, spacing and color |
| C9 | Clicks pass through the teleprompter |
| D1–D6 | Still and moving text, speed, start delay. Pausing the recording leaves the text moving (D6) |
| E1, E2, E6 | Camera, preview, resolution and frame rate |
| E3, E4 | Floating camera preview, moving it with the teleprompter |
| E5, E7 | Mirroring only the preview, framing guides |
| F1–F5 | Microphone, sound meter, warnings, 5-second test, no sound processing |
| G1–G5 | Changing, locking and remembering devices, and losing one while recording |
| H1, H2, H7, H8 | Recording a section, countdown, retake, next section |
| H3–H5 | Start, pause, resume and stop into one file, timer |
| H6 | Nothing from the app appears in the camera video |
| H9, H10 | Disk space limits, keeping the Mac awake |
| H11, H12 | Recovery after a crash, asking before quitting |
| I1–I8 | Takes, playing, best take, Trash, export |
| J1–J8 | Global shortcuts, changing and testing them, warnings |
| K1–K11 | The app's own look, shapes and animations |

## File safety rules

These live in `Packages/TeleprompterCore` and are covered by its tests.

**`topic.json` holds:**

- `schemaVersion`, topic ID, name, dates, next export number.
- **Sections** in order: hidden ID, title, text, best take ID, next take number, deleted flag.
- **Takes:** ID, section ID, take number, file name, title and position at recording time, date, length, status (`recording`, `complete`, `recovered`, `failed`), a missing-file flag, camera, mic, resolution, frame rate.

**Rules:**

1. Takes link to a section by hidden ID, never by name or number.
2. A take number is saved as used **before** recording starts. It is never reused, even after a failed or deleted take. A retake records under a temporary number first. When it replaces the old take, that number is given back.
3. Never overwrite a file. If a name exists, add a suffix. This can happen when two sections share a name and position: `01-hook_take-01-2.mov`.
4. Names are compared without case. Mac disks usually treat `RAG` and `rag` as the same folder.
5. A second topic with the same name gets the folder `RAG Part 1 2`.
6. Safe names: remove `/`, `:` and control characters, no leading dot, limit the length, keep non-English letters, and use `section` if nothing is left.
7. Save `topic.json` in one atomic step and keep one backup. If it cannot be read, show an error and never write over it.
8. When a topic opens, compare it with the disk. Unknown videos are listed as found files, not linked to a section by guessing. Missing files are flagged. Nothing is deleted.
9. A take still marked `recording` when the app opens means a crash. Check the file and mark it `recovered` or `failed`. Keep the file either way.
10. Deleting a section only hides it. Its takes stay on disk and under "Deleted sections", where you can restore it.
11. Deleting a take asks first, then uses the Trash. If the drive has no Trash, show an error and keep the file.
12. Export copies into a temporary folder, then renames it to `export-NN`. A half-finished export never looks complete. Export numbers are never reused.
13. `outline.md` is a readable copy only. The app rewrites it, so edits made in other editors are lost.

## How it behaves

| Case | What happens |
|---|---|
| What counts as one bullet | Each line that isn't empty |
| Pasted text before the first `##` | It becomes an "Intro" section, so no text is lost |
| Pasting an outline into a topic with sections | Added to the end |
| Exporting when a section has no best take (I7) | The others keep their position (01, 03), so numbers match the Editor |
| Renaming a topic | Renames its folder too, if that is safe and nothing is recording. Folders are never merged |
| Changing the save folder | New topics go there. Old topics are not moved |
| **Next** on the last section (H8) | Just stops |
| The record shortcut with no topic open (J1) | Shows a short notice |
| Low disk space (H9) | Warns below 5 GB, won't start below 2 GB, stops safely below 1 GB |
| Retake (H7) | Replaces the current take once the new video is saved. If the recording ends on its own or fails, both are kept |
| Start delay | 2 seconds by default. Only from the top of the text |
| Saving cuts and trims | Replaces the take's video after you confirm. The video is written again at the same size, codec and data rate, because copying without re-writing left removed frames hidden in the file |
| Renaming a take | Renames its file too. An empty name goes back to "Take 3" and keeps the file name |
| Light and dark | The app is light only. The teleprompter and floating camera stay dark, because they sit over other apps |

## Known limits

- **Shortcuts:** macOS lets several apps use the same global shortcut, so the app can't warn about every clash. It checks its own shortcuts, macOS shortcuts, and any that another app has reserved.
- **Sound:** the app adds no processing, but a Bluetooth microphone, the microphone's own hardware or a macOS Mic Mode can still change the sound.
- **Camera effects:** Center Stage, Portrait, Studio Light, backgrounds and Reactions can be saved into the video. The app turns reaction gestures off by default and warns about active effects.
- **Resolution and frame rate:** macOS can replace the format you picked, and low light can lower the frame rate. The app shows what the saved file really has.
- **Crash recovery:** a recovered file can miss its last few seconds.
- **Keep awake:** it can't stop the Mac from sleeping when you close the lid. The app stops and saves first.
- **Screen sharing:** Zoom, OBS and screen recordings may show the teleprompter. Your camera video never does.
- **Click-through:** while it is on, the panel's own buttons can't be used. Turn it off with the shortcut or the menu bar icon.
