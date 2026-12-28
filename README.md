<p align="center"><img src="docs/images/icon.png" width="128" alt="Hubbub icon"></p>
<h1 align="center">Hubbub</h1>
<p align="center">Tap a key, talk, and your words appear wherever you are typing.<br>Fast, private dictation for the Mac. No account, no cloud, no setup.</p>

<p align="center"><img src="docs/images/overlay.png" width="560" alt="Live preview while speaking"></p>

## Why Hubbub

- **Nothing to configure.** One good speech model, sensible defaults, and a panel with the few settings you need every day.
- **Private.** Audio is processed on your Mac, kept in memory only, and never saved. The network is only used to download the speech model once and to look for updates.
- **Fast.** A short sentence takes about 0.05 seconds to transcribe on an M3 Pro.
- **Small.** The app is about 8 MB. The speech model adds about 460 MB.
- **It learns.** Fix the same name twice and Hubbub gets it right from then on. Once is enough if the name is already in your dictionary, and regular words need one more time. A tiny note tells you when something was learned. Change it back and Hubbub forgets it.
- **The right microphone.** It never records from virtual devices or from your iPhone, and it skips the built-in microphone when the lid is closed.

## Use it

| | |
|---|---|
| **Tap** right Command | Start, tap again to stop |
| **Hold** right Command | Record while you hold |
| **Esc** twice | Cancel |

The text is pasted at the cursor, and your clipboard is restored afterwards. You can pick another key in the settings.

<p align="center">
  <img src="docs/images/panel.png" width="300" alt="Menu bar panel">
</p>
<p align="center">
  <img src="docs/images/dictionary.png" width="640" alt="Dictionary with vocabulary and replacements">
</p>

## Requirements

- Mac with Apple silicon
- macOS 15 or later
- Permission for **Microphone** (to hear you) and **Accessibility** (to notice the key, insert text, and learn from your corrections)

Hubbub understands the 25 European languages of [Parakeet TDT 0.6b v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) and detects the language on its own. The interface is in English.

## Install

1. Download the latest **Hubbub-….dmg** from [Releases](https://github.com/janxelvrs/hubbub/releases/latest).
2. Open it and drag Hubbub to Applications.
3. Start Hubbub. A short guide walks you through both permissions, the download of the speech model, and a first dictation.

Or with [Homebrew](https://brew.sh):

```bash
brew install --cask janxelvrs/tap/hubbub
```

The app is signed and notarized by Apple.

## Build it yourself

You need Xcode 26 or later.

```bash
bin/install.sh
```

This builds the app, moves it to `/Applications`, and starts it.

Without an Apple Development certificate the app is signed ad hoc. It works, but macOS then asks for the Accessibility permission again after every build.

## How it works

```
key press → Recorder → Transcriber → TextPipeline → Paster → EditWatcher
            16 kHz     Parakeet      fillers,       Cmd+V    learns from
            in memory  on device     replacements            your edits
```

| Where | What |
|---|---|
| `DictationController.swift` | Connects all the steps, start here |
| `TriggerLogic.swift` | Tap, hold, and cancel, as pure logic |
| `Microphone.swift` | Which microphone records |
| `TextPipeline.swift` | Filler words, replacements, paragraphs |
| `Learning/` | Finds corrections and turns them into replacements |
| `UI/` | Settings window and menu bar panel |

Your data is in `~/Library/Application Support/Hubbub`: the dictionary (`dictionary.json`), the text history (`history.sqlite`), and pending corrections (`learning.json`, word pairs only).

## Contribute

Ideas, bug reports, and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains how, and [ROADMAP.md](ROADMAP.md) lists what is planned and where help is wanted.

## License

[GPL-3.0](LICENSE). Hubbub uses [FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache 2.0) and [Sparkle](https://sparkle-project.org) (MIT), and downloads NVIDIA's Parakeet TDT 0.6b v3 model ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)).
