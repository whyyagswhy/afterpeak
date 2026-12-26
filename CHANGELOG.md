# Release notes

## On main

The File menu now says **Export PNG**. The guide fits in the smallest window, and error messages suggest what to try next. When the pin is on the last change, the VoiceOver label gives the time just once.

The [demo](./docs/demo.md) and screenshots show the revised wording. The [guide](./docs/guide.md#measure-the-gap) walks through the 700 ms gap in Relay.

## [1.0.0](https://github.com/whyyagswhy/afterpeak/releases/tag/v1.0.0)

The first public version of Afterpeak turns a screen recording into a 3D map. Click a peak to see the frame where that part of the picture settled. You can step through the movie, switch to a flat map or draw a box around one area and undo the selection.

Open a MOV, MP4 or M4V file, or try the flower in Bloom and the late button in [Relay](./docs/guide.md#measure-the-gap). Three sensitivity settings let you pick up a faint fade or ignore compression noise. You can save the view and timing as a PNG.

Version 1.0.0 runs on macOS 14 or later with Metal. [Build and sign it locally](./docs/build.md#install-version-100) with Apple's Command Line Tools or the included Xcode project. There's no notarized binary in this release.

[Performance measurements](./docs/performance.md)
