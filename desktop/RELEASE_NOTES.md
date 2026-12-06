Mac desktop update on top of 4.6.6 (Mac Catalyst, Apple Silicon).

## Fixes & audio improvements
- Fix crash when switching songs while the voices panel is visible (`gme_voice_name` null dereference during asynchronous track loading) and add defensive guards across voice/system control paths (including fixing a channel-name format string bug in OpenMPT)
- Upgrade NSFPlay's resampler from a Hamming moving average to a linear-phase Kaiser-windowed sinc FIR decimation filter, keeping audible highs flat and improving stopband alias rejection by ~60 dB
- Apply NSFPlay `Quality` slider changes live during playback without requiring a track reload

## Requirements
- Apple Silicon Mac (arm64)
- macOS that can run Mac Catalyst apps targeting iOS 15.5+

## Install
1. Open the DMG and drag **Modizer** to Applications.
2. This build is signed with Developer ID and notarized.

Official iOS Modizer remains [yoyofr/modizer](https://github.com/yoyofr/modizer).
