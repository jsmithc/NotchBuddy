cask "notchbuddy" do
  version "2.2.3"
  sha256 "c49244ad8b217b2f44d20af07fff1fe0fa57132facb85d39d8c5d312ec14341e"

  url "https://github.com/jsmithc/NotchBuddy/releases/download/v#{version}/NotchBuddy-macOS.zip"
  name "NotchBuddy"
  desc "Customizable Dynamic Island workspace for notched MacBooks"
  homepage "https://github.com/jsmithc/NotchBuddy"

  depends_on macos: ">= :sonoma"

  app "NotchBuddy.app"

  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-dr", "com.apple.quarantine", "#{appdir}/NotchBuddy.app"],
                   must_succeed: false
  end

  zap trash: [
    "~/Library/Preferences/local.notchbuddy.app.plist",
  ]
end
