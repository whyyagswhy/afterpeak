# Working on Afterpeak

Start with the [build guide](./docs/build.md) and [Relay example](./docs/guide.md#measure-the-gap). If the timing looks wrong, try to reproduce it with one of the two supplied movies before posting a report.

## Report a bug

[Open an issue](https://github.com/whyyagswhy/afterpeak/issues/new/choose). Include the movie dimensions, duration, macOS version, selected area, sensitivity and a short list of steps. Issues are public. A diagram or a synthetic clip is preferable to a recording of a private workspace. Leave credentials, raw logs, personal paths and sensitive security details out of public reports.

## Source map

| Directory | Responsibilities |
| --- | --- |
| [App](./Afterpeak/App/) | Window, keyboard commands, playback, selection history and export lifetime |
| [Media](./Afterpeak/Media/) | Local file checks, decoding, orientation and frame detail |
| [Core](./Afterpeak/Core/) | Measurement, geometry, selection and the time scale |
| [Render](./Afterpeak/Render/) | Metal surfaces, picking and PNG plates |
| [Views](./Afterpeak/Views/) | SwiftUI controls and the AppKit stage |
| [Tests](./Tests/) | Scalar references, real movie decoding and interaction tests |

The app compiles [the Metal source](./Afterpeak/Resources/Surface.txt) at runtime. Normal builds use the committed icon and movie. If you intentionally regenerate assets, `script/make_icon.sh` builds the Dock icon and `script/make_sample.sh` uses FFmpeg with libx264 to encode Bloom. The [XcodeGen specification](./project.yml) and checked-in project should stay in sync when targets change.

## Check a change

Run `./script/test.sh` on a Metal-capable Mac. Hosted CI runs `./script/test.sh --core`, then checks the native release build and installer. For UI work try both appearances, reduced motion, the minimum window and keyboard-only navigation. Check the source preview and exported plate for the same frame.

For performance work, describe the recorded action and both measurements. Include inputs that got slower. Keep analysis times separate from input-to-screen latency. The [performance notes](./docs/performance.md) show the difference.

The public repository contains the source release and supporting media. This release makes no general open-source license grant.
