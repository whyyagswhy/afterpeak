# Working on Afterpeak

[Build the app](./docs/build.md), then try [Relay](./docs/guide.md#measure-the-gap). At Medium sensitivity, the button appears on frame 43 at 1,400 ms. It's a useful first check when you're working on timing.

## Report a bug

If you can reproduce the problem with Bloom or Relay, [open an issue](https://github.com/whyyagswhy/afterpeak/issues/new/choose) and tell us where to click or which keys to press. Include your macOS version, view, sensitivity and any area you selected. A frame number helps if the problem lasts only a moment.

For a problem that only happens with your own movie, include its dimensions and length. A sketch or a made-up example is fine. Anyone can read a public issue, so please leave out private recordings, personal file paths, credentials, raw logs and sensitive security details.

## Where to look in the code

| Folder | What you'll find |
| --- | --- |
| [App](./Afterpeak/App/) | Window and menu commands, playback, undo history and what happens if you quit during a save |
| [Media](./Afterpeak/Media/) | File checks, frame decoding, rotation and the sharper image you see when playback stops |
| [Core](./Afterpeak/Core/) | How we measure a change, position the pin and lay out the timeline |
| [Render](./Afterpeak/Render/) | Metal drawing, finding the point under a click and saving PNGs |
| [Views](./Afterpeak/Views/) | SwiftUI controls and the AppKit view that displays the movie and relief |
| [Tests](./Tests/) | Reference calculations, decoder tests with real movies and tests for playback and selection |

Afterpeak compiles the [Metal shaders](./Afterpeak/Resources/Surface.txt) when it runs. If you change a target, update both [project.yml](./project.yml) and the Xcode project.

The repo includes the finished icon and sample movie. To redraw the Dock icon, run `script/make_icon.sh`. To remake Bloom, run `script/make_sample.sh` with FFmpeg and libx264 installed. Both scripts replace the corresponding file in `Afterpeak/Resources`.

## Before you open a pull request

Run `./script/test.sh` on a Mac with Metal. GitHub Actions runs the smaller `--core` suite, builds the Release version and checks the installer.

For a change to the interface, try light and dark mode, Reduce Motion, the smallest window and keyboard navigation. Pause a movie and export a PNG. Check that the frame in the image matches the one you paused on.

For a speed improvement, describe the action you timed and the movie you used. Include the before and after numbers, even for cases that got slower. The [performance notes](./docs/performance.md) explain why a faster calculation can make a much smaller difference on screen.

The source and sample files are public. This release doesn't grant a general open-source license.
