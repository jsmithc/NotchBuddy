cask "notchbuddy" do
  version "2.3.14"
  sha256 "bf373b56846d5ac94f2858aea01885b10326ac0430b5af58ba66457e8eaf6736"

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
