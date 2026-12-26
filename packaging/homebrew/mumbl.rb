# Template for the Homebrew tap. Replace OWNER and sha256, see docs/RELEASING.md.
cask "mumbl" do
  version "0.4.0"
  sha256 "REPLACE_WITH_OUTPUT_OF_RELEASE_SCRIPT"

  url "https://github.com/OWNER/mumbl/releases/download/v#{version}/Mumbl-#{version}.dmg"
  name "Mumbl"
  desc "Private dictation that runs entirely on your device"
  homepage "https://github.com/OWNER/mumbl"

  depends_on arch: :arm64
  depends_on macos: ">= :sequoia"

  app "Mumbl.app"

  uninstall quit: "de.elvision-studios.mumbl"

  # The speech model is shared with other apps that use FluidAudio, so it stays.
  zap trash: [
    "~/Library/Application Support/Mumbl",
    "~/Library/Preferences/de.elvision-studios.mumbl.plist",
  ]
end
