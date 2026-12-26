# typed: strict
# frozen_string_literal: true

cask "hubbub" do
  version "0.6.0"
  sha256 "164ce96ee3a1ee29e46f0d66605da6d31b150d95726374800c2a06fa9a68baba"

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
