# typed: strict
# frozen_string_literal: true

cask "hubbub" do
  version "0.7.1"
  sha256 "e8ae4dc91418d7bb733183a6c90ca6e8b8f5ce70a688e2ffe98c7e4b74e3c550"

  url "https://github.com/janxelvrs/hubbub/releases/download/v#{version}/Hubbub-#{version}.dmg"
  name "Hubbub"
  desc "Private dictation that runs entirely on your device"
  homepage "https://github.com/janxelvrs/hubbub"

  auto_updates true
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
