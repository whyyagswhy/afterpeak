# Build Afterpeak

For the latest code, follow the [Terminal instructions](../README.md#install). For version 1.0.0, use the ZIP below.

You'll need a Mac with Metal running macOS 14 or later. Install Apple's current Command Line Tools or Xcode. You can build the app without a developer account or any extra packages.

## Install version 1.0.0

1. Download [Afterpeak-1.0.0-source.zip](https://github.com/whyyagswhy/afterpeak/releases/download/v1.0.0/Afterpeak-1.0.0-source.zip) and double-click it in Finder.
2. Open Terminal. Type `cd` and a space, drag the folder you just unpacked into Terminal, then press Return.
3. Run these commands to build and open the app.

```sh
./script/install.sh
open ~/Applications/Afterpeak.app
```

The [installer](../script/install.sh) builds for the processor in your Mac. It packs the icon, Bloom and the Metal shaders into `Afterpeak.app`, then signs and checks your copy locally. That signature lets you verify the bundle on your Mac. It doesn't identify a publisher. This release doesn't include a notarized app.

To choose where the app goes, pass a folder to the script. For example, `./script/install.sh ./build/Local` keeps it in the project. The installer writes to that folder and the usual developer tool caches.

## Update or remove

Quit Afterpeak and move the old copy out of `~/Applications`. The installer always stops if it finds an app with the same name.

If you used a ZIP, unpack a fresh copy. If you cloned the repository and haven't made local changes, run `git pull --ff-only` on `main`. Run the installer again. Once you've tried the new version, you can discard the old one.

To uninstall, move `Afterpeak.app` to the Trash. Your movies and any PNGs you saved are separate files.

## Develop with Xcode

Open [Afterpeak.xcodeproj](../Afterpeak.xcodeproj). Choose the **Afterpeak** scheme and **My Mac**, leave the signing team blank and press **⌘R**.

You can also run the following commands in the project folder with full Xcode installed. If your copy of Xcode has a different name or location, set `DEVELOPER_DIR` for that command.

| Command | What it does |
| --- | --- |
| `./script/build_and_run.sh` | Build the Release version and open it in a new process. |
| `./script/build_and_run.sh --build-only` | Build the app, verify its signature and print its path. |
| `./script/test.sh` | Run all the tests on a Mac with Metal. |
| `./script/test.sh --core` | Test the decoder, timing and selections without a Metal device. |
| `./script/check_install.sh` | Install in a temporary folder and check that a second run leaves the first copy alone. |

Xcode and the installer use the same source and resources. The build script puts the Release copy in `build/Mac/Build/Products/Release/Afterpeak.app`.

## Troubleshooting

| If you see this | Try this |
| --- | --- |
| Terminal can't find the compiler | Run `xcode-select --install` and let it finish. If you already have the tools, check for an update for your version of macOS. |
| The 3D view won't open in a virtual machine | Run `./script/test.sh --core` there. To see the relief, run the app on a Mac with Metal. |
| A movie won't open | Download a local copy and check its [length and dimensions](./guide.md#limits-and-privacy). You can trim a long clip in QuickTime Player. |
| The wrong spot seems to be the peak | Look for a clock, mouse pointer or blinking cursor. Draw a box around the part you care about. Try Low sensitivity if the recording looks grainy. |
