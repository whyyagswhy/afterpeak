# Reading a relief

[Install Afterpeak](../README.md#install) · [Watch the demo](./demo.md) · [Keyboard](#keyboard)

## Start with one action

Record a small window or part of the screen with **⇧⌘5**. Open a menu, send a message in a test app or trigger an animation. Leave a short pause at the end. Move the pointer outside the selection if possible.

Drop one movie into Afterpeak or press **⌘O**. For clips you have yet to download, save a local copy first. Press **⇧⌘O** to return to Bloom.

### 1 · Relief

Drag to turn the surface. Teal areas settled first, orange and red areas last. A tall ridge can be a single late line of text. Click anywhere on the ridge. Step back one frame with **←** to see what changed. Click a still point to move the pin without changing the frame.

### 2 · Map

![A flat view of Bloom with the last points of change shown in red.](./images/timing-map.webp)

Map removes the perspective. Use it to pick points hidden behind a peak. The pin holds a location and the small ring below the timeline marks its time. Press **Return** to revisit it. The playhead can travel independently.

### 3 · Movie

![The source frame of the Bloom movie, ready for an area selection.](./images/movie.webp)

Drag a rectangle in Movie or Map to study just that region. The timeline and heights rescale to its last change. The inset shows where the region came from. **F** shows the full frame again. **⌘Z** restores the previous selection. Press **Esc** before finishing a drag to cancel.

## Measure the gap

1. Open the included [Relay.mov](./examples/Relay.mov). It’s a synthetic form animation with a known sequence, recorded at 30 frames per second. Leave sensitivity at Medium.
2. Press **P**, then **3**. The white control appears in the lower right at **1,400 ms**. Step back one frame. The control disappears.
3. Drag a box around the two horizontal gray rows, excluding the white control. The lower row finishes at **700 ms**. The gap is **700 ms**.
4. Press **F** and then **P** to return to the last change in the full frame.

[The example test](../Tests/SurveyTests.swift) decodes this exact file and checks both times.

## What counts as settled

Each sampled point has a final color. Afterpeak works backward to find the last frame that differs from it by more than the selected tolerance in any red, green or blue channel. The **next** frame is when that point settles. A point that never leaves tolerance counts as still. This also catches something that moves away and returns to its starting color.

| Sensitivity | Tolerance on a 0–255 channel | Useful for |
| --- | ---: | --- |
| Low | 48 | Compression noise |
| Medium | 24 | Most recordings |
| High | 10 | Faint fades |

Changing sensitivity recalculates the measurement and resets the pin and selection history. Heights are relative to the current area. Compare timestamps in milliseconds across selections.

The bars count how many points settled near that time. Their heights use a square-root scale to keep small changes visible. The percentage excludes points that never moved outside tolerance. Pale areas settle after the current frame. The last frame can arrive before the movie ends, especially with a long hold.

Afterpeak uses the movie’s presentation times, relative to the first video frame. It measures what’s visible in the clip. You’ll still need a profiler or event trace to determine the cause of a delay.

## Export a plate

Press **⌘E** and choose a folder. **⇧⌘E** saves beside an imported movie. Export records the current frame, view and selection. You can continue inspecting the movie while the file saves. If the name already exists, Afterpeak tries a numbered name. Quit waits for the save. If writing fails, pick another destination and try again.

[![A plate from the Relay example with a 1,400 ms peak and a source inset.](./images/relay-export.webp)](https://github.com/whyyagswhy/afterpeak/releases/download/v1.0.0/Relay.png)

The [full-size PNG](https://github.com/whyyagswhy/afterpeak/releases/download/v1.0.0/Relay.png) contains the study name and source detail. Inspect both before sharing.

## Keyboard

| Key | Action |
| --- | --- |
| ⌘O · ⇧⌘O · ⌘K | Open movie, open Bloom, clear view |
| 1 · 2 · 3 | Relief, Map, Movie |
| Space · ← · → | Play or pause, previous frame, next frame |
| ⌘← · ⌘→ | First or last frame |
| ⇧ with arrows | Move the pin one grid point |
| ⌥ with arrows | Turn or tilt the relief |
| Return · P · ⌘0 | Jump to pin, jump to last change, reset relief |
| F · ⌘Z · ⇧⌘Z | Focus or show full frame, undo, redo |
| ⌘E · ⇧⌘E | Export to a folder or beside the movie |
| Tab · ⇧Tab | Move focus between the picture and the timeline |
| ⌘/ · ⌃⌘F | Open the guide or toggle full screen |
| ⌘M · ⌘H · ⌘W · ⌘Q | Minimize, hide, close or quit |

Use **View → Appearance** to choose Light, Dark or System. **View → Reduce Motion** limits animation within Afterpeak. The app also respects the system preference.

## Limits and privacy

The app accepts one local MOV, MP4 or M4V with a video track that macOS can decode. It reads the first video track. Audio is ignored. Use at least two frames, at most 30 seconds and at most 1,801 frames. Each edge must be 2–4,096 pixels, with a maximum area of 4,096 × 2,304 pixels and aspect ratio of 16 to 1 in either direction. Some clips with unusual timing can reach the memory limit sooner.

Analysis uses a grid of up to 140,000 points with a long side of at most 640 samples. Longer movies use a smaller grid to bound frame storage. A selection uses this same grid. Record a smaller part of the screen if the detail you want disappears.

The app has no account, telemetry or server. It reads your chosen movie in place. Export creates a file only when requested. A synced folder or mounted volume can have its own network activity. Check for sensitive text in your recording before attaching it to a public issue.
