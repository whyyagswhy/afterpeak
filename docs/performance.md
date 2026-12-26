# Performance results

The export change had the clearest effect on the running app. While a PNG was saving, the median longest interval between window replies dropped from **103.09 ms to 10.12 ms** over 96 saves across eight launches. Completing a 4K Map export still took about 149 ms.

Each pull request below isolates **one** change against [the same baseline](https://github.com/whyyagswhy/afterpeak/commit/769c2c16915d532d3eb3f7804f065d91e43e8c08). The rank weighs time saved on an ordinary interaction, how often it occurs, repeatability and risk. The ratios describe different operations. They cannot be added or treated as an overall speedup.

| Rank | Change and measurement | Before | After | Ratio | Win | Risk |
| ---: | --- | ---: | ---: | ---: | --- | --- |
| 1 | [#1 Repeat High](https://github.com/whyyagswhy/afterpeak/pull/1) · [focused area](./benchmarks/sensitivity.csv) | 50.744 ms | 1.061 ms | 47.82× | High | Low |
| 2 | [#3 Export](https://github.com/whyyagswhy/afterpeak/pull/3) · [longest main-queue timer gap](./benchmarks/export.csv) | 148.695 ms | 2.660 ms | 55.90× | High | Medium |
| 3 | [#4 Undo area](https://github.com/whyyagswhy/afterpeak/pull/4) · [scene installation](./benchmarks/area-return.csv) | 9.118 ms | 0.0374 ms | 243.58× | High | Medium |
| 4 | [#5 First High](https://github.com/whyyagswhy/afterpeak/pull/5) · [focused area](./benchmarks/first-scan.csv) | 37.111 ms | 11.130 ms | 3.33× | Medium | Medium |
| 5 | [#2 Held frames](https://github.com/whyyagswhy/afterpeak/pull/2) · [GPU work over 60 frames](./benchmarks/held-frames.csv) | 62.905 ms | 1.946 ms | 32.32× | Medium | Low |

By ratio, the order is **#4, #3, #1, #2, #5**. By risk, **#1** and **#2** have a small, bounded state change. **#3**, **#4** and **#5** need additional review for write lifetime, GPU buffer lifetime and exact threshold behaviour respectively.

## How to read the results

These are medians from paired local measurements on one Apple M4 Mac. The tables link to CSVs with sample counts and tail times. The app and tests were moved into a clean publication repository after the measurements. The five merged runtime changes match the measured implementation. A later change selects the SwiftUI state property wrapper explicitly so the app also builds with Command Line Tools.

**Sensitivity.** Both rows use the same 918-frame capture. The first scan can skip groups of settled inputs. A repeat visit reuses the measurement. Each movie keeps at most three full timing maps. The on-screen menu-to-label time on a repeat fell from 36.11 to 10.07 ms. A dense input that exits early took up to 0.114 ms longer in a follow-up.

**Export.** The table uses a timer requesting a callback every 2 ms during a 4K Map export. The window replies above include additional AppKit work. A smaller Interface Map finished 10.7% slower. The app accepts one export at a time and waits on quit.

**Undo.** Two inactive areas share at most 6.5 MiB of cached geometry. Restoring a recent selection avoids a rebuild. Measured from shortcut to visible label, Undo went from 23.78 to 17.85 ms. Redo was about 1 ms slower in the same test.

**Held frames.** The GPU row measures the sum of command durations at 1920 × 1200 across a clip with one subtle change. There were two distinct draws. The fully moving clips kept every draw. The movie still plays at its recorded speed.

## Inputs and limits

Bloom is the built-in sample. Relay is the [two-second form animation](./examples/Relay.mov). Interface is a capture of an earlier Afterpeak window. The 918-frame benchmark predates the smaller 30 fps demo in this repository. They have different frame counts.

Pressure checks included 4K media, 1,801 frames, over-limit input, repeated imports, delayed and interrupted file delivery, outbound networking denied and 1,000 occupied output names. There is no account backend or hosted database. A delayed file provider is only a stand-in for a slow volume. Intel code ran through translation on Apple silicon. Performance on physical older Macs and remote shares remains unverified.

[Run the correctness tests](./build.md#develop-with-xcode) · [Read the guide](./guide.md)
