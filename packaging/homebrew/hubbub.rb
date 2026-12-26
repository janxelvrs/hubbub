cask "hubbub" do
  version "0.5.1"
  sha256 "a468627f405aa54e3103e9a9983543d7ddaed1c271060ae0eb36add3b714ba4d"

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
