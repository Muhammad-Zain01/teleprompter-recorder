# Product spec

What Teleprompter Recorder is, what we want it to become, and how we get there.
How we work is in [process.md](process.md). How to use the app is in the [README](README.md).

## The end goal

**Anyone with a Mac can record a clear, confident talking video on their own, in one sitting, without learning a script by heart and without losing a good recording.**

You write your points, read them right beside the camera, record one short section at a time, and leave with numbered files that are ready to edit.

## What it is

A free Mac app that joins two tools people normally use separately: a **teleprompter** and a **camera recorder**. It works offline and keeps everything in normal folders on your Mac.

**Who it is for:** people who talk to a camera alone, such as teachers, developers, course makers and creators.

## The problem

| Today | With this app |
|---|---|
| You read notes beside the screen, and viewers see your eyes move | The words sit at the notch, just under the camera |
| The text moves before you have read the first line | It waits first, for as long as you choose |
| One mistake ruins a ten-minute recording | You record short sections and redo only the bad one |
| You end up with a pile of files and forget which was good | You star the best take, and export gives you numbered files |
| You worry about losing a recording | Files are saved as you go, and old videos go to the Trash |

## How we reach the goal

Each step removes one reason a recording fails:

1. **Write.** Paste an outline. Each heading becomes a section.
2. **Read.** The teleprompter shows that section at the notch, still or moving.
3. **Record.** Record, pause and resume into one file. **Retake** replaces a bad take in one press.
4. **Choose.** Play the takes, cut out mistakes, star the best one.
5. **Export.** Get the best takes as numbered files, in the order of the script.

If a new idea doesn't make one of these steps easier or safer, it doesn't belong in the app.

## Promises we never break

1. **Your recordings are safe.** Nothing is deleted or replaced without you asking. Old videos go to the Trash, never straight to nothing. If a retake ends on its own, both videos are kept.
2. **Your sound and picture are yours.** The app adds no filters, noise removal or volume changes.
3. **It is private.** No account, cloud, tracking, ads or internet connection.
4. **Your files stay usable without the app.** Topics are normal folders with `.mov` files and a readable outline.
5. **It is simple.** The main screen shows only what you need to record. Everything else is one step away.
6. **It is our own work.** Original code and design, with no outside libraries.

## What it does

| Area | What you get |
|---|---|
| Topics and script | One folder for each video, sections you can reorder, pasted outlines, auto-save |
| Teleprompter | At the notch or anywhere, still bullets or moving text, start delay, speed, size, color, opacity, click-through |
| Recording | Countdown, pause and resume, retake, next section, floating camera preview, sound meter, low disk space warnings, crash recovery |
| Takes | Play, star, rename, cut and trim |
| Export | Best takes as numbered files, always in a new folder |
| Control | Global shortcuts that work while another app is in front |

The exact file rules, limits and feature IDs are in [PLAN.md](PLAN.md).

## How we know we are there

- [ ] Someone new records and exports their first video without help.
- [ ] Pausing and resuming five times gives one file, with sound and picture in sync.
- [ ] A 15-minute recording stays in sync from start to end.
- [ ] Unplugging the camera, a full disk or a crash never loses more than the last few seconds.
- [ ] The app can be downloaded and opened on any supported Mac without a security warning.

None of these is ticked yet. The features are built and pass the tests with a **simulated** camera, but the goals above need real cameras, microphones and people. The steps are in [docs/testing.md](docs/testing.md).

## Where we go next

1. **Prove it.** Finish the hands-on tests with real hardware, and fix what they show.
2. **Share it.** Choose a license, get the app approved by Apple (notarized), and offer a ready-made download.
3. **Version 2.** Screen recording as a separate file, joining the best takes into one video, a cropped 9:16 export, and presentation clickers.
4. **Version 3.** Text that follows your voice, automatic subtitles, and help with writing bullet points. These must still keep the promises above.

## What it is not

- **Not a full video editor.** It cuts mistakes out. Titles, music and effects belong in your editor.
- **Not a live streaming or meeting tool.**
- **Not a cloud service.**
