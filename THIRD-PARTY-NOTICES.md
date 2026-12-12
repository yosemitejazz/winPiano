# Third-party notices

winPiano ships with these libraries, unmodified, as separate DLLs next to `winPiano.exe`. Each keeps its own license.

| Library | Version | License | Source |
| --- | --- | --- | --- |
| FluidSynth | 2.6.3 | LGPL 2.1 (see `Vendor/FluidSynth/LICENSE.txt`) | https://github.com/FluidSynth/fluidsynth |
| libsndfile | bundled with FluidSynth 2.6.3 | LGPL 2.1 | https://github.com/libsndfile/libsndfile |
| SDL 3 | bundled with FluidSynth 2.6.3 | zlib | https://github.com/libsdl-org/SDL |
| FLAC, libogg, libvorbis, Opus (ARM64 build) | bundled with FluidSynth 2.6.3 | BSD-3-Clause | https://xiph.org |
| GeneralUser GS (the built-in sound) | 2.0.3 | GeneralUser GS license (see `Vendor/GeneralUser-GS/LICENSE.txt`); by S. Christian Collins | https://www.schristiancollins.com/generaluser |
| Windows App SDK bootstrapper | 1.8 | Microsoft Software License Terms (distributable code) | https://github.com/microsoft/WindowsAppSDK |

FluidSynth is loaded at run time, so you can replace `libfluidsynth-3.dll` with your own build of FluidSynth 2.x.

The Swift bindings in `Sources/CWinRT`, `Sources/UWP`, `Sources/WindowsFoundation`, `Sources/WinAppSDK` and `Sources/WinUI` are generated with [swift-winrt](https://github.com/thebrowsercompany/swift-winrt) (BSD-3-Clause), and the files copied from [swift-winui](https://github.com/thebrowsercompany/swift-winui) and [swift-windowsappsdk](https://github.com/thebrowsercompany/swift-windowsappsdk) are under BSD-3-Clause.
