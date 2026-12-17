import UIKit
import SwiftUI
import ComposeApp

struct ComposeView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        MainViewControllerKt.registerIosTrackSigner(provider: SwiftTrackSignerProvider())
        MainViewControllerKt.registerAudioTapAttacher(attacher: SwiftAudioTapAttacher())
        return MainViewControllerKt.MainViewController(factory: TaktFactory())
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

struct ContentView: View {
    var body: some View {
        ComposeView()
            .ignoresSafeArea()
    }
}

final class TaktFactory: NSObject, TaktMiniFactory {
    func create() -> UIViewController {
        let host = UIHostingController<TaktBar?>(rootView: nil)
        host.view.backgroundColor = .clear
        host.view.isOpaque = false
        return host
    }

    func render(controller: UIViewController, model: TaktModel) {
        guard let host = controller as? UIHostingController<TaktBar?> else { return }
        if let bar = host.rootView {
            bar.feed.model = model
        } else {
            host.rootView = TaktBar(feed: PlaybackFeed(model))
        }
    }
}

final class PlaybackFeed: ObservableObject {
    @Published var model: TaktModel
    init(_ model: TaktModel) { self.model = model }
}

struct TaktBar: View {
    @ObservedObject var feed: PlaybackFeed
    private var model: TaktModel { feed.model }
    @State private var expanded = false
    @State private var advanced = false
    @AppStorage("takt.originalOnly") private var originalOnly = false

    private var progress: Double {
        let value = model.fraction
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 12) {
                Button { expanded = true } label: {
                    artwork
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Открыть плеер")

                VStack(alignment: .leading, spacing: 2) {
                    Text(model.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(model.artist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { expanded = true }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(model.title), \(model.artist)")

                HStack(spacing: 0) {
                    Button { model.toggle() } label: {
                        Image(systemName: model.playing ? "pause.fill" : "play.fill")
                            .font(.title2)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.canToggle)
                    .accessibilityLabel(model.playing ? "Пауза" : "Воспроизвести")

                    Button { model.next() } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.title3)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.canSkip)
                    .accessibilityLabel("Следующий трек")
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.25))
                    Capsule()
                        .fill(Color.primary.opacity(0.6))
                        .frame(width: proxy.size.width * progress)
                }
            }
            .frame(height: 3)
            .accessibilityElement()
            .accessibilityLabel("Прогресс воспроизведения")
            .accessibilityValue("\(Int((progress * 100).rounded())) процентов")
        }
        .padding(.horizontal, 10)
        .frame(height: 68)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .fullScreenCover(isPresented: $expanded, onDismiss: {
            if advanced {
                advanced = false
                feed.model.expand()
            }
        }) {
            TaktPlayer(feed: feed) {
                advanced = true
                expanded = false
            }
        }
        .contextMenu {
            Button {
                originalOnly.toggle()
            } label: {
                Label("Предпочитать Explicit", systemImage: originalOnly ? "circle" : "checkmark.circle.fill")
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 20).onEnded { value in
                guard value.translation.height < -30,
                      abs(value.translation.height) > abs(value.translation.width) else { return }
                expanded = true
            }
        )
    }

    @ViewBuilder
    private var artwork: some View {
        if let url = URL(string: model.cover), url.scheme?.lowercased() == "https" {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    fallbackArtwork
                }
            }
        } else {
            fallbackArtwork
        }
    }

    private var fallbackArtwork: some View {
        ZStack {
            LinearGradient(
                colors: [.pink, .purple, .blue],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "music.note")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

struct TaktPlayer: View {
    @ObservedObject var feed: PlaybackFeed
    private var model: TaktModel { feed.model }
    let more: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var scrub: Double?

    private var accent: Color { .indigo }
    private var position: Double { min(max(scrub ?? model.fraction, 0), 1) }
    private func timeString(_ t: Double) -> String {
        guard t.isFinite, t > 0 else { return "0:00" }
        let s = Int(t.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
    private func control(_ symbol: String, _ label: String, _ size: CGFloat, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold)).frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
    private var cover: some View {
        ZStack {
            LinearGradient(colors: [accent.opacity(0.85), accent.opacity(0.35), .black.opacity(0.55)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            if let url = URL(string: model.largeCover), url.scheme == "https", url.host != nil {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase { image.resizable().scaledToFill() }
                    else { Image(systemName: "music.note").font(.system(size: 56, weight: .bold)).foregroundStyle(.white.opacity(0.85)) }
                }
            } else {
                Image(systemName: "music.note").font(.system(size: 56, weight: .bold)).foregroundStyle(.white.opacity(0.85))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
        .accessibilityLabel(Text("Обложка: \(model.title)"))
    }
    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 560
            let side = max(0, min(geo.size.width - 48, max(120, geo.size.height - 372), 340))
            ScrollView {
                VStack(spacing: compact ? 12 : 20) {
                    HStack {
                        control("chevron.down", "Свернуть", 18) { dismiss() }
                        Spacer()
                        Text("Сейчас играет").font(.headline)
                        Spacer()
                        control(model.liked ? "heart.fill" : "heart", "Избранное", 20) { model.like() }
                            .foregroundStyle(accent).disabled(!model.canLike)
                        Button(action: more) {
                            Image(systemName: "ellipsis").font(.system(size: 20, weight: .semibold)).frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Дополнительно"))
                    }
                    cover.frame(width: side, height: side)
                    VStack(spacing: 5) {
                        Text(model.title).font(.system(size: compact ? 22 : 27, weight: .bold))
                        Text(model.artist).font(.system(size: compact ? 15 : 18)).foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    VStack(spacing: 6) {
                        Slider(value: Binding(get: { position }, set: { scrub = $0 }),
                               onEditingChanged: { editing in
                                   if !editing {
                                       if let value = scrub { model.seek(value: value) }
                                       scrub = nil
                                   }
                               })
                        .tint(accent)
                        .disabled(model.seconds <= 0)
                        .accessibilityLabel(Text("Позиция"))
                        HStack {
                            Text(timeString(position * model.seconds))
                            Spacer()
                            Text(timeString(model.seconds))
                        }
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 36) {
                        control("backward.fill", "Предыдущий трек", 26) { model.previous() }.disabled(!model.canPrevious)
                        Button { model.toggle() } label: {
                            Image(systemName: model.playing ? "pause.fill" : "play.fill")
                                .font(.system(size: 32, weight: .semibold)).frame(width: 64, height: 64)
                        }
                        .buttonStyle(.plain)
                        .disabled(!model.canToggle)
                        .background(accent, in: Circle()).foregroundStyle(.white)
                        .accessibilityLabel(Text(model.playing ? "Пауза" : "Играть"))
                        control("forward.fill", "Следующий трек", 26) { model.next() }.disabled(!model.canSkip)
                    }
                    .padding(.top, 4)
                }
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: compact ? nil : geo.size.height)
            }
            .background(LinearGradient(colors: [accent.opacity(0.15), .clear], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        }
        .onChange(of: model.trackKey) { _ in scrub = nil }
    }
}
