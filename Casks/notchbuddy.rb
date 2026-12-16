cask "notchbuddy" do
  version "2.0.1"
  sha256 "3ed5d3335903df81aebbe2dfc1ad924a305f31ecf3ce846c4123a0c883d84026"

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
