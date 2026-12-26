# Development

[← Back to the README](../README.md)

Run all commands from the project folder. Follow [process.md](../process.md) for every change.

## Code layout

| Folder | What is in it |
|---|---|
| `App/DesignSystem/` | `Theme.swift` holds all colors, fonts and sizes. Shared controls are in `Components/` |
| `App/Services/` | Camera, recording, topics, teleprompter movement, floating windows, shortcuts |
| `App/Features/` | One folder for each screen |
| `App/Resources/Assets.xcassets` | The app icon and the logo in the sidebar |
| `Design/Logo/` | The three logo options and the full-size icon |
| `Packages/TeleprompterCore/` | File rules, saving, export and other logic with tests. No UI |

In the app, code runs on the main thread unless marked otherwise (`MainActor` by default). The core package does not use that default.

## Automated tests

Everything at once, before every commit:

```bash
sh scripts/check.sh
```

Or one at a time. Core rules (or press **⌘U** in Xcode):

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

Tests that need real hardware are in [testing.md](testing.md).

## Signing (do this once)

macOS ties camera and microphone permission to the app's signature. The project starts with **Sign to Run Locally**, so macOS may ask again after a rebuild. A free Apple ID gives you a stable signature.

1. In Xcode, open **Settings → Accounts** (or **Apple Accounts**).
2. Press **+** and sign in with your Apple ID. A **Personal Team** appears.
3. Select that team, press **Manage Certificates**, then **+ → Apple Development**.
4. In the project, select the **TeleprompterRecorder** target, then **Signing & Capabilities**.
5. Tick **Automatically manage signing**, choose your Personal Team, and set **Signing Certificate** to **Development**.

Do not change the bundle ID (`com.teleprompterrecorder.mac`). Changing it resets the app's permissions.
