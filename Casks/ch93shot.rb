cask "ch93shot" do
  version "2.3.4"
  sha256 "29ac0a951de81e1e29d142b26aeccbe2ef58f478bdb6c049b2f98491b914fbb0"

  url "https://github.com/coreyhall93/ch93-shot/releases/download/v#{version}/CH93Shot-v#{version}.dmg"
  name "CH93Shot"
  desc "Native screenshots, recording, annotation, and editing from the menu bar"
  homepage "https://ch93shot.app/"

  auto_updates true
  depends_on macos: :ventura

  app "CH93Shot.app"
  binary "#{appdir}/CH93Shot.app/Contents/Helpers/ch93shot"

  # CH93Shot's Install button and install.sh link /usr/local/bin/ch93shot, which is
  # Homebrew's bin on Intel Macs, so the `binary` link would find it taken.
  # Drop a link there that points into an app's Helpers/ch93shot; leave anything else.
  preflight_steps do
    remove "bin/ch93shot", base: :homebrew_prefix, symlink_target_contains: ".app/Contents/Helpers/ch93shot"
  end

  zap trash: [
    "~/.config/ch93shot",
    "~/Library/Application Support/CH93Shot",
    "~/Library/HTTPStorages/com.coreyhall.ch93shot",
    "~/Library/Logs/CH93Shot",
    "~/Library/Preferences/com.coreyhall.ch93shot.plist",
  ]
end
