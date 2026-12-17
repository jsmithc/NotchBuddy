cask "notchbuddy" do
  version "2.3.5"
  sha256 "ed38dbbc9db47557701fa236be71f057d831b58618df105ff2fe4fcd511553c4"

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
