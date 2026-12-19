# Timer (BreakTimer)

A tiny floating break timer, stopwatch and clock for macOS. Always on top, menu bar
icon, no external dependencies — a single Swift file with AppKit.

## Features

- Floating borderless timer window on top of all windows and Spaces (presets: 1, 2, 5, 30, 60 min).
- Stopwatch with pause/reset and auto-reset after stopping.
- Mini mode showing only time and date (184×77). Double-click to expand; `⌃` button to collapse.
- Synthesized bell chime on finish (11 rings ≈ 30 s); click the window to silence.
- Transparent "digits only" background or solid panel.
- Menu bar icon (☕): pause/resume, collapse, durations, stopwatch, sound, transparent background,
  launch at login, quit.
- Remembers window position, duration, mode and sound settings across launches.
- Stays within screen bounds; universal binary (Apple Silicon + Intel), macOS 13+.

## Install

Download `dist/Таймер.app.zip` from this repository, unpack and move `Таймер.app` to Applications.
Unsigned/not notarized local builds may need **Right click → Open** on first launch.

## Build

Requires macOS 13+ and Xcode Command Line Tools.

```sh
./build.sh   # builds universal dist/Таймер.app and dist/Таймер.app.zip
```

## Support

The project is free and open source. If you'd like to support development, you can donate via Boosty: **[boosty.to/BreakTimer](https://boosty.to/BreakTimer)**.

## License

MIT — see [LICENSE](LICENSE).
