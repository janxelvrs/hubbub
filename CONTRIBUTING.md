# Contributing

Thanks for helping. Small, focused changes are easiest to review.

## Before you start

- **Bug?** Open an issue with your macOS version, Mac model, and the app you dictated into.
- **Bigger idea?** Open an issue first, so nobody builds something that does not fit. [ROADMAP.md](ROADMAP.md) shows the direction.

## Develop

```bash
swift test        # run the tests
bin/install.sh    # build, install, and start the app
```

Two checks help without the interface:

```bash
/Applications/Hubbub.app/Contents/MacOS/Hubbub --transcribe file.wav
/Applications/Hubbub.app/Contents/MacOS/Hubbub --test-microphone
```

The second one records for two seconds and prints levels only.

## Guidelines

- Keep it simple. A new setting needs a good reason, a sensible default is better.
- Nothing leaves the Mac. No telemetry, no network calls apart from the model download.
- Put decisions into pure logic with tests, as in `TriggerLogic` or `MicrophoneChoice`.
- Use made-up names in tests and issues, never real dictations.
- Do not copy code from other dictation apps.

## License of contributions

Hubbub is published under the [GPL-3.0](LICENSE). By opening a pull request you confirm that you wrote the change yourself or may submit it, and that it is published under this license. You also allow the project owner to distribute it as part of Hubbub under other terms, for example in the Mac App Store. You keep the copyright to your work.
