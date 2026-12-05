import SwiftUI
import AVFoundation

/// Écran d'ouverture : la vidéo 3D de la pièce d'or (Artlist) joue en plein écran, « BILLYGOLD »
/// apparaît, puis on entre dans l'app avec un zoom (dive). Toucher = passer.
/// La vidéo joue même en mode économie d'énergie ; seule l'option d'accessibilité « Réduire les animations »
/// la remplace par l'image fixe.
struct Lancement: View {
    var fini: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduire
    @State private var titre = false
    @State private var sortie = false
    @State private var dejaFini = false

    private static let video = Bundle.main.url(forResource: "lancement", withExtension: "mp4")
    private static let poster: UIImage? = Bundle.main.url(forResource: "lancement", withExtension: "jpg")
        .flatMap { try? Data(contentsOf: $0) }.flatMap(UIImage.init)

    var body: some View {
        ZStack {
            Color.black
            if let p = Self.poster {
                Image(uiImage: p).resizable().aspectRatio(contentMode: .fill)
            } else {
                FondOr()
                Text("Au").font(.system(size: 90, weight: .black, design: .rounded))
                    .foregroundStyle(Color(red: 0.24, green: 0.15, blue: 0))
                    .frame(width: 200, height: 200)
                    .background(Theme.degradeOr, in: RoundedRectangle(cornerRadius: 44, style: .continuous))
            }

            if !reduire, let url = Self.video {
                VideoFond(url: url, fini: terminer)
            }

            LinearGradient(colors: [.black.opacity(0.5), .clear, .clear, .black.opacity(0.8)],
                           startPoint: .top, endPoint: .bottom)

            VStack(spacing: 8) {
                Spacer()
                HStack(spacing: 0) {
                    Text("BILLY").foregroundStyle(.white)
                    Text("GOLD").foregroundStyle(Theme.or)
                }
                .font(.system(size: 42, weight: .heavy, design: .rounded))
                .tracking(titre ? 2 : 12)
                .opacity(titre ? 1 : 0)
                .shadow(color: .black.opacity(0.6), radius: 12)

                Text("Ton or, piloté au millimètre.")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.doux)
                    .opacity(titre ? 1 : 0)
                Spacer().frame(height: 72)
            }
        }
        .ignoresSafeArea()
        .scaleEffect(sortie ? 1.5 : 1)        // zoom « dive » en sortant
        .opacity(sortie ? 0 : 1)
        .contentShape(Rectangle())
        .onTapGesture { terminer() }
        .onAppear {
            withAnimation(.easeOut(duration: 0.9).delay(0.5)) { titre = true }
            let delai: Double = (reduire || Self.video == nil) ? 2.2 : 6.0
            DispatchQueue.main.asyncAfter(deadline: .now() + delai) { terminer() }
        }
    }

    /// Lance l'animation de sortie (zoom + fondu) une seule fois, puis rend la main à l'app.
    private func terminer() {
        guard !dejaFini else { return }
        dejaFini = true
        withAnimation(.easeIn(duration: 0.55)) { sortie = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { fini() }
    }
}

/// Lecteur vidéo plein écran, muet, sans commandes, qui prévient à la fin.
private struct VideoFond: UIViewRepresentable {
    let url: URL
    var fini: () -> Void
    func makeUIView(context: Context) -> VueVideo {
        let vue = VueVideo()
        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        vue.player = player
        vue.couche.videoGravity = .resizeAspectFill
        context.coordinator.obs = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { _ in fini() }
        player.play()
        return vue
    }
    func updateUIView(_ uiView: VueVideo, context: Context) {}
    func makeCoordinator() -> Coord { Coord() }
    final class Coord { var obs: NSObjectProtocol?; deinit { obs.map(NotificationCenter.default.removeObserver) } }
}

final class VueVideo: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var couche: AVPlayerLayer { layer as! AVPlayerLayer }
    var player: AVPlayer? {
        get { couche.player }
        set { couche.player = newValue }
    }
}
