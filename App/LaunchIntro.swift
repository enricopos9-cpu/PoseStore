import SwiftUI
import AVFoundation

private final class IntroSurface: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.videoGravity = bounds.height > bounds.width * 1.65 ? .resizeAspectFill : .resizeAspect
    }
}

private struct IntroVideo: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> IntroSurface {
        let surface = IntroSurface()
        surface.playerLayer.player = player
        return surface
    }

    func updateUIView(_ uiView: IntroSurface, context: Context) {}

    static func dismantleUIView(_ uiView: IntroSurface, coordinator: ()) {
        uiView.playerLayer.player?.pause()
        uiView.playerLayer.player = nil
    }
}

struct LaunchIntro: View {
    let finish: () -> Void
    @State private var player: AVPlayer?

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color(red: 0.02, green: 0.025, blue: 0.067).ignoresSafeArea()
            if let player {
                IntroVideo(player: player)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
                    .onReceive(NotificationCenter.default.publisher(
                        for: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem
                    )) { _ in finish() }
                    .onReceive(NotificationCenter.default.publisher(
                        for: AVPlayerItem.failedToPlayToEndTimeNotification, object: player.currentItem
                    )) { _ in finish() }
            }
            Button("Salta", action: finish)
                .foregroundStyle(.white).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 18).frame(minHeight: 44)
                .background(.black.opacity(0.55), in: Capsule())
                .padding(22).accessibilityIdentifier("skipIntro")
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .task {
            guard let url = Bundle.main.url(forResource: "PoseIntro", withExtension: "mp4") else {
                finish()
                return
            }
            let video = AVPlayer(url: url)
            video.isMuted = true
            video.actionAtItemEnd = .pause
            player = video
            video.play()
            // Never strand the user if the media decoder cannot start.
            do { try await Task.sleep(nanoseconds: 5_000_000_000) }
            catch { return }
            if !Task.isCancelled { finish() }
        }
        .onDisappear { player?.pause() }
    }
}
