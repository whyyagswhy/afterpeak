<p align="center">
  <img src="./docs/brand/emblem.webp" alt="" width="104" height="104">
</p>

<h1 align="center">Afterpeak</h1>

<p align="center">See what changed last in a screen recording.</p>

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
      <img src="./docs/images/bloom-light.webp" width="100%" alt="A flower on a 3D map. The last petal to settle is the tallest, with a pin at 1,600 ms.">
    </picture>
  </a>
</p>

Drop a recording onto Afterpeak and you'll see a 3D map. The later a spot stopped changing, the higher it sits.

Click the tallest peak to see the last change, then press **←** to go back one frame. In [Relay.mov](./docs/examples/Relay.mov), that one step makes a button disappear.

Afterpeak reads the movie on your Mac. It works offline without an account or screen recording permission.

## Install

You'll need a Mac with Metal running macOS 14 or later. If you don't already have Apple's Command Line Tools or Xcode, run `xcode-select --install` in Terminal and wait for it to finish.

```sh
git clone --depth 1 https://github.com/whyyagswhy/afterpeak.git
cd afterpeak
./script/install.sh && open ~/Applications/Afterpeak.app
```

The script builds and signs the app on your Mac. It stops if you already have a copy in `~/Applications`. There's no notarized download in this release.

[Install from a ZIP, update an existing copy or build in Xcode](./docs/build.md)

## Try it with Bloom

Afterpeak opens with a two-second movie of a flower. Drag to turn the flower, then click a low petal and watch the preview jump back. Press **P** to find the last petal to settle. It stops at 1,600 ms, 400 ms before the movie ends.

For your own clip, press **⇧⌘5** and record one action. Leave a short pause at the end. MOV, MP4 and M4V clips can run up to 30 seconds, with a limit of 1,801 frames.

| Key | What it does |
| --- | --- |
| 1 · 2 · 3 | Switch between Relief, Map and Movie. In Map or Movie, drag a box around the part you want to measure. |
| Space | Play or pause. |
| ← · → | Step back or forward one frame. |
| F | Focus around the pin or go back to the full frame. |
| ⌘Z | Undo a pin move or selection. |
| ⌘E | Save a PNG of this view with its timing. |

[All shortcuts](./docs/guide.md#keyboard) · [How Afterpeak decides a point has settled](./docs/guide.md#what-counts-as-settled)

## The missing button

In Relay, both rows of text are in place at 700 ms. The button in the corner takes another 700 ms to show up. On the map it's the tallest red block.

[![Two long rows sit low on the map. The small red button rises twice as high as the second row.](./docs/images/relay.webp)](./docs/guide.md#measure-the-gap)

[Measure the gap yourself](./docs/guide.md#measure-the-gap) · [See the PNG](./docs/guide.md#save-a-png)

If the tallest peak in your clip turns out to be a blinking cursor, switch to Movie and draw a box around the part you care about. Tiny changes can fall between points on the grid. Recording a smaller patch of screen helps.

Afterpeak tells you where and when the picture changed. To find out why the button took an extra 700 ms, you'll need a profiler or an event trace.

<details>
<summary>How it works and what we've tested</summary>

SwiftUI and AppKit handle the window and controls. AVFoundation reads the frames, Accelerate scales them to a grid and Metal draws the relief.

All 55 tests passed on Apple silicon. We checked keyboard controls, accessibility labels, imports and PNG exports in the running app.

We still need to try older Macs and Intel hardware, move the window between displays with different scale factors and check trackpad momentum. We haven't tested an actual sleep and wake cycle, listened to VoiceOver or disconnected a live network share.

</details>

[Contributing](./CONTRIBUTING.md) · [Performance measurements](./docs/performance.md) · [Release notes](./CHANGELOG.md) · [Press kit](./docs/brand/README.md)
