import A31Core
import SwiftUI

/// Unterseite: echtes Wetter auf der Startseite ein- und ausschalten, mit Vorschau aller Bilder.
struct WeatherSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var asking = false
    @State private var denied = false
    @State private var sample = Self.samples[0]

    /// Alles, was auf der Startseite vorkommen kann
    private static let samples = WeatherLook.allCases.map { HomeWeather(look: $0, night: false, at: .distantPast) }
        + [HomeWeather(look: .clear, night: true, at: .distantPast)]

    var body: some View {
        Form {
            Group {
                Section {
                    Toggle(isOn: Binding(get: { model.showsWeather }, set: set)) { RowLabel("Echtes Wetter zeigen", "Braucht Standort und Internet") }
                        .disabled(asking)
                    if denied {
                        PermissionHint(title: "A31 darf den Standort noch nicht nutzen", detail: "Tippe auf „Öffnen“, dann auf „Standort“ und „Beim Verwenden der App“.", url: UIApplication.openSettingsURLString)
                    } else if model.showsWeather, model.weatherFailed {
                        RowLabel("Wetter gerade nicht erreichbar", "A31 versucht es von selbst wieder.")
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Nur dafür geht A31 ins Internet: höchstens einmal pro Stunde, mit deinem ungefähren Standort, direkt zu Apple. Der Standort wird nicht gespeichert. Das Widget „Nächste Schicht“ zeigt das Wetter als stehendes Bild mit.")
                        WeatherCredit()
                    }
                    .font(.app(15)).foregroundStyle(Theme.muted).padding(.top, 6)
                }

                Section {
                    VStack(spacing: 14) {
                        WeatherPreview(weather: sample)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 8)], spacing: 8) {
                            ForEach(Self.samples, id: \.label) { choice($0) }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14))
                } header: {
                    SectionHeader(title: "Vorschau", color: Theme.highlight).textCase(nil).padding(.top, 12).padding(.bottom, 4)
                }
            }
            .themedRows()
        }
        .scrollIndicators(.never)
        .font(.app(16))
        .foregroundStyle(Theme.text)
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Wetter")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: phase, initial: true) { _, new in if new == .active { check() } }
    }

    private func choice(_ item: HomeWeather) -> some View {
        let on = item == sample
        return Button { withAnimation(.easeOut(duration: 0.3)) { sample = item } } label: {
            Text(item.label).font(.app(15, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(on ? Theme.onPrimary : Theme.text)
                .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Theme.primary : Theme.soft, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func check() {
        let center = WeatherCenter.shared
        // Neues iPhone oder „Einmal erlauben“: eingeschaltet, aber iOS muss noch einmal fragen
        if model.showsWeather, !center.isAllowed, !center.isDenied, !asking { return set(true) }
        // Zurück aus den iOS-Einstellungen und jetzt erlaubt: Das Wetter war gewollt, also gleich einschalten
        if denied, center.isAllowed, !model.showsWeather { withAnimation { model.setShowsWeather(true) } }
        withAnimation { denied = (denied || model.showsWeather) && center.isDenied }
    }

    /// iOS fragt beim ersten Einschalten um Erlaubnis. Ohne sie bleibt der Schalter aus.
    private func set(_ on: Bool) {
        guard on else {
            denied = false
            withAnimation { model.setShowsWeather(false) }
            return
        }
        asking = true
        Task {
            let allowed = await WeatherCenter.shared.askIfNeeded()
            withAnimation {
                if allowed { model.setShowsWeather(true) }
                denied = !allowed
            }
            asking = false
        }
    }
}

/// Der obere Teil der Startseite im Kleinen.
private struct WeatherPreview: View {
    @Environment(AppModel.self) private var model
    let weather: HomeWeather

    var body: some View {
        let sky = weather.look.showsSky
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Heute").font(.serif(32)).foregroundStyle(Theme.onDay)
                Spacer()
                Image(systemName: "gearshape").font(.system(size: 22, weight: .medium)).foregroundStyle(sky ? Theme.navy : Theme.onDay)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity).frame(height: 230)
        .overlay(alignment: .bottom) {
            if let bear = model.mascot { ShiftBear(motif: .morning, season: BearSeason.on(model.today), color: bear) }
        }
        .background { WeatherScene(look: weather.look, night: weather.night, clear: 60).id(weather.label).transition(.opacity) }
        .background(alignment: .topTrailing) { SkyDisc(weather: weather, night: weather.night).offset(x: 64, y: -98) }
        .background(Theme.day)
        .clipShape(.rect(cornerRadius: Theme.tileRadius, style: .continuous))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vorschau: \(weather.label)")
    }
}
