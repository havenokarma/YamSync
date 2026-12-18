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
    private let navigation = TaktNavigation()

    func createPreferences() -> UIViewController {
        UIHostingController<TaktPreferences?>(rootView: nil)
    }

    func renderPreferences(controller: UIViewController, model: TaktPreferencesModel) {
        guard let host = controller as? UIHostingController<TaktPreferences?> else { return }
        let style: UIUserInterfaceStyle = model.dark ? .dark : .light
        if host.overrideUserInterfaceStyle != style { host.overrideUserInterfaceStyle = style }
        if let root = host.rootView {
            root.feed.model = model
        } else {
            host.rootView = TaktPreferences(feed: PreferencesFeed(model))
        }
    }

    func createCollection() -> UIViewController {
        UIHostingController<TaktCollection?>(rootView: nil)
    }

    func renderCollection(controller: UIViewController, model: TaktCollectionModel) {
        guard let host = controller as? UIHostingController<TaktCollection?> else { return }
        let style: UIUserInterfaceStyle = model.dark ? .dark : .light
        if host.overrideUserInterfaceStyle != style { host.overrideUserInterfaceStyle = style }
        if host.rootView?.model !== model { host.rootView = TaktCollection(model: model) }
    }

    func createHome() -> UIViewController {
        UIHostingController<TaktHome?>(rootView: nil)
    }

    func renderHome(controller: UIViewController, model: TaktHomeModel) {
        guard let host = controller as? UIHostingController<TaktHome?> else { return }
        let style: UIUserInterfaceStyle = model.dark ? .dark : .light
        if host.overrideUserInterfaceStyle != style { host.overrideUserInterfaceStyle = style }
        let feed = host.rootView?.feed ?? PlaybackFeed(model.player)
        feed.model = model.player
        host.rootView = TaktHome(model: model, feed: feed, navigation: navigation)
    }

    func create() -> UIViewController {
        let host = UIHostingController<TaktBar?>(rootView: nil)
        // The separate UIKit view in lists cannot blur the Compose surface behind it.
        host.view.backgroundColor = .systemBackground
        host.view.isOpaque = true
        return host
    }

    func render(controller: UIViewController, model: TaktModel) {
        guard let host = controller as? UIHostingController<TaktBar?> else { return }
        let style: UIUserInterfaceStyle = model.dark ? .dark : .light
        if host.overrideUserInterfaceStyle != style { host.overrideUserInterfaceStyle = style }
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

private struct PlayerSurface: ViewModifier {
    let accessory: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if accessory {
            content.padding(.horizontal, 12)
        } else {
            content
                .frame(height: 68)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.primary.opacity(0.09), lineWidth: 0.5))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: .black.opacity(0.09), radius: 8, y: 3)
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}

struct TaktBar: View {
    var accessory = false
    @ObservedObject var feed: PlaybackFeed
    private var model: TaktModel { feed.model }
    @State private var expanded = false
    @State private var afterDismiss: (() -> Void)?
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
                        Image(systemName: "forward.fill")
                            .font(.title3)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.canSkip)
                    .accessibilityLabel("Следующий трек")
                }
            }

            if !accessory {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.secondary.opacity(0.25))
                        Capsule()
                            .fill(Color(takt: model.tintCode))
                            .frame(width: proxy.size.width * progress)
                    }
                }
                .frame(height: 3)
                .accessibilityElement()
                .accessibilityLabel("Прогресс воспроизведения")
                .accessibilityValue("\(Int((progress * 100).rounded())) процентов")
            }
        }
        .padding(.horizontal, 10)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .modifier(PlayerSurface(accessory: accessory))
        .sheet(isPresented: $expanded, onDismiss: {
            let action = afterDismiss
            afterDismiss = nil
            action?()
        }) {
            TaktPlayer(feed: feed) { action in
                afterDismiss = action
                expanded = false
            }
            .preferredColorScheme(feed.model.dark ? .dark : .light)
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
    let present: (@escaping () -> Void) -> Void
    @State private var volume: Double?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrub: Double?

    private var accent: Color { Color(takt: model.tintCode) }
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
            let compact = geo.size.height < 700 || geo.size.width < 375
            let side = max(0, min(geo.size.width - 48, max(120, geo.size.height - (compact ? 456 : 540)), 340))
            ScrollView {
                VStack(spacing: compact ? 12 : 20) {
                    HStack(spacing: 4) {
                        control("chevron.down", "Свернуть", 18) { dismiss() }
                        Spacer()
                        Text("Сейчас играет").font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer()
                        control(model.liked ? "heart.fill" : "heart", "Избранное", 20) { model.like() }
                            .foregroundStyle(accent).disabled(!model.canLike)
                        Menu {
                            Button("Информация о треке") { present { model.info() } }
                            Button("Добавить в плейлист") { present { model.add() } }
                            if model.canSave {
                                Button(model.saved ? "Управлять загрузкой" : "Скачать") { present { model.save() } }
                            }
                            Button("Поделиться") { present { model.share() } }
                            if !model.artists.isEmpty {
                                Menu("Исполнители") {
                                    ForEach(Array(model.artists.enumerated()), id: \.offset) { _, artist in
                                        Button(artist.name) { present { artist.browse() } }
                                    }
                                }
                            }
                            Button("Настроить волну") { present { model.themes() } }
                            Button("Вернуть мою волну") { present { model.resetWave() } }
                            Button("Управление треком") { present { model.manage() } }
                        } label: {
                            Image(systemName: "ellipsis").font(.system(size: 20, weight: .semibold)).frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Дополнительно"))
                    }
                    cover.frame(width: side, height: side)
                        .scaleEffect(reduceMotion || model.playing ? 1 : 0.88)
                        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.82), value: model.playing)
                    VStack(spacing: 5) {
                        Text(model.title).font(compact ? .title2.bold() : .title.bold())
                        Text(model.artist).font(compact ? .subheadline : .body).foregroundStyle(.secondary)
                    }
                    .lineLimit(2)
                    .minimumScaleFactor(0.84)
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
                    HStack(spacing: compact ? 22 : 36) {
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
                    HStack(spacing: 12) {
                        Image(systemName: "speaker.fill")
                        Slider(value: Binding(get: { volume ?? model.volume }, set: { volume = $0 }),
                               in: 0...1, onEditingChanged: { editing in
                            if !editing, let value = volume { model.setVolume(value: value); volume = nil }
                        }).accessibilityLabel("Громкость")
                        Image(systemName: "speaker.wave.3.fill")
                    }.foregroundColor(.secondary).tint(accent)
                    HStack {
                        control("shuffle", "Перемешать", 18) { model.shuffle() }
                            .foregroundColor(model.shuffled ? accent : .secondary)
                        Spacer()
                        control("quote.bubble", "Текст песни", 20) { present { model.lyrics() } }
                        Spacer()
                        control("slider.horizontal.3", "Эквалайзер", 20) { present { model.equalizer() } }
                        Spacer()
                        control("list.bullet", "Очередь", 20) { present { model.queue() } }
                    }
                }
                .padding(compact ? 16 : 24)
                .frame(maxWidth: .infinity, minHeight: compact ? nil : geo.size.height)
            }
            .background {
                ZStack {
                    Color(.systemBackground)
                    if let imageURL = URL(string: model.largeCover), imageURL.scheme == "https" {
                        AsyncImage(url: imageURL) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill().blur(radius: 56).opacity(0.28)
                            }
                        }
                    }
                    LinearGradient(colors: [accent.opacity(0.14), Color(.systemBackground).opacity(0.94)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped().ignoresSafeArea().accessibilityHidden(true)
            }
        }
        .onChange(of: model.trackKey) { _ in scrub = nil }
    }
}

struct TaktSignal: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let rect = Path(CGRect(origin: .zero, size: size))
            let plum = Color(red: 0.125, green: 0.025, blue: 0.16)
            let ink = Color(red: 0.04, green: 0.02, blue: 0.12)
            context.fill(rect, with: .linearGradient(Gradient(colors: [plum, ink]), startPoint: .zero,
                                                      endPoint: CGPoint(x: w, y: h)))
            let bloom = CGPoint(x: w * 0.82, y: h * 0.32)
            context.fill(rect, with: .radialGradient(Gradient(colors: [.pink.opacity(0.52), .purple.opacity(0.28), .clear]),
                                                     center: bloom, startRadius: 0, endRadius: w * 0.71))
            let spectrum = Gradient(colors: [.purple.opacity(0.1), .pink, .orange, Color(red: 1, green: 0.83, blue: 0.55), .pink, .purple])
            let light = GraphicsContext.Shading.linearGradient(spectrum, startPoint: CGPoint(x: w * 0.18, y: h),
                                                              endPoint: CGPoint(x: w * 1.08, y: h * 0.1))
            for i in 0...68 {
                let t = CGFloat(i) / 68
                var path = Path()
                path.move(to: CGPoint(x: -10, y: h * (0.32 + t * 0.53)))
                path.addCurve(to: CGPoint(x: w * 0.39, y: h * (0.67 - t * 0.12)),
                              control1: CGPoint(x: w * 0.15, y: h * (0.03 + t * 1.04)),
                              control2: CGPoint(x: w * 0.28, y: h * (1.03 - t * 0.63)))
                path.addCurve(to: CGPoint(x: w * (0.74 + t * 0.035), y: h * (0.12 + t * 0.68)),
                              control1: CGPoint(x: w * 0.53, y: h * (0.21 + t * 0.72)),
                              control2: CGPoint(x: w * 0.59, y: h * (-0.05 + t * 1.16)))
                path.addCurve(to: CGPoint(x: w * 1.15, y: h * (0.26 + t * 0.56)),
                              control1: CGPoint(x: w * 0.89, y: h * (0.29 + t * 0.20)),
                              control2: CGPoint(x: w * 0.93, y: h * (0.91 - t * 1.09)))
                context.stroke(path, with: light, lineWidth: 0.65)
            }
            context.fill(rect, with: .linearGradient(Gradient(colors: [plum, plum.opacity(0.96), .clear]),
                                                     startPoint: .zero, endPoint: CGPoint(x: w * 0.76, y: 0)))
        }
    }
}

struct WaveBanner: View {
    let playing: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            VStack(alignment: .leading, spacing: 8) {
                Label("ТАКТ", systemImage: "waveform")
                    .font(.caption.bold())
                Spacer(minLength: 32)
                Text("Моя волна")
                    .font(.title.bold()).lineLimit(1).minimumScaleFactor(0.7)
                Label(playing ? "Пауза" : "Слушать", systemImage: playing ? "pause.fill" : "play.fill")
                    .font(.subheadline.bold()).padding(.horizontal, 18)
                    .frame(minHeight: 44).background(.white, in: Capsule())
                    .foregroundColor(.black)
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, minHeight: 148, alignment: .leading)
            .padding(20)
            .background(TaktSignal().accessibilityHidden(true))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playing ? "Приостановить мою волну" : "Слушать мою волну")
    }
}

final class TaktNavigation: ObservableObject {
    @Published var tab = 0
    @Published var query = ""
    @Published var recent: [String] = []

    func remember(_ text: String) {
        recent.removeAll { $0.caseInsensitiveCompare(text) == .orderedSame }
        recent.insert(text, at: 0)
        recent = Array(recent.prefix(6))
    }
}

struct TaktHome: View {
    let model: TaktHomeModel
    let feed: PlaybackFeed
    @ObservedObject var navigation: TaktNavigation
    @FocusState private var typing: Bool
    private var accent: Color { Color(takt: model.player.tintCode) }
    private var query: String { navigation.query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var librarySymbol: String {
        if #available(iOS 26, *) { return "music.note.square.stack.fill" }
        return "square.stack.fill"
    }
    private var tabs: [(String, String)] { [("Главная", "house.fill"), ("Медиатека", librarySymbol),
                        ("Подборки", "square.grid.2x2.fill"), ("Поиск", "magnifyingglass")] }

    @ViewBuilder var body: some View {
        if #available(iOS 26.1, *) {
            tabContent.tabViewBottomAccessory(isEnabled: model.player.hasTrack && !typing) {
                TaktBar(accessory: true, feed: feed)
            }
        } else {
            tabContent
        }
    }

    private var tabContent: some View {
        TabView(selection: $navigation.tab) {
            ForEach(tabs.indices, id: \.self) { index in
                page(index)
                    .tabItem { Label(tabs[index].0, systemImage: tabs[index].1) }
                    .tag(index)
            }
        }
        .onChange(of: navigation.tab) { _ in typing = false }
        .tint(accent)
    }

    private func page(_ index: Int) -> some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch index {
                    case 0: home
                    case 1: library
                    case 2: TaktDiscover(model: model)
                        .onAppear { if model.shelves.isEmpty && !model.busy { model.reload() } }
                    default: search
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(tabs[index].0)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if index == 0 || index == 2 {
                        Menu {
                            Button { model.player.themes() } label: { Label("Настроить волну", systemImage: "waveform") }
                            Button { model.reload() } label: { Label("Обновить подборки", systemImage: "arrow.clockwise") }
                        } label: { Image(systemName: "ellipsis") }
                        .accessibilityLabel("Действия")
                    }
                    Button { typing = false; model.settings() } label: { Image(systemName: "gearshape.fill") }
                        .accessibilityLabel("Настройки")
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if #unavailable(iOS 26.1), model.player.hasTrack && !(typing && index == 3) {
                    TaktBar(feed: feed).padding(.horizontal, 12).padding(.vertical, 6)
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    @ViewBuilder private var home: some View {
        WaveBanner(playing: model.playing, toggle: { model.wave() })
        if !model.songs.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Новые треки").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                ForEach(model.songs, id: \.key) { song in
                    Button { song.play() } label: {
                        HStack(spacing: 12) {
                            cover(song.cover).frame(width: 56, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(song.title).font(.body.weight(.medium)).lineLimit(1)
                                Text(song.artist).font(.subheadline).foregroundColor(.secondary).lineLimit(1)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "play.fill").font(.footnote).foregroundColor(accent)
                                .frame(width: 32, height: 32).background(accent.opacity(0.12), in: Circle())
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityElement(children: .combine)
                        .accessibilityLabel("\(song.title), \(song.artist), воспроизвести")
                }
            }
        }
        if let shelf = model.shelves.first {
            HStack {
                Text(shelf.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Все") { navigation.tab = 2 }.frame(minWidth: 44, minHeight: 44)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(shelf.cards.prefix(8), id: \.key) { card in
                        TaktDiscover(model: model).cardView(card).frame(width: 148)
                    }
                }
            }
        } else if model.songs.isEmpty { library }
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: 18) {
            Button { model.likes() } label: {
                HStack(spacing: 16) {
                    Image(systemName: "heart.fill").font(.largeTitle).foregroundColor(.white)
                        .frame(width: 74, height: 74)
                        .background(LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Любимые").font(.title3.bold())
                        Text("Вся коллекция").font(.subheadline).foregroundColor(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }.padding(16).background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }.buttonStyle(.plain)
            VStack(spacing: 0) {
                row("clock", "История") { model.history() }
                Divider().padding(.leading, 60)
                row("arrow.down.circle", "Загрузки") { model.downloads() }
                Divider().padding(.leading, 60)
                row("music.note.list", "Плейлисты и файлы") { model.library() }
                Divider().padding(.leading, 60)
                row("arrow.triangle.2.circlepath", "Синхронизация") { model.devices() }
            }.background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func row(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(accent).frame(width: 32)
                    .accessibilityHidden(true)
                Text(title).font(.body).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
            }.padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 54).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func submit(_ value: String) {
        guard !value.isEmpty else { return }
        typing = false
        navigation.query = value
        navigation.remember(value)
        model.search(query: value)
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).padding(.leading, 12)
                TextField("Трек, альбом, исполнитель", text: $navigation.query)
                    .focused($typing).textFieldStyle(.plain).submitLabel(.search)
                    .onSubmit { submit(query) }
                if !navigation.query.isEmpty {
                    Button { navigation.query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary).frame(width: 44, height: 44)
                    }.accessibilityLabel("Очистить запрос")
                }
            }.frame(minHeight: 48).background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            if !query.isEmpty {
                Button { submit(query) } label: {
                    Label("Найти «\(query)»", systemImage: "arrow.up.right").lineLimit(2)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
            if !navigation.recent.isEmpty {
                HStack {
                    Text("Недавние").font(.title2.bold())
                    Spacer()
                    Button("Очистить") { navigation.recent = [] }.font(.subheadline).frame(minHeight: 44)
                }
                ForEach(navigation.recent, id: \.self) { item in
                    Button { submit(item) } label: {
                        Label(item, systemImage: "clock").lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }.buttonStyle(.plain)
                }
            } else if query.isEmpty {
                Text("Быстрый доступ").font(.title2.bold())
                row("heart", "Любимые") { typing = false; model.likes() }
                row("clock", "История") { typing = false; model.history() }
                row("square.grid.2x2", "Подборки") { navigation.tab = 2 }
            }
        }
    }

    @ViewBuilder private func cover(_ s: String) -> some View {
        if let u = URL(string: s), u.scheme == "https" {
            AsyncImage(url: u) { phase in
                if let img = phase.image { img.resizable().scaledToFill() } else { gradient }
            }.clipShape(RoundedRectangle(cornerRadius: 10))
        } else { gradient.clipShape(RoundedRectangle(cornerRadius: 10)) }
    }

    private var gradient: some View {
        LinearGradient(colors: [.accentColor.opacity(0.7), .purple.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct TaktCollection: View {
    let model: TaktCollectionModel
    private var accent: Color { Color(takt: model.tintCode) }
    @State private var selecting = false
    @State private var selected = Set<String>()

    private func finishSelection() {
        selecting = false
        selected.removeAll()
    }

    private func source(_ title: String, _ key: String) -> some View {
        Button { model.source(name: key) } label: {
            if model.sourceName == key { Label(title, systemImage: "checkmark") }
            else { Text(title) }
        }
    }

    @ViewBuilder private var commands: some View {
        if model.search {
            source("Яндекс Музыка", "YANDEX")
            if model.youtube { source("YouTube Music", "YOUTUBE") }
            if model.soundCloud { source("SoundCloud", "SOUNDCLOUD") }
            source("На устройстве", "LOCAL")
        }
        if model.sortable {
            Menu("Сортировка · " + model.sortLabel) {
                Button("По умолчанию") { model.sort(field: "DEFAULT") }
                Button("По названию") { model.sort(field: "TITLE") }
                Button("По исполнителю") { model.sort(field: "ARTIST") }
            }
        }
        if model.more { Button("Загрузить весь список") { model.loadAll() } }
        if model.canRefresh { Button("Обновить") { model.refresh() } }
        if !model.downloading && model.canDownload && !model.rows.isEmpty {
            Button("Выбрать треки") { selecting = true }
            Button("Скачать все") { model.downloadAll() }
        }
        if model.canDelete { Button("Удалить плейлист", role: .destructive) { model.deletePlaylist() } }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.downloading {
                HStack(spacing: 10) {
                    ProgressView().scaleEffect(0.8)
                    Text(model.downloadLabel).font(.caption).lineLimit(1)
                    Spacer(minLength: 0)
                    Button("Отменить") { model.cancelDownload() }.font(.caption).frame(minHeight: 44)
                }.padding(.horizontal, 16)
            }
            ScrollViewReader { proxy in
                List {
                    if model.rows.isEmpty {
                        emptyState.listRowSeparator(.hidden)
                    } else {
                        ForEach(model.rows, id: \.key) { e in
                            row(e).listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 8))
                        }
                        if model.more { footer.listRowSeparator(.hidden) }
                    }
                }
                .listStyle(.plain)
                .padding(.bottom, 8)
                .id(model.title)
                .tint(accent)
                .onAppear { focusTrack(proxy) }
                .onChange(of: model.target) { _ in focusTrack(proxy) }
            }
        }
        .onChange(of: model.title) { _ in finishSelection() }
        .accessibilityAction(.escape) { if selecting { finishSelection() } else { model.back() } }
        .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { gesture in
            if gesture.startLocation.x < 24 && gesture.translation.width > 84 &&
                abs(gesture.translation.height) < gesture.translation.width * 0.6 {
                if selecting { finishSelection() } else { model.back() }
            }
        })
    }

    private func focusTrack(_ proxy: ScrollViewProxy) {
        if !model.target.isEmpty {
            proxy.scrollTo(model.target, anchor: .center)
            model.scrolled()
        }
    }
    private var header: some View {
        HStack(spacing: 2) {
            if selecting {
                Button("Отмена") { finishSelection() }.frame(minHeight: 44)
                Spacer()
                Button("Скачать (\(selected.count))") {
                    model.downloadSelection(keys: Array(selected))
                    finishSelection()
                }.disabled(selected.isEmpty).frame(minHeight: 44)
            } else {
                Button(action: { model.back() }) {
                    Image(systemName: "chevron.left").font(.body.weight(.semibold))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Назад")
                Text(model.title).font(.headline).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if model.search || model.sortable {
                    Menu { commands } label: {
                        Image(systemName: "ellipsis").font(.body.weight(.semibold))
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(model.search ? "Источник поиска" : "Все действия")
                }
            }
        }.padding(.horizontal, 6).frame(minHeight: 44)
    }
    private var emptyState: some View {
        Group {
            if model.loading { ProgressView("Загрузка…") }
            else {
                VStack(spacing: 8) {
                    Image(systemName: "music.note").font(.title2).foregroundColor(.secondary)
                    Text("Список пуст").font(.subheadline).foregroundColor(.secondary)
                }
            }
        }.frame(maxWidth: .infinity).padding(.vertical, 48)
    }
    private func placeholder(_ entry: TaktEntry) -> some View {
        let icon: String
        switch entry.key.split(separator: ":").first {
        case "artist": icon = "person.fill"
        case "playlist": icon = "music.note.list"
        case "wave": icon = "waveform"
        case "album": icon = "opticaldisc"
        default: icon = "music.note"
        }
        return ZStack {
            LinearGradient(colors: [accent.opacity(0.28), accent.opacity(0.09)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: icon).foregroundColor(accent)
        }
        .frame(width: 48, height: 48).clipped()
    }
    @ViewBuilder private func cover(_ entry: TaktEntry) -> some View {
        if let url = URL(string: entry.cover), url.scheme == "https" {
            AsyncImage(url: url) { phase in
                if let image = phase.image { image.resizable().scaledToFill() } else { placeholder(entry) }
            }.frame(width: 48, height: 48).clipped()
        } else { placeholder(entry) }
    }
    private func row(_ e: TaktEntry) -> some View {
        HStack(spacing: 6) {
            Button(action: {
                if selecting {
                    if !selected.insert(e.key).inserted { selected.remove(e.key) }
                } else { e.openItem() }
            }) {
                HStack(spacing: 10) {
                    if selecting {
                        Image(systemName: selected.contains(e.key) ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(accent)
                    }
                    cover(e).clipShape(RoundedRectangle(cornerRadius: e.key.hasPrefix("artist:") ? 24 : 9))
                        .overlay {
                            if e.active {
                                RoundedRectangle(cornerRadius: 9).fill(.black.opacity(0.48))
                                Image(systemName: "waveform").foregroundColor(.white)
                            }
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.title).font(.body).fontWeight(e.active ? .semibold : .regular)
                            .foregroundColor(e.active ? accent : .primary).lineLimit(1)
                        Text(e.subtitle).font(.caption).foregroundColor(.secondary).lineLimit(1)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if !selecting && e.isSong {
                Menu {
                    Button { e.favorite() } label: { Label(e.liked ? "Убрать из любимых" : "В любимые", systemImage: e.liked ? "heart.slash" : "heart") }
                    Button { e.enqueue() } label: { Label("В очередь", systemImage: "text.append") }
                    if !e.local { Button { e.download() } label: { Label("Скачать", systemImage: "arrow.down.circle") } }
                    ForEach(Array(e.artists.enumerated()), id: \.offset) { _, artist in
                        Menu(artist.name) {
                            Button("Открыть исполнителя") { artist.browse() }
                            Button("Волна по исполнителю") { artist.wave() }
                        }
                    }
                    Button("Управление треком") { e.manage() }
                    Button { e.add() } label: { Label("Добавить в плейлист", systemImage: "music.note.list") }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Ещё")
            } else if !selecting {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                    .foregroundColor(.secondary).frame(width: 44, height: 44).accessibilityHidden(true)
            }
        }
    }
    private var footer: some View {
        HStack {
            Spacer()
            if model.loading { ProgressView() }
            else {
                Button("Загрузить ещё", action: { model.nextPage() })
                    .buttonStyle(.plain).foregroundColor(accent)
            }
            Spacer()
        }.frame(minHeight: 44)
        .onAppear { if !model.loading { model.nextPage() } }
    }
}

struct TaktDiscover: View {
    let model: TaktHomeModel
    @State private var expanded: Set<String> = []
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if model.busy {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 16)
            }
            if !model.busy && model.shelves.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "music.note.list").font(.system(size: 34, weight: .semibold)).foregroundColor(.secondary)
                    Text("Пока ничего нет").font(.headline)
                    Text("Попробуйте обновить раздел").font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
                    Button(action: { model.reload() }) {
                        Text("Обновить").font(.subheadline.weight(.semibold)).padding(.horizontal, 18).padding(.vertical, 9)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 28)
            } else {
                ForEach(model.shelves, id: \.key) { shelf in shelfView(shelf) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func shelfView(_ shelf: TaktShelf) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(shelf.title).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 8)
                if shelf.cards.count > 4 {
                    Button(action: { toggle(shelf.key) }) {
                        Text(expanded.contains(shelf.key) ? "Свернуть" : "Все").font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(expanded.contains(shelf.key) ? "Свернуть раздел" : "Показать все")
                }
            }
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(visibleCards(shelf), id: \.key) { card in cardView(card) }
            }
        }
    }

    fileprivate func cardView(_ card: TaktCard) -> some View {
        Button(action: { card.playOrOpen() }) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    LinearGradient(colors: gradientColors(for: card.key), startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: symbol(for: card.key)).font(.system(size: 30, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.9))
                }
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    AsyncImage(url: coverURL(card.cover)) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() } else { Color.clear }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                Text(card.title).font(.subheadline.weight(.semibold)).foregroundColor(.primary).lineLimit(2).multilineTextAlignment(.leading).minimumScaleFactor(0.85)
                Text(card.subtitle).font(.caption).foregroundColor(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(card.title), \(card.subtitle)")
        .accessibilityHint("Воспроизвести или открыть")
    }

    private func visibleCards(_ shelf: TaktShelf) -> [TaktCard] { expanded.contains(shelf.key) ? shelf.cards : Array(shelf.cards.prefix(4)) }
    private func toggle(_ key: String) { if expanded.contains(key) { expanded.remove(key) } else { expanded.insert(key) } }
    private func coverURL(_ value: String) -> URL? { value.hasPrefix("https://") ? URL(string: value) : nil }
    private func seed(for key: String) -> Int { abs(key.unicodeScalars.reduce(0) { $0 + Int($1.value) }) }

    private func symbol(for key: String) -> String {
        let names = ["music.note", "music.mic", "headphones", "music.note.list"]
        return names[seed(for: key) % names.count]
    }

    private func gradientColors(for key: String) -> [Color] {
        let h = Double((seed(for: key) * 137) % 360) / 360
        return [Color(hue: h, saturation: 0.72, brightness: 0.88), Color(hue: (h + 0.18).truncatingRemainder(dividingBy: 1), saturation: 0.78, brightness: 0.62)]
    }
}
// CI-only Swift cache probe
