# OC FanCurve

[한국어](README.md) · **English** · [日本語](README.ja.md)

A menu bar app that adjusts your MacBook's fan smoothly with temperature, cooling earlier and harder than macOS does.

- Ignores momentary spikes; speeds up briskly and slows down gently.
- Modes: Auto (macOS), Quiet, Balance, Cool, Max
- Quitting the app hands the fan back to macOS.
- English, Korean and Japanese, following the system language.

> **Only tested on a 13" M1 MacBook Pro (MacBookPro17,1) with macOS 27.** Other models may not work.
> This tool controls your fan directly. Use it at your own risk.

## Install

    curl -fsSL https://raw.githubusercontent.com/jshsakura/oc-fancurve/main/scripts/get.sh | bash

It asks for an administrator password to install the daemon that controls the fan.
The app is not notarized by Apple, so macOS may block a zip downloaded with a browser.

Uninstall:

    curl -fsSL https://raw.githubusercontent.com/jshsakura/oc-fancurve/main/scripts/uninstall.sh | bash

## Updates

The app checks GitHub releases once a day. When there is a new version, a button appears at the bottom left of the panel.
A password is only needed when the daemon changed.

## Safety

- The fan goes back to macOS immediately when you quit, and within about 15 seconds if the app dies.
- The same happens on sleep, when the daemon stops, and on sensor errors.
- The target never leaves the minimum to maximum range reported by the SMC.

See the [Korean README](README.md) for development notes.
