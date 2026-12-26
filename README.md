# Teleprompter Recorder

A personal, offline Mac app: read your bullet points from a teleprompter near the camera, record one section at a time, and export numbered videos.

The plan and progress are in [PLAN.md](PLAN.md). Needs macOS 26 or later and Xcode 26.2.

## Run it

Open `TeleprompterRecorder.xcodeproj` in Xcode, check that the destination is **My Mac**, and press **⌘R**.

## Install it

```bash
sh scripts/make-dmg.sh
```

This makes `dist/TeleprompterRecorder-0.1.dmg`. Open it and drag **Teleprompter Recorder** onto **Applications**. To update, quit the app, run the script again, and drag the new copy over the old one. Your topics, videos and settings are stored outside the app, so they stay.

The app is signed **to run locally** and is not notarized by Apple, so macOS is likely to block it on another Mac. See **Signing** below. Until you sign with an Apple ID, macOS may ask for camera and microphone access again after an update.

## Use it

1. **Topics:** press **New topic** and name it.
2. **Editor:** press **Paste outline** (each `## Heading` becomes a section), or **Add section** and type your bullets. It saves by itself.
3. **Record:** pick a section. Check the **Camera**, **Sound** and **Text** tabs.
4. Press the red button to record, and again to stop and save. Next to it are **Pause** / **Resume**, **Retake** and **Next** (stop, save and go to the next section).
5. **Takes:** play them and press the star on the best one. The scissors button cuts and trims. The **⋯** menu has **Retake**, **Rename…**, **Show in Finder** and **Delete…**.
6. **Editor:** press **Export best takes**. Your numbered files are in the topic's `final/export-01/` folder.

With no topic open, recordings are saved in `_Test recordings/`.

**Retake** records the current take again, so you never have to delete it yourself. When you stop, the new video takes the old one's place, with the same number, name and best mark, and the old video goes to the Trash. Press it while recording to drop that try and start over. If a retake ends on its own (an unplugged camera, a full disk, sleep), nothing is replaced and both videos are kept. The red button always makes a new take.

**Where files go:** the Topics screen shows the save folder. Press **Change…** to pick another one (also in **Settings → General**). Each new topic makes a folder with its own name there:

```text
Your save folder/
  RAG Part 1/
    takes/        01-hook_take-01.mov, Calm intro.mov, …
    final/        export-01/01-hook.mov, …
    outline.md    topic.json
```

**Sidebar:** your topics are listed under **Your topics** (press **+** for a new one). On Topics and Editor, the card at the bottom records, pauses and resumes, and shows or hides the teleprompter and the floating camera. On Record, those buttons are on the screen itself.

**Time to read the first line:** moving text waits **2 seconds** before it starts. Change it with **Wait before moving** (0 to 10 seconds) in **Record → Text** or **Settings → Teleprompter**. The panel shows "Moves in 2" while it waits. Pausing and carrying on from the middle does not wait again.

**Teleprompter:** scroll the text with the mouse wheel or trackpad, or drag the scrollbar on the right. Point at the panel to get the **opacity** slider (and the speed slider for moving text). Opacity fades the black background; the words stay solid.

**Cut and trim:** to remove a mistake, press **Cut** (C) where it starts and where it ends, click that part, and press **Remove part** (Delete). **Put part back** undoes it. Drag the yellow handles to trim the ends. Space plays what you keep. **Save** asks first, then **replaces** the take's video. It keeps its name and best mark, and the old video goes to the Trash. The video is written again at the same size and data rate, so removed pieces are really gone from the file.

## Shortcuts

They work while another app is in front, whenever a topic is open, the teleprompter is showing or you are recording. Change or test them in **Settings → Shortcuts**.

| Action | Shortcut |
|---|---|
| Start or stop recording | ⌃⌥⌘R |
| Pause or resume recording | ⌃⌥⌘P |
| Play or pause text (moving mode) | ⌃⌥⌘Space |
| Next or previous bullet | ⌃⌥⌘↓ / ↑ |
| Faster or slower text | ⌃⌥⌘] / [ |
| Next or previous section | ⌃⌥⌘→ / ← |
| Show or hide teleprompter | ⌃⌥⌘H |
| Lock or unlock click-through | ⌃⌥⌘L |

## Hands-on tests

These need your camera, microphone and screens. **Do test 1 first.** If something fails, note the step and any orange message.

### 1. Pause and resume

1. Open **Record**. Press **Record**.
2. Clap, talk for 10 seconds, and press **Pause**. The state should change to **Paused** and the button to a play icon, **Resume**.
3. Wait 5 seconds, press **Resume**, clap, and talk for 15 seconds.
4. Pause and resume four more times. Clap, then press the red stop button.
5. Press **Play**. It must be one file, without the pauses, and each clap must match its picture.
6. Also try: pause, then press the red stop button without resuming.

If pause fails, run this right after and share the output. It shows what macOS did:

```bash
/usr/bin/log show --last 5m --info --predicate 'subsystem == "com.teleprompterrecorder.mac"' --style compact
```

### 1b. Cut and rename

1. Record a take of about 15 seconds, counting out loud. Press the scissors.
2. Cut out a few numbers in the middle, and move the end handle in. Play it. The removed part must be skipped.
3. Press **Save**, then **Replace**. Play the take. The removed numbers must be gone, with sound in sync, also right after the cut. The old video is in the Trash.
4. In a take's **⋯** menu, press **Rename…**. In Finder, the file in `takes/` has the new name.

### 1c. Retake and start delay

1. Record a take and mark it with the star. Press **Retake**, record something different, and stop. There must still be one take, with the star and the new video. The old video is in the Trash.
2. Press **Retake**, then **Retake** again while recording. It must start over, and stopping must leave one take.
3. In **Text**, pick **Moving text**, turn on **Start with the recording** and set **Wait before moving**. Record. The first line must stay still for that long.

### 2. The saved video

- Hold up some text. It must **not** be mirrored in the saved video.
- No teleprompter or app buttons may appear in it.
- Under **File details**, the size and frame rate should match what you picked.
- Record once with **Lossless** audio. **File details** should show `lpcm`.

### 3. Devices

- In **Sound**, check the meter moves, then press **Record a 5-second test**.
- If you have an external camera or mic, pick it and record. Check the file used it.
- Unplug it while recording. The app should stop, keep the file and explain.
- In **Camera**, open the floating preview. Drag it, resize it, change its shape, and lock it to the teleprompter.

### 4. Teleprompter

- Check it over another app in full screen.
- In **Free** mode, drag it to your second screen and resize it. Unplug that screen. It should move to a screen you still have.
- Try **Moving text**, change the speed while recording, and lower the opacity toward clear over a white app.
- Put the pointer on the panel with another app in front. Scroll with the trackpad, then drag the scrollbar and both sliders. In **Free** mode, those drags must not move the panel, and dragging the words must still move it.
- Lock click-through, click through it, then unlock with ⌃⌥⌘L.
- With your code editor in front, try every shortcut.

### 5. Safety

- Press **⌘Q** while recording. It should ask first.
- Record for 20 seconds, force quit with **⌥⌘Esc**, and reopen. The take should show as **Recovered**. Repeat while paused.
- Turn camera access off in **System Settings → Privacy & Security → Camera** and reopen. The app should explain. Turn it on again.

### 6. Long recording

Free some disk space first, then record for 15 minutes and check sync at the start and end.

## Automated tests

Core rules (or press **⌘U** in Xcode):

```bash
swift test --package-path Packages/TeleprompterCore
```

Build from Terminal:

```bash
xcodebuild -project TeleprompterRecorder.xcodeproj -scheme TeleprompterRecorder -destination 'platform=macOS,arch=arm64' -derivedDataPath build build
```

Self-test of the whole app with a **simulated** camera (debug build only). It uses its own settings and the folder you give it, so your topics are not touched. Windows appear for about a minute. Results are in `selftest.log`.

```bash
open -n -W build/Build/Products/Debug/TeleprompterRecorder.app --args -SelfTest "$(mktemp -d)"
```

It has three parts that can run at the same time, each with its own folder: add `-SelfTestPart recording`, `-SelfTestPart windows` or `-SelfTestPart pictures`.

Camera test with your **real** camera (debug build only). It opens and leaves the Record screen and floating preview 40 times, checks the live preview, and reports if the app freezes. It records and saves nothing, but the camera light comes on. Run it after changing camera or preview code:

```bash
open -n -W build/Build/Products/Debug/TeleprompterRecorder.app --args -CameraStressTest /tmp/camera-test.txt
```

## Signing (do this once)

macOS ties camera and microphone permission to the app's signature. The project starts with **Sign to Run Locally**, so macOS may ask again after a rebuild. A free Apple ID gives you a stable signature.

1. In Xcode, open **Settings → Accounts** (or **Apple Accounts**).
2. Press **+** and sign in with your Apple ID. A **Personal Team** appears.
3. Select that team, press **Manage Certificates**, then **+ → Apple Development**.
4. In the project, select the **TeleprompterRecorder** target, then **Signing & Capabilities**.
5. Tick **Automatically manage signing**, choose your Personal Team, and set **Signing Certificate** to **Development**.

Do not change the bundle ID (`com.teleprompterrecorder.mac`). Changing it resets the app's permissions.

## Code

| Folder | What is in it |
|---|---|
| `App/DesignSystem/` | `Theme.swift` holds all colors, fonts and sizes. Shared controls are in `Components/` |
| `App/Services/` | Camera, recording, topics, teleprompter movement, floating windows, shortcuts |
| `App/Features/` | One folder for each screen |
| `App/Resources/Assets.xcassets` | The app icon and the logo in the sidebar |
| `Design/Logo/` | The three logo options from Codex, and the full-size icon |
| `Packages/TeleprompterCore/` | File rules, saving, export and other logic with tests. No UI |

In the app, code runs on the main thread unless marked otherwise (`MainActor` by default). The core package does not use that default.
