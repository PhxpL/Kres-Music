cask "kresmusic" do
  version "1.3.0"
  sha256 "21bd64bf668eb3513223f8edb0352dfccebec3736062ece8810d2b09f22f96c4"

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
