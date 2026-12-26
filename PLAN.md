# Teleprompter Recorder: Build Plan

A personal, offline Mac app. You write bullet points, read them from a teleprompter at the notch, record one section at a time, and export numbered video files.

**Status:** Phases 1–8 are built. Added on your request: a light design, a new sidebar with recording controls, cutting, trimming and renaming takes, a save-folder bar on Topics, the app logo, a start delay for moving text, Retake that replaces the take, and simpler screens. The design gallery screen was removed. The core tests and the self-test (simulated camera) pass. Tests with your real camera, microphone, screens and hands are **not done yet**.
**Next:** run the hands-on tests in the README, starting with pause and resume. A phase is only finished when those pass.

---

## 1. Working rules

1. Build one phase at a time. Stop, give you test steps, and wait for your OK.
2. Never delete or replace a recording without your confirmation. **Retake** is the one exception you asked for: pressing it is the confirmation, and the old video goes to the Trash.
3. Add nothing that processes your audio.
4. No cloud, accounts, payments, analytics, AI or paid libraries.
5. Always say what was tested and what was not. A successful build does not prove that recording works.
6. Report progress with feature IDs (A1, H3, K4).
7. If a feature is not possible, explain why and suggest an option before changing it.
8. Original code and design only.
9. Keep the design simple until Phase 8. All styling lives in the theme file from the start.

---

## 2. Your Mac (checked on 28 Nov 2026)

| Item | Result |
|---|---|
| macOS / Xcode / Swift | 26.6.2 / 26.2 / 6.2.3 |
| Built-in screen | 1512 × 982 points. Notch is about 185 × 32 points |
| External screen | HP Z22n G2, 1920 × 1080, no notch. Useful for screen tests |
| Code signing identities | **None yet.** Fixed in Phase 0 |
| Free disk space | **About 21 GB** (the disk is nearly full) |
| XcodeGen / Tuist | Not installed, and not needed |

The notch size changes with display scaling, so the app reads it while running. It is never hard-coded.

Free up some disk space before the 15-minute test. As a rough guess, 1080p video uses 60–150 MB per minute. Phase 2 measures the real number.

---

## 3. How the app is built

### Technology

| Need | Tool |
|---|---|
| Screens | SwiftUI |
| Floating windows, click-through | AppKit `NSPanel` |
| Notch position | `NSScreen.safeAreaInsets`, `auxiliaryTopLeftArea`, `auxiliaryTopRightArea` |
| Camera and mic | AVFoundation (`AVCaptureSession`, `DiscoverySession`) |
| Recording and pause | `AVCaptureMovieFileOutput` |
| Playback | AVKit (`AVPlayerView`) |
| Global shortcuts | Carbon `RegisterEventHotKey` |
| Storage | JSON and Markdown files. No database |
| Tests | Swift Testing (built into Xcode) |
| Outside libraries | None |

### Project settings

- Minimum macOS: 26.0 (this app is only for your Mac).
- Swift 6 language mode.
- App Sandbox **off**. It is a personal app, and choosing any save folder stays simple.
- Hardened Runtime on, with camera and microphone entitlements.
- One bundle ID, chosen in Phase 0 and never changed. Changing it resets camera and mic permissions.
- `Info.plist` keys: `NSCameraUsageDescription`, `NSMicrophoneUsageDescription`, `NSCameraUseContinuityCameraDeviceType`, `NSCameraReactionEffectGesturesEnabledDefault` = false.

### Three layers

```
SwiftUI screens and AppKit windows      what you see
        ↓
App services                            camera, windows, shortcuts, sleep, disk
        ↓
TeleprompterCore (local Swift package)  models, file rules, saving, export. No UI
```

The core has no camera or window code. We can test it in seconds with `swift test`. This protects your recordings, because all file rules live in one tested place.

### Swift words, for a full-stack developer

| Swift | Think of it as |
|---|---|
| SwiftUI `View` | A React component |
| `@State` | `useState` |
| `@Observable` class | A small state store |
| `protocol` | A TypeScript interface |
| Local Swift package | A local workspace package |
| `actor`, `@MainActor` | Rules for which thread may touch data. UI runs on the main actor |
| `Codable` | Built-in typed JSON read and write |
| `Info.plist`, entitlements | The app's manifest and permission list |

---

## 4. Code folder structure

Code lives here, separate from the BitFlow website. Your videos live in `~/Movies/TeleprompterRecorder/`.

```
/Volumes/Code/Github/TeleprompterRecorder/
├── PLAN.md
├── README.md                        how to use and test
├── TeleprompterRecorder.xcodeproj   new files in App/ are picked up automatically
├── App/
│   ├── TeleprompterRecorderApp.swift, AppDelegate.swift
│   ├── AppShell/                    app state, navigation, menus, self-test, simulated camera
│   ├── DesignSystem/                Theme.swift and shared controls
│   ├── Features/                    Home, Editor, Record, Takes, Teleprompter, Settings
│   └── Services/
│       ├── Capture/                 camera, mic, recording engine
│       ├── Recording/               countdown, takes, disk space, keep awake
│       ├── Library/                 open topic, auto-save, export, settings
│       ├── Prompter/                text movement
│       ├── Windows/                 teleprompter and camera panels
│       └── Hotkeys/, Permissions/, System/
└── Packages/TeleprompterCore/       rules with no UI, plus tests
    └── Sources/TeleprompterCore/    Models, Naming, Outline, Storage, Export,
                                     Recording, Prompter, Shortcuts, Layout, Media
```

### Video folder structure

```
TeleprompterRecorder/
  RAG Part 1/
    topic.json
    outline.md
    takes/
      01-hook_take-01.mov
      01-hook_take-02.mov
      02-problem_take-01.mov
    final/
      export-01/
        01-hook.mov
        02-problem.mov
```

---

## 5. Data and file safety rules

The file logic is built and tested in Phase 1. Using the Trash (rule 11) and checking a recovered video (rule 9) are finished in Phases 7 and 5.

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

---

## 6. Features that may not work as written

### Shortcuts (J)

**"Warn if one is already in use" is only partly possible.** macOS lets several apps register the same global shortcut (confirmed in the Xcode 26.2 SDK headers). The app **can** warn about:

- the same shortcut used twice inside this app,
- enabled macOS system shortcuts,
- another app that reserved the shortcut exclusively.

It **cannot** see every other app's shortcuts or menu commands. Option: the warnings above, a short built-in list of common clashes, and a "Test shortcut" button.

**The default shortcuts have conflicts.** `Option+Command+Space` is **taken by macOS on your Mac**. It is normally the Finder search window. macOS reported no system conflict for the others, but a global shortcut can take the keys away from the app in front. These common uses come from general knowledge and were not tested here:

| Default (⌥⌘ +) | Common use it can break |
|---|---|
| R | Xcode run options, Safari reload from origin |
| P | Finder path bar, Xcode preview refresh |
| ↑ / ↓ | VS Code add cursor above or below |
| ← / → | Tab switching in editors and browsers |
| [ / ] | VS Code fold and unfold |
| H | "Hide Others" in most apps |
| L | Downloads in some apps |

**Suggested defaults:** `Control+Option+Command` with the same keys.

| Action | Suggested |
|---|---|
| J1 Start / stop recording | ⌃⌥⌘R |
| J2 Pause / resume recording | ⌃⌥⌘P |
| J3 Play / pause text | ⌃⌥⌘Space |
| J4 Next / previous bullet | ⌃⌥⌘↓ / ↑ |
| J5 Faster / slower | ⌃⌥⌘] / [ |
| J6 Next / previous section | ⌃⌥⌘→ / ← |
| J7 Show / hide teleprompter | ⌃⌥⌘H |
| J8 Lock / unlock click-through | ⌃⌥⌘L |

All of these showed no macOS system conflict on your Mac. Some window managers use ⌃⌥⌘ with arrows, and VoiceOver uses ⌃⌥. The app also turns shortcuts on only while a topic is open, and you can change any of them.

### Video and audio

| Feature | Limit | What we will do |
|---|---|---|
| F5 No audio processing | The app adds none. A Bluetooth mic, a USB mic's own hardware, the macOS input volume or a macOS Mic Mode may still change the sound | Show the active Mic Mode, suggest a wired or built-in mic, and test it |
| F5 Saved sound quality | The default recording may compress audio. This is not a filter, but it is not lossless | In Phase 2, test lossless audio (Linear PCM) in `.mov` and let you choose |
| E, H6 Camera effects | Center Stage, Portrait, Studio Light, background replacement and Reactions can be **saved into the video**. The app cannot switch all of them off | Turn reaction gestures off by default, detect active effects and warn before recording |
| E6 Resolution and frame rate | macOS can replace your chosen format. Some USB cameras use unusual frame rates, and low light can lower the frame rate | Apply only reported values, then check the saved file's real size and frame rate |
| H3, H4 Pause and resume | Supported on macOS. Sound and video sync is not proven until measured | Clap tests in Phase 2. Update the on-screen state only after macOS confirms pause or resume |
| H11 Crash recovery | A saved file can usually play up to the last fragment. The final seconds can be lost. Power loss gives no guarantee | Start with 5-second fragments (10 or more on external drives). Test force quit, also while paused |
| H10 Keep awake | Stops idle sleep. Does not stop sleep from closing the lid or choosing Sleep | Stop and save when the Mac is about to sleep |
| H12 Quit warning | Works for normal quit. Cannot block Force Quit or a crash | H11 covers these |
| E7 Guides | Guides do not fit a circle preview | Show guides on square-cornered and rounded previews only |

### Windows

| Feature | Limit | What we will do |
|---|---|---|
| Screen recorders | The teleprompter may appear in Zoom, OBS and screen recordings. Newer capture methods can ignore "do not share" | Make no hiding promise. Your **camera** file never contains it, because it records only the camera |
| C6 Over full-screen apps | Needs special panel settings and must be tested | Prove it in Phase 2. If it fails, try running as a menu bar style app |
| C3 External camera | macOS does not know where the camera physically sits | You place it once in free mode. The app remembers it |
| C9 + K8 Click-through | While locked, hover controls cannot work | Unlock by shortcut or menu bar icon. Refuse to lock if the unlock shortcut is not working |
| K4 Notch | Nothing is visible behind the notch. A wide panel also covers nearby menu bar items | Keep text and controls below the notch. Keep the default width modest |

---

## 7. Choices I made (change any of them)

| Question | My default |
|---|---|
| What is one "bullet" for D1? | Each non-empty line. In a full script, each paragraph on its own line |
| Pasted text before the first `##`? | It becomes an "Intro" section, so no text is lost |
| Pasting an outline into a topic with sections? | Add to the end |
| Export numbers when a section is skipped (I7)? | Keep each section's position (01, 03), so numbers match the editor |
| Does renaming a topic rename its folder? | Yes, if it is safe and nothing is recording. Never merge folders |
| Changing the main save folder? | New topics go there. Old topics are not moved |
| H8 on the last section? | Just stop |
| J1 with no topic open? | Do nothing and show a short notice |
| Disk space (H9) | Warn below 5 GB, block start below 2 GB, stop safely below 1 GB |
| App name | "Teleprompter Recorder" for now |
| Look | Light only. The teleprompter and floating camera stay dark, because they sit over other apps and next to the notch |
| Saving cuts and trims | **Replaces** the take's video, after you confirm. Same number, name and best mark. The old video goes to the Trash |
| How cuts are written | The video is written again at the same size, codec and data rate. Sound is saved again too (lossless stays lossless). Copying without re-writing left removed frames hidden in the file |
| Retake (H7) | Replaces the current take once the new video is saved. Same number, name and best mark. The old video goes to the Trash. If the recording ends on its own or fails, both are kept |
| Start delay for moving text | 2 seconds, 0 to 10 in **Record → Text**. Only from the top, so carrying on from the middle does not wait |
| Renaming a take | Renames its file too, for example `Calm intro.mov`. The take number stays used. An empty name goes back to "Take 3" and keeps the file name |
| App icon | Logo 1 from Codex. The other two are in `Design/Logo/` |

---

## 8. Phases

| Phase | Name | State |
|---|---|---|
| 0 | Setup and first launch | Built. Apple ID signing is still to do |
| 1 | Core and design system | Built |
| 2 | Risky parts | Built. Pause bug found and fixed. **Needs your re-test** |
| 3 | Topics and sections | Built. Needs a hands-on check |
| 4 | Camera and microphone | Built. **Needs your devices** |
| 5 | Recording | Built. **Needs your camera** |
| 6 | Teleprompter | Built. Needs a hands-on check |
| 7 | Takes, export, shortcuts | Built. Shortcuts need your keyboard |
| 8 | Polish and full test | Polish built. **Real full test not done** |

You asked to build all phases before testing, so the "stop after each phase" rule was skipped this once.

### How to read the marks

- **Auto:** checked by the core tests or the self-test. The self-test runs the real app with a **simulated camera**.
- **You:** built, but only you can check it, because it needs real hardware, your eyes and ears, or clicks.

### What was built

| IDs | What | Auto | You |
|---|---|---|---|
| A1, A2, A6 | Topics with their own folders, rename | Yes | Rename from the screen |
| A3 | Choose the save folder | | Yes |
| A4, A5 | Recent topics, Show in Finder | Pictures | Yes |
| B1 | Add, rename, delete, restore, reorder sections | Yes | Drag to reorder |
| B2–B5 | Text, paste outline, auto-save, states | Yes | Paste and type |
| C1, C4, C6 | Notch mode, back to notch, on top | Window checks | Over a full-screen app |
| C2, C10 | Free mode and remembered place | Yes | Drag with the mouse |
| C3, C11 | Second screen, unplugged screen | Layout tests | Yes |
| C5 | Resize | | Yes |
| C7, C8 | Background, text size, spacing, color | Pictures | Yes |
| C9 | Click-through lock | Yes | Click through it |
| D1–D6 | Still and moving text, start delay | Yes | Reading comfort |
| E1, E2, E6 | Camera, preview, resolution | | Yes |
| E3, E4, K6 | Floating preview, lock together, shapes | Yes | With live video |
| E5, E7 | Mirror preview only, framing guides | Guide math | Yes |
| F1–F5 | Mic, meter, warnings, 5-second test, no processing | Warning logic | Yes |
| G1–G5 | Change, lock, update and remember devices, disconnect | State rules | Yes |
| H1, H2, H7, H8 | Record a section, countdown, retake in place, next section | Yes | Retake with your camera |
| H3–H5 | Start, pause, resume, stop, one file, timer | Simulated | **Yes, first** |
| H6 | No app content in the camera video | | Yes |
| H9, H10 | Disk space, keep awake | Limits | Yes |
| H11 | Fragments and crash recovery | Generated file | Force quit |
| H12 | Ask before quitting | | Yes |
| I1–I8 | Takes, play, best, Trash, export | Yes (self-test Trash is a test folder) | Play, real Trash |
| J1–J8 | Shortcuts, change, test, warnings | macOS accepted all 11 | Press them with an editor in front |
| K1–K9, K11 | Custom design | Pictures of app views | Animations, hover, light backgrounds |
| K10 | Design screenshots | Not used, none were sent | |

### First hands-on test: the pause bug (28 Nov)

You could not continue after pressing Pause. Both videos had stopped growing at the pause and both saved correctly.

- The app waited for one macOS message before it let you continue.
- Pause, resume and stop also depended on `isRecording`. Apple describes it as true only while new samples are being written.
- Saving had no button with a name.

The logs could not show which of the first two blocked you, so both were fixed. The app now tracks the open file itself. It confirms a pause or resume by the macOS message, the paused flag or the recorded length. If nothing confirms it, it says so and keeps the stop button available. The log records which proof was used. **This is not yet proven with your camera.**

---

## 9. Final tests

| # | Test | Simulated | With your hardware |
|---|---|---|---|
| 1 | Topic with 3 sections, 2 takes each | Pass | [ ] |
| 2 | Reorder, then export. Numbers match | Pass | [ ] |
| 3 | Rename a section. Its takes stay | Pass | [ ] |
| 4 | Pause and resume 5 times. Check sync | States pass | [ ] |
| 5 | Record 15 minutes. Check sync | | [ ] |
| 6 | Built-in and external camera and mic | | [ ] |
| 7 | Unplug a device while recording | | [ ] |
| 8 | Move text to a second screen, unplug it | | [ ] |
| 9 | Shortcuts with a code editor in front | | [ ] |
| 10 | Force quit while recording, reopen | Recovery logic passes | [ ] |
| 11 | Deny camera access | | [ ] |
| 12 | No teleprompter text, not mirrored | | [ ] |

---

## 10. Not in Version 1

- **V2:** screen recording with a separate camera file (must exclude the app's own windows, and be tested), joining best takes, cropped 9:16 export, presentation clicker support.
- **V3:** voice-following teleprompter, automatic subtitles, AI bullet points.

---

## 11. What this plan is based on

**Checked on your Mac:** macOS, Xcode and Swift versions, screen and notch sizes, signing identities, free disk space, and the spec's and suggested shortcuts against enabled macOS system shortcuts.

**Checked in the Xcode 26.2 SDK headers:** pause and resume on macOS, movie fragments, mic level reading, notch properties, shortcut registration behavior, camera effect settings and the camera device types.

**Not tested yet:** everything in the "You" column of section 8 and the hardware column of section 9. Apple's online documentation was not used. We check it when an API is unclear.
