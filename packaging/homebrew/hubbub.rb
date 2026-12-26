# Template for the Homebrew tap. Replace OWNER and sha256, see docs/RELEASING.md.
cask "hubbub" do
  version "0.5.1"
  sha256 "REPLACE_WITH_OUTPUT_OF_RELEASE_SCRIPT"

  url "https://github.com/OWNER/hubbub/releases/download/v#{version}/Hubbub-#{version}.dmg"
  name "Hubbub"
  desc "Private dictation that runs entirely on your device"
  homepage "https://github.com/OWNER/hubbub"

  depends_on arch: :arm64
  depends_on macos: ">= :sequoia"

  app "Hubbub.app"

  uninstall quit: "de.elvision-studios.hubbub"

  # The speech model is shared with other apps that use FluidAudio, so it stays.
  zap trash: [
    "~/Library/Application Support/Hubbub",
    "~/Library/Preferences/de.elvision-studios.hubbub.plist",
  ]
end
