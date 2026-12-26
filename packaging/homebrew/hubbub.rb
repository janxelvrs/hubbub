cask "hubbub" do
  version "0.5.2"
  sha256 "2058ab9d4de23d2d643bd2a039d062c252a068e07aaabe2dde18e4c6d490e66d"

  url "https://github.com/janxelvrs/hubbub/releases/download/v#{version}/Hubbub-#{version}.dmg"
  name "Hubbub"
  desc "Private dictation that runs entirely on your device"
  homepage "https://github.com/janxelvrs/hubbub"

  depends_on arch: :arm64
  depends_on macos: :sequoia

  app "Hubbub.app"

  uninstall quit: "de.elvision-studios.hubbub"

  # The speech model is shared with other apps that use FluidAudio, so it stays.
  zap trash: [
    "~/Library/Application Support/Hubbub",
    "~/Library/Preferences/de.elvision-studios.hubbub.plist",
  ]
end
