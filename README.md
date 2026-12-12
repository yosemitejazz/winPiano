# winPiano

A simple piano for Windows. Play it with your computer keyboard, your mouse, or a MIDI keyboard.

winPiano is a Windows port of [macPiano](https://github.com/yosemitejazz/macPiano), which was made by Leaf Company. It's a for-fun project and isn't actively maintained.

## Download

Get it from [Releases](https://github.com/yosemitejazz/winPiano/releases):

- **winPiano-x.y.z-x64.msix / -arm64.msix**: installs like a Store app. It's signed with a self-signed certificate, so first install `winPiano.cer` (also in Releases) into **Local Machine > Trusted People**.
- **winPiano-x.y.z-x64.zip / -arm64.zip**: portable. Unzip anywhere and run `winPiano.exe`.

Requires Windows 10 1809 or later, and the [Windows App Runtime 1.8](https://learn.microsoft.com/windows/apps/windows-app-sdk/downloads) (the portable version asks to install it if it's missing).

## Play

The keys follow Logic Pro's Musical Typing layout:

| Key | Does |
| --- | --- |
| A W S E D F T G Y H U J K O L P ; ' | Notes, from C up to the F an octave above |
| Z / X | Octave down / up |
| C / V | Velocity down / up |
| 1 / 2 | Pitch bend down / up (hold) |
| Space or Tab | Sustain pedal (hold) |
| Ctrl+. | Reset Input (releases every note) |
| Ctrl+, | Settings |

- Click and drag across the keys for a glissando.
- The Sustain button locks the pedal down.
- MIDI keyboards work too: notes, velocity, pitch wheel, sustain pedal and program change.
- About, Settings and Reset Input are also in the window menu (right-click the title bar).

## Features

- A built-in General MIDI sound ([GeneralUser GS](https://www.schristiancollins.com/generaluser), played with FluidSynth), the Microsoft GS Wavetable Synth, or any .sf2 soundfont, with a searchable instrument list
- Pitch bend range of 1 or 2 semitones
- Transpose up to 12 semitones either way, A4 tuning from 400 to 480 Hz
- Chord display in jazz notation
- Scale mode: 38 scales, the home row plays only the notes of the scale
- Light, dark or follow the system; middle C as C3 or C4; flats or sharps

## Build

winPiano is written in Swift with WinUI 3 (Windows App SDK 1.8), using [swift-winrt](https://github.com/thebrowsercompany/swift-winrt).

You need Swift 6.4 for Windows and Visual Studio 2022's C++ build tools with the Windows 11 SDK.

```powershell
Scripts\generate-bindings.ps1     # once: downloads the WinRT metadata and generates the Swift bindings
swift build                       # debug build
swift test                        # tests
Scripts\package.ps1               # release builds, MSIX and portable zips for x64 and ARM64
```

## License

MIT. FluidSynth and the libraries it uses are under their own licenses; see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
