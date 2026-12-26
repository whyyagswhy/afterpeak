# Build Afterpeak

For daily use, [the source installer](../README.md#install) is the shortest path. The app targets macOS 14 and later on a Metal-capable Mac. Use current Apple Command Line Tools or Xcode. Building the checked-in project needs no downloaded packages, signing team or online account.

## Install version 1.0.0

Download [Afterpeak-1.0.0-source.zip](https://github.com/whyyagswhy/afterpeak/releases/download/v1.0.0/Afterpeak-1.0.0-source.zip) and expand it. In Terminal, type `cd` followed by a space, drag the expanded folder into the window and press Return. Then run the following commands.

```sh
./script/install.sh
open ~/Applications/Afterpeak.app
```

The [installer](../script/install.sh) compiles an optimized build for the current architecture, adds the sample, shaders and icon, then signs and verifies the bundle locally. It needs write access only to the destination and the usual developer tool caches. You can choose another directory, for example `./script/install.sh ./build/Local`.

**This is a source distribution.** It does not include an Apple-notarized binary. A local signature verifies the bundle on your machine. It does not establish the identity of a distributor.

## Update or remove

Quit Afterpeak and move the previous app out of the way. Use a fresh release folder or run `git pull --ff-only` in an unmodified clone of the main branch. Run the installer again. It will stop if it finds a copy at the destination. To uninstall, remove the app you built. Recordings and exported images are separate files.

## Develop with Xcode

Open [Afterpeak.xcodeproj](../Afterpeak.xcodeproj), choose the **Afterpeak** scheme and **My Mac**, then press **⌘R**. The project signs locally. Leave the signing team empty. To use Terminal with full Xcode installed, run these from the repository root.

| Command | Result |
| --- | --- |
| `./script/build_and_run.sh` | Build Release and open a new copy. |
| `./script/build_and_run.sh --build-only` | Build, verify the app and print its path. |
| `./script/test.sh` | Run the full XCTest suite on a Mac with Metal. |
| `./script/test.sh --core` | Run the analysis, decoder, area, interaction and timeline tests without needing a Metal device. |
| `./script/check_install.sh` | Test installation and collision handling in an isolated build directory. |

The default Xcode release product is `build/Mac/Build/Products/Release/Afterpeak.app`. Set `DEVELOPER_DIR` for one command if your Xcode has a different name or location. The command-line installer and Xcode build use the same Swift sources and resources.

## Troubleshooting

**No compiler.** Run `xcode-select --install` and wait for the installation to finish. If the developer tools are old, update them for the installed macOS release.

**Missing Metal device.** The 3D renderer requires Metal. A hosted virtual machine can compile the app and run the core tests without providing a working graphics device.

**Movie cannot be read.** Download it to a local folder first. Check the [duration, frame and size limits](./guide.md#limits-and-privacy). Try a shorter selection in QuickTime Player if needed.

**Unexpected peak.** Check for a clock, pointer, flickering caret or compression noise near the end of the capture. Limit the selection to the area of interest and try Low sensitivity.
