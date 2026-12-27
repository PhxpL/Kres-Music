cask "kresmusic" do
  version "1.3.0"
  sha256 "a18b12bad7eeb4785a5a6248b38b16685290293c13cd47cf237a8bb9da1e5e8b"

  url "https://github.com/PhxpL/Kres-Music/releases/download/v#{version}/KresMusic.dmg"
  name "KresMusic"
  desc "Open-source native macOS player for YouTube Music with synced lyrics"
  homepage "https://phxpl.github.io/Kres-Music/"

  depends_on arch: :arm64
  depends_on macos: ">= :tahoe"

  app "KresMusic.app"

  zap trash: [
    "~/Library/Application Support/KresMusic",
    "~/Library/Preferences/com.kresmusic.player.plist",
  ]
end
