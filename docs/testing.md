# Hands-on tests

[← Back to the README](../README.md)

These need a real camera, microphone and screens, so the automated tests can't cover them. **Do test 1 first.** If something fails, note the step and any orange message.

## 1. Pause and resume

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

## 1b. Cut and rename

1. Record a take of about 15 seconds, counting out loud. Press the scissors.
2. Cut out a few numbers in the middle, and move the end handle in. Play it. The removed part must be skipped.
3. Press **Save**, then **Replace**. Play the take. The removed numbers must be gone, with sound in sync, also right after the cut. The old video is in the Trash.
4. In a take's **⋯** menu, press **Rename…**. In Finder, the file in `takes/` has the new name.

## 1c. Retake and start delay

1. Record a take and mark it with the star. Press **Retake**, record something different, and stop. There must still be one take, with the star and the new video. The old video is in the Trash.
2. Press **Retake**, then **Retake** again while recording. It must start over, and stopping must leave one take.
3. In **Text**, pick **Moving text**, turn on **Start with the recording** and set **Wait before moving**. Record. The first line must stay still for that long.

## 2. The saved video

- Hold up some text. It must **not** be mirrored in the saved video.
- No teleprompter or app buttons may appear in it.
- Under **File details**, the size and frame rate should match what you picked.
- Record once with **Lossless** audio. **File details** should show `lpcm`.

## 3. Devices

- In **Sound**, check the meter moves, then press **Record a 5-second test**.
- If you have an external camera or mic, pick it and record. Check the file used it.
- Unplug it while recording. The app should stop, keep the file and explain.
- In **Camera**, open the floating preview. Drag it, resize it, change its shape, and lock it to the teleprompter.

## 4. Teleprompter

- Check it over another app in full screen.
- In **Free** mode, drag it to your second screen and resize it. Unplug that screen. It should move to a screen you still have.
- Try **Moving text**, change the speed while recording, and lower the opacity toward clear over a white app.
- Put the pointer on the panel with another app in front. Scroll with the trackpad, then drag the scrollbar and both sliders. In **Free** mode, those drags must not move the panel, and dragging the words must still move it.
- Lock click-through, click through it, then unlock with ⌃⌥⌘L.
- With your code editor in front, try every shortcut.

## 5. Safety

- Press **⌘Q** while recording. It should ask first.
- Record for 20 seconds, force quit with **⌥⌘Esc**, and reopen. The take should show as **Recovered**. Repeat while paused.
- Turn camera access off in **System Settings → Privacy & Security → Camera** and reopen. The app should explain. Turn it on again.

## 6. Long recording

Free some disk space first, then record for 15 minutes and check sync at the start and end.
