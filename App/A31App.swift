import A31Core
import SwiftUI

@main
struct A31App: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    init() { Theme.applyNavigationFonts() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(\.locale, Locale(identifier: "de_DE"))
                .environment(\.calendar, Dates.calendar)
                .environment(\.timeZone, Dates.calendar.timeZone)
        }
    }
}

/// Erinnerungen auch zeigen, während die App offen ist.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var model = model
        Group {
            if model.store == nil {
                EmptyHint(icon: "exclamationmark.triangle", title: "Daten nicht lesbar", text: "A31 konnte deine Daten gerade nicht öffnen. Es wurde nichts gelöscht. Bitte starte die App neu und prüfe, ob auf dem iPhone noch Speicher frei ist.")
            } else if model.name == nil {
                OnboardingView()
            } else {
                MainTabs()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .modifier(Splash())
        .modifier(ThemedAppIcon())
        .tint(Theme.accent)
        .sheet(item: $model.incoming) { ImportView(file: $0) }
        .alert("Das hat nicht geklappt", isPresented: $model.problem.isSet()) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.problem ?? "")
        }
        .onOpenURL { url in
            if let action = TrackingAction(url: url) { model.ask(action) } else { model.receive(url) }
        }
        .onAppear {
            model.applyAppearance()
            LockWindow.shared.update(phase: phase, model: model)
        }
        .onChange(of: phase) { _, new in
            LockWindow.shared.update(phase: new, model: model)
            if new == .active { model.refresh() }
        }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var bar = TabBarState()
    /// bleibt beim Ausblenden stehen, damit der Text der Rückfrage nicht springt
    @State private var lastAsked = TrackingAction.startBreak

    var body: some View {
        @Bindable var bar = bar
        @Bindable var model = model
        TabView(selection: $bar.tab) {
            Group {
                HomeView().tag(AppTab.home)
                PlansView().tag(AppTab.plans)
                TimesView().tag(AppTab.times)
                LogbookView().tag(AppTab.log)
                MoreView().tag(AppTab.more)
            }
            .toolbarVisibility(.hidden, for: .tabBar) // eigene Leiste, siehe FloatingTabBar
        }
        .overlay { FloatingTabBar() }
        .accessibilityHidden(bar.settingsOpen)
        .overlay { SettingsLayer() }
        .sheet(item: $model.sharedImages) { images in
            SharedImageView(images: images) { monday in
                bar.showWeek = monday
                bar.select(.home)
            } onEntry: { id in
                bar.showEntry = id
                bar.select(.log)
            }
        }
        .task(id: phase == .active && model.showsWeather) {
            while phase == .active, model.showsWeather, !Task.isCancelled {
                await model.updateWeather()
                try? await Task.sleep(for: .seconds(600))
            }
        }
        .hostsActionPanel()
        .environment(bar)
        .trackingConfirmation(model.asking ?? lastAsked, isPresented: $model.asking.isSet())
        .onChange(of: model.asking) { _, new in if let new { lastAsked = new } }
    }
}
