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
        host.rootView = TaktBar(model: model)
    }
}

struct TaktBar: View {
    let model: TaktModel
    @AppStorage("takt.originalOnly") private var originalOnly = false

    private var progress: Double {
        let value = model.fraction
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 12) {
                Button { model.expand() } label: {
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
                .onTapGesture { model.expand() }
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
                model.expand()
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
