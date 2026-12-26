# Reading a relief

[Install Afterpeak](../README.md#install) · [Watch the demo](./demo.md) · [Keyboard shortcuts](#keyboard)

## Record one action

Press **⇧⌘5** and select the part of the screen you want to study. Start recording, open a menu or trigger an animation, then move the pointer out of the way.

Leave the recorder running for a moment after everything looks still. Afterpeak uses the last frame as its reference. Stop halfway through a fade and that halfway color becomes the target.

Drop a movie into the window or open one with **⌘O**. If the file is still in the cloud, download it first. You can always return to the sample flower, Bloom, with **⇧⌘O**.

### 1 · Relief

A tall ridge might be a single line of text that came in late. Drag to turn the relief and click the ridge to see the frame where it settled. Press **←** to see the frame just before it.

Teal points settled first. Orange and red points settled later. If you click a spot that stayed still, the pin moves and the movie stays on the same frame.

### 2 · Map

![Bloom seen from above. The red petal on the right settled last.](./images/timing-map.webp)

Switch to Map when one peak hides another. The flat view makes it easier to pick an exact spot.

The pin marks a place in the picture. If that spot changed, a small ring below the timeline shows when it settled. You can play the rest of the movie without moving the pin. Click the ring or press **Return** to go back to that moment.

### 3 · Movie

![In Movie, the pin sits on the original orange petal.](./images/movie.webp)

In Movie or Map, drag a box around a detail to measure it on its own. The small preview shows where you drew the box. Press **Esc** mid-drag to cancel, **⌘Z** to undo a selection or **F** to see the whole frame again.

The tallest point now tells you when the selected area settled. Afterpeak rescales the peaks to fit the selection. Compare the times in milliseconds, since the same ridge can look taller in a smaller area.

## Measure the gap

Open [Relay.mov](./examples/Relay.mov) and leave sensitivity at Medium. This two-second example runs at 30 frames per second.

1. Press **P**, then **3**. A white button sits in the lower right. The clock reads 1,400 ms, frame 43.
2. Press **←**. The button disappears. Press **→** to bring it back.
3. Drag a box around the two gray rows. Leave the button outside the box. The last change is now at 700 ms. The button appeared 700 ms after the text.
4. Press **F**, then **P** to return to the last change in the whole movie.

The [Relay test](../Tests/SurveyTests.swift) reads the same file and checks both times.

## What counts as settled

Afterpeak samples a grid of points in each frame. For each point, it works backward to find the last frame where red, green or blue differed from the final color by more than the tolerance. The next frame is when the point settled. If it stayed within tolerance the whole time, the pin reads **Still**.

For example, take a gray button that fades from 80 to 110, one level per frame. At Medium sensitivity, 85 is still 25 levels away from the final shade. At 86 the gap is 24, right on the limit. That's the frame Afterpeak picks, even though the fade continues.

If the button flashes and goes back to its original color, the same rule picks up its return.

| Sensitivity | Tolerance per RGB channel (0–255) | When to use it |
| --- | ---: | --- |
| Low | 48 | Compression makes a still area look busy. |
| Medium | 24 | Start here for most recordings. |
| High | 10 | You want to see a faint fade. |

When you change sensitivity, Afterpeak keeps the area, moves the pin to the new peak and clears your undo history for pins and selections.

The clock starts at the first video frame and follows the movie's timestamps. The percentage counts only points that changed. If half of those points have settled, you'll see 50% even if most of the screen stayed still.

Taller bars mean more points settled at about the same time. The graph uses a square root scale to keep small changes visible next to big ones. Pale areas on the map settle later.

If the last image stays on screen, the bars can end well before playback does. To find the cause of a delay, compare the timing with a profiler or event trace.

<a id="export-a-plate"></a>

## Save a PNG

Press **⌘E** to choose a folder. If you opened your own movie, **⇧⌘E** saves the PNG next to it.

The PNG shows the frame, view and selection you had when you started the export. You can keep stepping through the movie while it saves. If the filename is taken, Afterpeak adds a number.

Afterpeak finishes saving before it quits. If the save fails, the window stays open so you can try another folder.

[![The exported Relay image shows the button at 1,400 ms, with a small copy of frame 43 in the top left.](./images/relay-export.webp)](./images/relay-export.webp)

Check the movie name and any text in the image before sharing it. Even the small preview can be legible. [See the full-size PNG from version 1.0.0](https://github.com/whyyagswhy/afterpeak/releases/download/v1.0.0/Relay.png).

## Keyboard

| Key | Action |
| --- | --- |
| ⌘O · ⇧⌘O · ⌘K | Open a movie, return to Bloom or clear the window |
| 1 · 2 · 3 | Show Relief, Map or Movie |
| Space | Play or pause |
| ← · → | Step back or forward one frame |
| ⌘← · ⌘→ | Go to the first or last frame |
| ⇧ with arrows | Move the pin one grid point |
| ⌥ with arrows | Turn or tilt the relief |
| Return | Go to the frame where the point under the pin settled |
| P | Find the last change in the current area |
| ⌘0 | Reset the relief |
| F | Focus around the pin or show the full frame |
| ⌘Z · ⇧⌘Z | Undo or redo a pin move or selection |
| ⌘E · ⇧⌘E | Save a PNG in a folder you choose or next to the movie |
| Tab · ⇧Tab | Move keyboard focus between the picture and the timeline |
| ⌘/ | Open the guide |
| ⌃⌘F | Enter or leave full screen |
| ⌘M · ⌘H · ⌘W · ⌘Q | Minimize, hide, close or quit |

Choose Light, Dark or System in **View → Appearance**. Afterpeak follows the Mac's Reduce Motion setting. You can also turn it on just for Afterpeak in the View menu.

## Limits and privacy

Open one local MOV, MP4 or M4V at a time. Afterpeak reads the first video track and ignores audio. The video needs a codec macOS can decode.

| Property | Limit |
| --- | --- |
| Duration | Up to 30 seconds |
| Frames | 2 to 1,801 |
| Width and height | 2 to 4,096 pixels each |
| Total pixels per frame | At most 4,096 × 2,304 (9,437,184 pixels) |
| Long edge | At most 16 times the short edge |

The grid has up to 140,000 points, with at most 640 along its longest edge. Longer movies may use a smaller grid to fit in memory. Unusual frame timing can still push a movie over the memory limit.

Selecting an area reuses the same grid. If a fine detail disappears, record a smaller part of your screen.

Afterpeak leaves the movie in place and only writes an image when you ask. It has no accounts, analytics or server. A cloud folder or network drive may still transfer files. Keep private recordings out of public bug reports.
