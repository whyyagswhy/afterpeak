# Where Afterpeak got faster

We tried saving a PNG from Map view while inspecting a 4K recording. The save took about 149 ms in both builds. With the new code, the window could respond again much sooner.

For each save we timed the longest pause between replies from the window. Across 96 saves and eight launches, the median pause fell from 103.09 ms to 10.12 ms.

## How the five changes rank

We tested each change separately against [the same build](https://github.com/whyyagswhy/afterpeak/commit/769c2c16915d532d3eb3f7804f065d91e43e8c08) on one Apple M4 Mac. We weighed the time saved against how often you'd use the feature, whether it helped on other clips and what could go wrong.

| Rank | What we timed | Before | After | Ratio | Win | Risk |
| ---: | --- | ---: | ---: | ---: | --- | --- |
| 1 | [#1](https://github.com/whyyagswhy/afterpeak/pull/1) · [Returning to High sensitivity in a selected area](./benchmarks/sensitivity.csv) | 50.744 ms | 1.061 ms | 47.82× | High | Low |
| 2 | [#3](https://github.com/whyyagswhy/afterpeak/pull/3) · [Longest gap in a timer during export](./benchmarks/export.csv) | 148.695 ms | 2.660 ms | 55.90× | High | Medium |
| 3 | [#4](https://github.com/whyyagswhy/afterpeak/pull/4) · [Restoring a previous area on Undo](./benchmarks/area-return.csv) | 9.118 ms | 0.0374 ms | 243.58× | High | Medium |
| 4 | [#5](https://github.com/whyyagswhy/afterpeak/pull/5) · [First switch to High in a selected area](./benchmarks/first-scan.csv) | 37.111 ms | 11.130 ms | 3.33× | Medium | Medium |
| 5 | [#2](https://github.com/whyyagswhy/afterpeak/pull/2) · [GPU time over 60 mostly identical frames](./benchmarks/held-frames.csv) | 62.905 ms | 1.946 ms | 32.32× | Medium | Low |

The times are medians. Each measurement links to a CSV with sample counts and 95th percentiles. If you sort by ratio alone, the order is #4, #3, #1, #2, #5. Each ratio measures a different operation. You can't add them up to get a speedup for the whole app.

## What you can see on screen

### Switching sensitivity

Both tests used a 918-frame recording. The first time you choose High, the scanner can skip groups of 16 points that have already settled. On a busy clip where the old scan could finish early, the new one took up to 0.114 ms longer.

Switch back to High and Afterpeak already has the times. It keeps at most three maps per movie, one for each sensitivity. That's why #1 ranks first. The time between choosing High in the menu and seeing the label change fell from 36.11 ms to 10.07 ms.

### Saving a PNG

The timer in the table asked the main queue to run a callback every 2 ms during a 4K Map export. The window test at the top of this page included the work AppKit does to answer a request. That's why the numbers differ.

Afterpeak saves one image at a time. If you quit, it waits for the write to finish. The smaller Interface example took 10.7% longer to save in Map view, up from 80.44 ms to 89.05 ms.

### Undoing an area selection

The 243.58× figure covers one step that used to cost about 9 ms. Afterpeak now keeps the geometry for up to two recent areas in 6.5 MiB of GPU memory, so it can often reuse a previous view.

On the Interface example, the time between pressing **⌘Z** and seeing the label change fell from 23.78 ms to 17.85 ms. Redo took about 1 ms longer.

### Playing a movie that holds still

The Subtle clip runs for two seconds and changes once. Afterpeak drew the relief twice across 60 frames. The table shows total GPU time at 1920 × 1200. The movie still takes two seconds to play.

[Relay](./examples/Relay.mov) needed 43 draws for 60 frames. Bloom and the moving 4K clip needed every draw.

## What to check when reviewing the code

The two low-risk changes (#1 and #2) reuse data we can compare directly. For the other three, check what happens when someone quits during a save (#3), how long Metal buffers stay alive (#4) and what happens when a color difference lands exactly on the tolerance (#5).

We ran the benchmarks before moving the code into this public repo. The five merged changes match the code we timed. We later named the SwiftUI state wrapper explicitly so the app would build with Command Line Tools.

## Test conditions

Bloom comes with the app. Relay is the two-second form animation. Interface shows an earlier Afterpeak window. The 918-frame recording predates the shorter 30 fps demo in this repo.

We tried 4K movies, a clip with 1,801 frames, files over the limits, repeated imports and a folder with 1,000 filenames already taken. We also blocked outbound connections and simulated slow or interrupted file delivery. Afterpeak has no accounts or remote database.

We ran Intel code under Rosetta. We haven't measured performance on older Macs, Intel hardware or a live network share.

[Run the tests](./build.md#develop-with-xcode) · [Read the guide](./guide.md)
