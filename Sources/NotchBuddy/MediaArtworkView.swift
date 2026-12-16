import SwiftUI

struct MediaArtworkView: View {
    let audio: AudioController
    var size: CGFloat = 24
    var body: some View {
        ZStack {
            if let image = audio.artworkImage {
                Image(nsImage: image).resizable().scaledToFill()
            } else if audio.track.isYouTube {
                Color(red: 0.98, green: 0.12, blue: 0.14)
                Image(systemName: "play.fill").font(.system(size: size * 0.38, weight: .bold)).foregroundStyle(.white)
            } else {
                LinearGradient(colors: audio.track.app == .music ? [.pink, .red] : audio.track.app == .spotify ? [.green, .mint] : [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: audio.track.app == .browser ? "play.rectangle.fill" : audio.track.app == .system ? "waveform" : "music.note")
                    .font(.system(size: size * 0.46, weight: .semibold)).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: max(4, size * 0.20), style: .continuous))
        .accessibilityLabel(audio.track.isYouTube ? "YouTube" : "\(audio.track.app.rawValue) artwork")
    }
}

struct WingMetrics {
    let notchWidth: CGFloat
    let leftContent: CGFloat
    let rightContent: CGFloat
    var left: CGFloat { leftContent > 0 ? leftContent + 33 : 12 }
    var right: CGFloat { rightContent > 0 ? rightContent + 33 : 12 }
    var width: CGFloat { notchWidth + left + right }
    var offset: CGFloat { (right - left) / 2 }
}
