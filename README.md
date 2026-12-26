<p align="center">
  <img src="./docs/brand/emblem.webp" alt="" width="104" height="104">
</p>

<h1 align="center">Afterpeak</h1>

<p align="center">Turn a screen recording into a 3D map of what finished moving last.</p>

<p align="center">
  <a href="#install"><strong>Install on Mac</strong></a> ·
  <a href="./docs/demo.md">Demo</a> ·
  <a href="./docs/guide.md">Guide</a> ·
  <a href="https://github.com/whyyagswhy/afterpeak/releases">Releases</a>
</p>

<p align="center">
  <a href="./docs/demo.md">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="./docs/images/bloom-dark.webp">
      <img src="./docs/images/bloom-light.webp" width="100%" alt="Afterpeak shows Bloom as a spiral of raised petals. A pin marks the last petal to settle at 1,600 ms.">
    </picture>
  </a>
</p>

A sheet can finish sliding into place while its buttons are still fading in. Afterpeak shows you the gap.

Drop the recording onto Afterpeak. The parts that settle last rise highest. Click a peak to jump to its frame, then step back once to see what changed. Draw a box around the panel to leave out a blinking cursor or a clock.

Afterpeak runs locally on your Mac. It reads existing movies and needs no account, network connection or screen recording permission.

## Install

You’ll need **macOS 14 or later**, Metal and current Apple Command Line Tools or Xcode. If you have neither, run `xcode-select --install` in Terminal and let the installation finish.

```sh
git clone --depth 1 https://github.com/whyyagswhy/afterpeak.git
cd afterpeak
./script/install.sh && open ~/Applications/Afterpeak.app
```

This is a **source release**. The script compiles Afterpeak on your Mac, signs it locally and puts it in your Applications folder. It leaves an existing copy alone. There’s no notarized installer in this release.

Prefer a fixed version or Xcode? See the [build and update guide](./docs/build.md).

## Try it in ten seconds

Afterpeak opens **Bloom**, a two-second sample. Drag to turn it. Click a low petal, then press **P** to jump back to the last change. The peak reads **1,600 ms**. The flower stays still for the last 400 ms.

For your own clip, press **⇧⌘5**, record one action and leave a quiet moment at the end. Drop a local MOV, MP4 or M4V onto the window. The limit is 30 seconds and 1,801 frames.

| Press | What happens |
| --- | --- |
| **1** · **2** · **3** | Switch between Relief, Map and Movie. Drag a rectangle in Map or Movie to study an area. |
| **Space** · **←** · **→** | Play, pause or step a frame. |
| **F** · **⌘Z** | Focus around the pin or return to the full frame. Undo a selection. |
| **⌘E** | Save a PNG with the current view, time and a reference frame. |

[All shortcuts](./docs/guide.md#keyboard) · [How the measurement works](./docs/guide.md#what-counts-as-settled)

## A button that arrives late

Open [Relay.mov](./docs/examples/Relay.mov), the two-second example in this repo. The text rows finish at **700 ms**. The button appears at **1,400 ms**. You can see the gap even if you missed it on playback.

[![The small button in Relay rises twice as high as the last text row.](./docs/images/relay.webp)](./docs/guide.md#measure-the-gap)

[Repeat the measurement](./docs/guide.md#measure-the-gap) · [See the exported plate](./docs/guide.md#export-a-plate)

## Under the hood

SwiftUI and AppKit run the window. AVFoundation decodes the movie, Accelerate scales the frames, and Metal draws the relief. The height measures **visible change in the recording**. A small fade can disappear when sampled, and a moving cursor can become the highest point. Afterpeak can show where to look. It can’t identify which function made a frame late.

<details>
<summary>Test coverage and hardware limits</summary>

The first release passed 55 native tests on Apple silicon. We also checked keyboard navigation, accessibility labels, local imports and PNG exports in the running app. Physical Intel and older Macs, mixed-scale displays, trackpad momentum, an actual sleep and wake cycle, spoken VoiceOver feedback and interruptions on a live network share still need hands-on verification.

</details>

[Development](./CONTRIBUTING.md) · [Performance measurements](./docs/performance.md) · [Release notes](./CHANGELOG.md) · [Press kit](./docs/brand/README.md)
