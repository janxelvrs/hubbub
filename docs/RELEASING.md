# Releasing

## Once

1. Install a **Developer ID Application** certificate.
2. Store the credentials for notarization in the keychain. The command asks for the Apple ID, the team ID, and an [app-specific password](https://support.apple.com/102654):

   ```bash
   xcrun notarytool store-credentials hubbub
   ```

3. Updates are signed with a private key from the login keychain (`Private key for signing Sparkle updates`). Its public half is `SUPublicEDKey` in `Resources/Info.plist`. Keep a backup of the private key in a password manager and never commit it.

## Every release

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`.
2. Run `bin/release.sh`. It tests, signs, notarizes, writes the update list `build/appcast.xml`, and prints the checksum.
3. Tag the commit `v<version>` and attach the disk image **and `appcast.xml`** to a GitHub release. Installed copies read the list from the latest release, so without it they find no updates.
4. Update `version` and `sha256` in `packaging/homebrew/hubbub.rb` and copy the file to `Casks/` in [homebrew-tap](https://github.com/janxelvrs/homebrew-tap).

People then install it with:

```bash
brew install --cask janxelvrs/tap/hubbub
```

## Official Homebrew

[homebrew-cask](https://docs.brew.sh/Package-Acceptance-Policy) normally accepts a project submitted by its owner once it has at least 90 forks, 90 watchers, or 225 stars, and is at least 30 days old. The app must pass Gatekeeper. Trials are fine if the same download can be unlocked.
