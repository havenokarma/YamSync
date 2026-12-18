import SwiftUI
import ComposeApp

extension Color {
    init(takt code: Int32) {
        let bits = UInt32(bitPattern: code)
        self.init(red: Double((bits >> 16) & 255) / 255,
                  green: Double((bits >> 8) & 255) / 255,
                  blue: Double(bits & 255) / 255)
    }
}

struct TaktBadge: View {
    let symbol: String
    let color: Color
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 19, weight: .medium))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(LinearGradient(colors: [color, color.opacity(0.90)], startPoint: .top, endPoint: .bottom))
            .overlay(LinearGradient(colors: [.white.opacity(0.16), .clear, .black.opacity(0.10)],
                                    startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
    }
}

final class PreferencesFeed: ObservableObject {
    @Published var model: TaktPreferencesModel
    init(_ model: TaktPreferencesModel) { self.model = model }
}

struct TaktPreferences: View {
    @ObservedObject var feed: PreferencesFeed
    private var model: TaktPreferencesModel { feed.model }
    @AppStorage("takt.originalOnly") private var originalOnly = false

    var body: some View {
        NavigationView {
            List {
                Section {
                    detail("Account", model.signedIn ? "Яндекс Музыка" : "Войти в Яндекс", "person.crop.circle.fill", .red,
                           model.signedIn ? (model.plus ? "Плюс активен" : "Аккаунт подключён") : "Подключить медиатеку")
                }
                Section("Прослушивание") {
                    page(.audio, "speaker.wave.2.fill", .pink)
                    page(.wave, "waveform", .purple)
                    page(.downloads, "arrow.down.circle.fill", .blue)
                    Toggle(isOn: Binding(get: { !originalOnly }, set: { originalOnly = !$0 })) {
                        label("Предпочитать Explicit", "e.square.fill", .orange)
                    }
                }
                Section("Приложение") {
                    page(.appearance, "paintpalette.fill", .indigo)
                    detail("Home", "Главная", "house.fill", .orange)
                    page(.network, "globe", .teal)
                    detail("Addons", "Дополнения", "puzzlepiece.fill", .green)
                }
                Section {
                    detail("Statistics", "Статистика и вкус", "chart.bar.fill", .purple)
                    detail("Diagnostics", "Диагностика", "stethoscope", .gray)
                    detail("Support", "Поддержать проект", "heart.fill", .pink)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Настройки")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { model.close() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .tint(Color(takt: model.tintCode))
    }

    private func label(_ name: String, _ symbol: String, _ color: Color, _ subtitle: String? = nil) -> some View {
        HStack(spacing: 12) {
            TaktBadge(symbol: symbol, color: color)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.body).foregroundColor(.primary)
                if let subtitle = subtitle { Text(subtitle).font(.subheadline).foregroundColor(.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }.frame(minHeight: 44).contentShape(Rectangle())
    }

    private func page(_ item: PreferencePage, _ symbol: String, _ color: Color) -> some View {
        NavigationLink(destination: TaktPreferenceDetail(feed: feed, page: item)) {
            label(item.rawValue, symbol, color)
        }
    }

    private func detail(_ key: String, _ title: String, _ symbol: String, _ color: Color, _ subtitle: String? = nil) -> some View {
        Button { model.details(key: key) } label: {
            HStack {
                label(title, symbol, color, subtitle)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

private enum PreferencePage: String {
    case audio = "Звук", wave = "Моя волна", downloads = "Загрузки"
    case appearance = "Оформление", network = "Источники"
}

private struct TaktPreferenceDetail: View {
    @ObservedObject var feed: PreferencesFeed
    let page: PreferencePage
    private var model: TaktPreferencesModel { feed.model }

    var body: some View {
        Form {
            switch page {
            case .audio:
                Section {
                    Toggle("Выравнивать громкость", isOn: Binding(get: { model.normalized }, set: { model.normalize(enabled: $0) }))
                    Stepper(value: Binding(get: { Int(model.fadeSeconds) }, set: { model.fade(seconds: Int32($0)) }), in: 0...12) {
                        Text(model.fadeSeconds == 0 ? "Без перехода" : "Переход · \(model.fadeSeconds) с")
                    }
                    Button("Эквалайзер") { model.equalizer() }
                }
                if model.normalized && model.youtube {
                    Section("YouTube Music") {
                        Stepper(value: Binding(get: { Int(model.offsetDb) }, set: { model.offset(db: Int32($0)) }), in: -6...12) {
                            Text("Поправка · \(model.offsetDb) дБ")
                        }
                    }
                }
            case .appearance:
                Section("Тема") {
                    Picker("Тема", selection: Binding(get: { model.theme }, set: { model.chooseTheme(key: $0) })) {
                        Text("Система").tag("System")
                        Text("Светлая").tag("Light")
                        Text("Тёмная").tag("Dark")
                    }.pickerStyle(.inline).labelsHidden()
                }
                Section("Цвет акцента") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) {
                        ForEach(model.swatches, id: \.key) { swatch in
                            Button { model.chooseAccent(key: swatch.key) } label: {
                                Circle().fill(Color(takt: swatch.rgb)).frame(width: 32, height: 32)
                                    .overlay {
                                        if swatch.key == model.accentKey {
                                            Image(systemName: "checkmark").font(.body.bold()).foregroundColor(.black)
                                        }
                                    }.frame(width: 44, height: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel(swatch.title)
                                .accessibilityAddTraits(swatch.key == model.accentKey ? .isSelected : [])
                        }
                    }
                }
                Section {
                    Toggle("Перевод текста песен", isOn: Binding(get: { model.translations }, set: { model.translate(enabled: $0) }))
                    more("Appearance", "Фон, оттенок и интерфейс")
                }
            case .downloads:
                Section("Качество звука") {
                    Picker("Качество", selection: Binding(get: { model.quality }, set: { model.chooseQuality(key: $0) })) {
                        Text("Оптимальное").tag("1")
                        Text("Максимальное").tag("2")
                    }.pickerStyle(.inline).labelsHidden()
                }
                Section {
                    Toggle("Сохранять при прослушивании", isOn: Binding(get: { model.automatic }, set: { model.autoSave(enabled: $0) }))
                    if model.automatic {
                        Toggle("Только после 80% трека", isOn: Binding(get: { model.listened }, set: { model.listenedOnly(enabled: $0) }))
                    }
                    more("Downloads", "Файлы и хранилище")
                }
            case .wave:
                Section {
                    Toggle("Защита от повторов", isOn: Binding(get: { model.waveGuard }, set: { model.protectWave(enabled: $0) }))
                    if model.waveGuard {
                        Stepper(value: Binding(get: { Int(model.historyDepth) }, set: { model.historyLimit(count: Int32($0)) }),
                                in: 100...1000, step: 50) {
                            Text("История · \(model.historyDepth) треков")
                        }
                    }
                    if model.soundCloud {
                        Toggle("Рекомендации SoundCloud", isOn: Binding(get: { model.cloudRadio }, set: { model.cloudWave(enabled: $0) }))
                    }
                    more("MyWave", "Подключение к волне")
                }
            case .network:
                Section {
                    Toggle("YouTube Music", isOn: Binding(get: { model.youtube }, set: { model.enableYoutube(enabled: $0) }))
                    Toggle("SoundCloud", isOn: Binding(get: { model.soundCloud }, set: { model.enableCloud(enabled: $0) }))
                    more("Network", "Подключение и прокси")
                }
            }
        }
        .navigationTitle(page.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { model.close() } } }
    }

    private func more(_ key: String, _ title: String) -> some View {
        Button { model.details(key: key) } label: {
            HStack {
                Text(title).foregroundColor(.primary)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
