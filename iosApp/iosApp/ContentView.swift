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

struct TaktBar: View {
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
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(height: 68)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .fullScreenCover(isPresented: $expanded, onDismiss: {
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
                    VStack(spacing: 5) {
                        Text(model.title).font(.system(size: compact ? 22 : 27, weight: .bold))
                        Text(model.artist).font(.system(size: compact ? 15 : 18)).foregroundStyle(.secondary)
                    }
                    .lineLimit(2)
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
            .background(LinearGradient(colors: [accent.opacity(0.15), .clear], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        }
        .onChange(of: model.trackKey) { _ in scrub = nil }
    }
}
struct WaveBanner: View {
    let playing: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            ZStack(alignment: .leading) {
                LinearGradient(
                    colors: [Color(red: 0.09, green: 0.05, blue: 0.20), Color(red: 0.17, green: 0.10, blue: 0.34), Color(red: 0.29, green: 0.16, blue: 0.66), Color(red: 0.22, green: 0.18, blue: 0.85)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                Canvas { ctx, size in
                    let palette: [Color] = [Color(red: 1.0, green: 0.48, blue: 0.46), Color(red: 1.0, green: 0.62, blue: 0.55), Color(red: 0.80, green: 0.66, blue: 1.0), Color(red: 0.66, green: 0.52, blue: 1.0)]
                    let left = size.width * 0.30
                    let span = max(1,size.width * 0.70)
                    let mid = size.height * 0.5
                    for layer in 0..<44 {
                        let f = CGFloat(layer)
                        let amp = 54.0 + f * 0.25
                        let freq = 1.12 + f * 0.008
                        let phase = f * 0.045
                        let yBase = mid
                        var path = Path()
                        var x = left
                        while x <= size.width + 6.0 {
                            let t = (x - left) / span
                            let envelope = sin(.pi * min(max(t, 0.0), 1.0))
                            let y = yBase + (sin(t * freq * 2.0 * .pi + phase) * amp + (f-21) * 0.75) * envelope + 9 * sin(t * 5.0 * .pi + phase) * t
                            if x == left { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                            x += 3.0
                        }
                        let c = palette[layer / 11]
                        let style = StrokeStyle(lineWidth: 0.78, lineCap: .round)
                        ctx.stroke(path, with: .color(c.opacity(0.016)), style: StrokeStyle(lineWidth: 9.0, lineCap: .round, lineJoin: .round))
                        ctx.stroke(path, with: .color(c.opacity(0.88)), style: style)
                    }
                }
                .allowsHitTesting(false)

                LinearGradient(
                    colors: [Color(red: 0.07, green: 0.04, blue: 0.16), Color(red: 0.07, green: 0.04, blue: 0.16).opacity(0.75), .clear],
                    startPoint: .leading, endPoint: .trailing
                )
                .allowsHitTesting(false)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Моя волна")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.white)
                    Text("Персональная")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.72))
                    Spacer(minLength: 0)
                    ZStack {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 46, height: 46)
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(Color(red: 0.20, green: 0.10, blue: 0.42))
                            .offset(x: playing ? 0 : 1.5)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
            }
            .frame(maxWidth: .infinity)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(height: 168)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}




final class TaktNavigation: ObservableObject {
    @Published var tab = 0
    @Published var query = ""
}

struct TaktHome: View {
    let model: TaktHomeModel
    let feed: PlaybackFeed
    @ObservedObject var navigation: TaktNavigation
    @FocusState private var typing: Bool
    private var tab: Int { navigation.tab }
    private var query: String { navigation.query }
    private let tabs = [("Главная", "house.fill"), ("Медиатека", "square.stack.fill"), ("Подборки", "square.grid.2x2.fill"), ("Поиск", "magnifyingglass")]

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch tab {
                    case 0: home
                    case 1: library
                    case 2: TaktDiscover(model: model)
                        .onAppear { if model.shelves.isEmpty && !model.busy { model.reload() } }
                    default: search
                    }
                }.padding(.horizontal, 18).padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .id(tab)
            .clipped()
            VStack(spacing: 8) {
                if model.player.hasTrack && !typing {
                    TaktBar(feed: feed)
                        .padding(.horizontal, 12)
                }
                tabBar
            }
            .padding(.top, 8)
            .fixedSize(horizontal: false, vertical: true)
        }
        .background(Color(.systemGroupedBackground))
        .tint(.indigo)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 4) {
            Text(tabs[tab].0)
                .font(.system(size: 30, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            Button { model.settings() } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title2)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Настройки")
            Menu {
                Button("Синхронизация устройств") { model.devices() }
                Button("Настроить волну") { model.player.themes() }
                Button("Обновить подборки") { model.reload() }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.title2)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Дополнительно")
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: 14) {
            WaveBanner(playing: model.playing, toggle: { model.wave() })
            if model.songs.isEmpty { library } else { Text("Для вас").font(.title2.bold()) }
            ForEach(model.songs, id: \.key) { song in
                Button { song.play() } label: {
                    HStack(spacing: 12) {
                        cover(song.cover).frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(song.title).font(.body.weight(.medium)).lineLimit(1)
                            Text(song.artist).font(.caption).foregroundColor(.secondary).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "play.fill").foregroundColor(.accentColor)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(song.title), \(song.artist), воспроизвести")
            }
        }
    }

    private var library: some View {
        VStack(spacing: 10) {
            row("heart.fill", "Любимые", "Собранные вами треки") { model.likes() }
            row("clock.arrow.circlepath", "История", "Недавно прослушанное") { model.history() }
            row("arrow.down.circle.fill", "Загрузки", "Сохранённое для офлайна") { model.downloads() }
            row("music.note.list", "Плейлисты и файлы", "Яндекс Музыка и локальная музыка") { model.library() }
            row("arrow.triangle.2.circlepath", "Синхронизация", "Связать устройства") { model.devices() }
        }
    }

    private func row(_ icon: String, _ title: String, _ subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title3).frame(width: 44, height: 44)
                    .background(Color.accentColor.opacity(0.15)).clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium)); Text(subtitle).font(.caption).foregroundColor(.secondary)
                }
                Spacer(); Image(systemName: "chevron.right").font(.footnote).foregroundColor(.secondary)
            }.padding(12).background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain).accessibilityLabel(title)
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TextField("Треки, исполнители", text: $navigation.query)
                    .focused($typing)
                    .textFieldStyle(.roundedBorder).submitLabel(.search)
                    .onSubmit { let t = query.trimmingCharacters(in: .whitespacesAndNewlines); if !t.isEmpty { model.search(query: t) } }
                if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("Найти") { model.search(query: query.trimmingCharacters(in: .whitespacesAndNewlines)) }
                        .buttonStyle(.borderedProminent).fixedSize()
                }
            }
            Text("Введите название или исполнителя и нажмите «Найти»").font(.footnote).foregroundColor(.secondary)
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { i in
                Button { typing = false; navigation.tab = i } label: {
                    VStack(spacing: 2) {
                        Image(systemName: tabs[i].1)
                            .font(.system(size: 20))
                            .lineLimit(1)
                            .frame(height: 22)
                        Text(tabs[i].0)
                            .font(.caption2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundColor(i == tab ? .accentColor : .secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tabs[i].0)
                .accessibilityAddTraits(i == tab ? .isSelected : [])
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .background(.thinMaterial)
        .overlay(Divider(), alignment: .top)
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
                .tint(.indigo)
                .onAppear { focusTrack(proxy) }
                .onChange(of: model.target) { _ in focusTrack(proxy) }
            }
        }
        .onChange(of: model.title) { _ in finishSelection() }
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
    private var placeholder: some View {
        ZStack {
            Color.gray.opacity(0.15)
            Image(systemName: "music.note").foregroundColor(.secondary)
        }
        .frame(width: 48, height: 48).clipped()
    }
    @ViewBuilder private func cover(_ path: String) -> some View {
        if let url = URL(string: path), url.scheme == "https" {
            AsyncImage(url: url) { phase in
                if let image = phase.image { image.resizable().scaledToFill() } else { placeholder }
            }.frame(width: 48, height: 48).clipped()
        } else { placeholder }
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
                            .foregroundColor(.indigo)
                    }
                    cover(e.cover).clipShape(RoundedRectangle(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.title).font(.body).fontWeight(e.active ? .semibold : .regular)
                            .foregroundColor(e.active ? .indigo : .primary).lineLimit(1)
                        Text(e.subtitle).font(.caption).foregroundColor(.secondary).lineLimit(1)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if !selecting && e.isSong {
                Menu {
                    Button(e.liked ? "Убрать из любимых" : "В любимые", action: { e.favorite() })
                    Button("В очередь", action: { e.enqueue() })
                    if !e.local { Button("Скачать", action: { e.download() }) }
                    ForEach(Array(e.artists.enumerated()), id: \.offset) { _, artist in
                        Menu(artist.name) {
                            Button("Открыть исполнителя") { artist.browse() }
                            Button("Волна по исполнителю") { artist.wave() }
                        }
                    }
                    Button("Управление треком") { e.manage() }
                    Button("Добавить в плейлист", action: { e.add() })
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
                    .buttonStyle(.plain).foregroundColor(.indigo)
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

    private func cardView(_ card: TaktCard) -> some View {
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
