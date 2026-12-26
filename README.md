<div align="center">

<img src="docs/images/logo.png" width="112" alt="Teleprompter Recorder logo">

# Teleprompter Recorder

**Read your script right next to the camera. Record one section at a time.**

A free, open-source and offline teleprompter and video recorder for Mac.

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-1f1f1f?style=flat-square&logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-f05138?style=flat-square&logo=swift&logoColor=white)
![Works offline](https://img.shields.io/badge/works-offline-3d8b5f?style=flat-square)
![No outside libraries](https://img.shields.io/badge/outside_libraries-none-e9a845?style=flat-square)
[![MIT license](https://img.shields.io/badge/license-MIT-4a6fa5?style=flat-square)](LICENSE)

[Demo](#see-it-work) · [Features](#features) · [Install](#install) · [Your first video](#your-first-video) · [Shortcuts](#shortcuts) · [Development](#development)

<br>

<img src="docs/images/hero.jpg" alt="The teleprompter at the top of the screen, above the Record screen with its takes">

<sub>All pictures and the demo show the real app, with its mascot in place of a camera picture.</sub>

</div>

## Why

Reading notes next to your screen makes your eyes wander, and one mistake can ruin a long recording. This app puts your words beside the camera and splits the video into short sections. Record each one until you like it, then export the best takes as numbered files, ready for your video editor.

## See it work

<div align="center">
<img src="docs/images/demo.gif" width="860" alt="A 28 second demo: an outline, a countdown, the teleprompter waiting and then moving, a retake, and starring the best take">
</div>

## Features

<table>
<tr>
<td width="50%" valign="top">
<img src="docs/images/teleprompter.jpg" alt="The teleprompter with its controls showing">
<h3>A teleprompter at the notch</h3>
Your script sits just under the camera, so you look at your viewers. Use still bullets or moving text, or drag the panel anywhere, on any screen. It never appears in your camera video.
</td>
<td width="50%" valign="top">
<img src="docs/images/start-delay.jpg" alt="The movement settings, with a 2 second wait before moving">
<h3>Time to read the first line</h3>
Moving text waits before it starts, so the first line doesn't slip away. Set the wait from 0 to 10 seconds, and change the speed while you read.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<img src="docs/images/retake.jpg" alt="The recording controls after a retake">
<h3>One-press retakes</h3>
Made a mistake? Press <b>Retake</b>. The new video replaces the old one, which goes to the Trash. Pause and resume as often as you like and still get one file.
</td>
<td width="50%" valign="top">
<img src="docs/images/editor.jpg" alt="The Editor with sections, script and takes">
<h3>Best takes, numbered for you</h3>
Star the best take of each section and press <b>Export best takes</b>. You get <code>01-opening.mov</code>, <code>02-problem.mov</code> and so on, in your script's order.
</td>
</tr>
</table>

**Also included**

- **Cut and trim:** remove mistakes from the middle or the ends of a take.
- **Floating camera preview:** rounded, square or circle, over any app.
- **Global shortcuts:** control everything while another app is in front.
- **Honest sound:** the app adds no filters, noise removal or volume changes. Lossless audio is available.
- **Safety nets:** low disk space warnings, a question before quitting, and recovery of a recording after a crash.
- **Private:** no account, no tracking and no internet connection. Everything stays in a folder you choose.

## Install

You need **macOS 26** or later and **Xcode 26.2** or later. There is no ready-made download yet, so you build it once:

```bash
git clone https://github.com/Muhammad-Zain01/teleprompter-recorder.git
cd teleprompter-recorder
sh scripts/make-dmg.sh
open dist/TeleprompterRecorder-0.1.dmg
```

Drag **Teleprompter Recorder** onto **Applications**, open it, and allow the camera and microphone.

<details>
<summary><b>Updating, and using it on another Mac</b></summary>

<br>

**To update:** quit the app, run `git pull` and the script again, and drag the new copy over the old one. Your topics, videos and settings are stored outside the app, so they stay. macOS may ask for camera and microphone access again. [Signing with a free Apple ID](docs/development.md#signing-do-this-once) avoids that.

**On another Mac:** the app is signed to run locally and is not notarized by Apple, so macOS is likely to block a copy you send to someone. Building it on that Mac avoids this.

</details>

## Your first video

1. **Make a topic.** On **Topics**, press **New topic**. One topic is one video.
2. **Add your script.** In the **Editor**, press **Paste outline**. Each `## Heading` becomes a section:

   ```markdown
   ## Opening
   - Most demos fail on real data
   - Here is why

   ## Problem
   - Search returns the wrong page
   ```

3. **Record a section.** On **Record**, pick a section, show the teleprompter and press the red button. Press it again to stop and save.
4. **Not happy?** Press **Retake**. **Next** saves and moves to the next section.
5. **Export.** Star your best takes, then press **Export best takes** in the Editor.

## Good to know

<details>
<summary><b>How Retake works</b></summary>

<br>

- When you stop, the new video takes the old one's place, with the same number, name and star. The old video goes to the Trash.
- Press it while recording to drop that try and start over.
- If a retake ends on its own (an unplugged camera, a full disk, sleep), nothing is replaced and both videos are kept.
- The red button always makes a new take.

</details>

<details>
<summary><b>Teleprompter controls</b></summary>

<br>

- Scroll with the mouse wheel or trackpad, or drag the scrollbar on the right.
- Point at the panel to see its buttons, the opacity slider, and the speed slider for moving text. Opacity fades the background; the words stay solid.
- Change the start delay with **Wait before moving**, in **Record → Text** or **Settings → Teleprompter**. Carrying on from the middle does not wait again.
- Screen recorders and video calls that show your whole screen may show the teleprompter.

</details>

<details>
<summary><b>Cutting and trimming a take</b></summary>

<br>

1. Press the scissors on a take.
2. Press **Cut** (C) where the mistake starts and where it ends.
3. Click that part and press **Remove part** (Delete). **Put part back** undoes it.
4. Drag the yellow handles to trim the ends. Space plays what you keep.
5. Press **Save**. After you confirm, it replaces the take's video, and the old one goes to the Trash.

</details>

<details>
<summary><b>Where your files are</b></summary>

<br>

Each topic is a normal folder. Pick where they go on the **Topics** screen or in **Settings → General**.

```text
Your save folder/
  RAG Part 1/
    takes/        01-opening_take-01.mov, …
    final/        export-01/01-opening.mov, …
    outline.md    a readable copy of your script
    topic.json    the app's own data
```

With no topic open, recordings are saved in `_Test recordings/`.

</details>

## Shortcuts

They work while another app is in front. Change or test them in **Settings → Shortcuts**.

| Action | Shortcut |
|---|---|
| Start or stop recording | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>R</kbd> |
| Pause or resume recording | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>P</kbd> |
| Play or pause moving text | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>Space</kbd> |
| Next or previous bullet | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>↓</kbd> / <kbd>↑</kbd> |
| Faster or slower text | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>]</kbd> / <kbd>[</kbd> |
| Next or previous section | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>→</kbd> / <kbd>←</kbd> |
| Show or hide the teleprompter | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>H</kbd> |
| Let clicks pass through it | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>L</kbd> |

## Project status

This is an early version (0.1). The automated tests pass with a **simulated** camera. Testing with real cameras, microphones and screens is still in progress, so make a short test recording before anything important.

Found a problem? [Open an issue](https://github.com/Muhammad-Zain01/teleprompter-recorder/issues) and say what you did and what the app showed.

## Development

Built with SwiftUI, AppKit and AVFoundation, with no outside libraries. Open `TeleprompterRecorder.xcodeproj` in Xcode, choose **My Mac** and press <kbd>⌘</kbd> <kbd>R</kbd>. To run every check:

```bash
sh scripts/check.sh
```

Before you change anything, read [AGENTS.md](AGENTS.md). It is short and points to the rest:

- [Product spec](docs/SPEC.md): the end goal, what the app promises, and what comes next
- [Process](docs/PROCESS.md): the code standards, and the checks before every commit
- [Development guide](docs/development.md): code layout, all the tests, and signing
- [Hands-on tests](docs/testing.md): what to check with a real camera
- [Reference](docs/reference.md): feature IDs, file safety rules and known limits

## License

[MIT](LICENSE). You may use, change and share it, as long as you keep the copyright notice.
