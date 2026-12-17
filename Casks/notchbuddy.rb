cask "notchbuddy" do
  version "2.3.8"
  sha256 "2dadcdaed7b314779b5cb110880282d5b6e58c0cfb90c3cc50b187b6d4772ba7"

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
