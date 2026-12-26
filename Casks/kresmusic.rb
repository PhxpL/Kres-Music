cask "kresmusic" do
  version "1.3.0"
  sha256 "a79fd076f75a6e6e79de05d79f699143d6fbd240cda69aa2ccb5c6543a7ce8ce"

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
