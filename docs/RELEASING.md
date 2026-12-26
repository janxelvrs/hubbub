# Releasing

## Once

1. Install a **Developer ID Application** certificate.
2. Store the credentials for notarization in the keychain. The command asks for the Apple ID, the team ID, and an [app-specific password](https://support.apple.com/102654):

   ```bash
   xcrun notarytool store-credentials hubbub
   ```

3. For Homebrew, create a public repository named `homebrew-tap` and copy `packaging/homebrew/hubbub.rb` to `Casks/hubbub.rb`.

## Every release

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`.
2. Run `bin/release.sh`. It tests, signs, notarizes, and prints the checksum.
3. Tag the commit `v<version>` and attach the disk image to a GitHub release.
4. Update `version` and `sha256` in the tap.

People then install it with:

```bash
brew install --cask OWNER/tap/hubbub
```

Homebrew asks users to trust third-party taps.

## Official Homebrew

[homebrew-cask](https://docs.brew.sh/Package-Acceptance-Policy) normally accepts a project submitted by its owner once it has at least 90 forks, 90 watchers, or 225 stars, and is at least 30 days old. The app must pass Gatekeeper. Trials are fine if the same download can be unlocked.
