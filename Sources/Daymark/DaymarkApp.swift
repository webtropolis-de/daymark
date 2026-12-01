import AppKit
import Combine
import SwiftUI
import UserNotifications

enum WorkspacePage: String, CaseIterable, Identifiable {
    case daybook = "Tagesblatt"
    case mood = "Check-in"
    case journal = "Tagebuch"
    case history = "Verlauf"
    case weekReview = "Wochenrückblick"
    case statistics = "Statistik"

    var id: Self { self }

    var icon: String {
        switch self {
        case .daybook: "sun.horizon"
        case .mood: "face.smiling"
        case .journal: "book.closed"
        case .history: "clock.arrow.circlepath"
        case .weekReview: "calendar.badge.checkmark"
        case .statistics: "chart.xyaxis.line"
        }
    }

    var shortcut: KeyEquivalent {
        switch self {
        case .daybook: "1"
        case .mood: "2"
        case .journal: "3"
        case .history: "4"
        case .weekReview: "6"
        case .statistics: "5"
        }
    }

    var showsDayControls: Bool {
        switch self {
        case .daybook, .mood, .journal: true
        case .history, .weekReview, .statistics: false
        }
    }
}

enum DaymarkAppearance: String, CaseIterable, Identifiable {
    case light, dark, system

    var id: Self { self }

    var label: String {
        switch self {
        case .light: "Hell"
        case .dark: "Dunkel"
        case .system: "Wie macOS"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .light: .light
        case .dark: .dark
        case .system: nil
        }
    }
}

enum HabitFormRequest: Identifiable {
    case new
    case edit(Habit)

    var id: String {
        switch self {
        case .new: "new"
        case let .edit(habit): habit.id.uuidString
        }
    }

    var habit: Habit? {
        if case let .edit(habit) = self { return habit }
        return nil
    }
}

@MainActor
@Observable
final class WorkspaceNavigation {
    static let windowID = "main"

    var page: WorkspacePage = .daybook
    var day = Day.today
    var today = Day.today
    var habitForm: HabitFormRequest?

    @ObservationIgnored private var calendarUpdates: AnyCancellable?

    init() {
        let center = NotificationCenter.default
        calendarUpdates = Publishers.Merge4(
            center.publisher(for: .NSCalendarDayChanged),
            center.publisher(for: .NSSystemTimeZoneDidChange),
            center.publisher(for: .NSSystemClockDidChange),
            center.publisher(for: NSApplication.didBecomeActiveNotification)
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in self?.refreshToday() }
    }

    func jumpToToday(page: WorkspacePage = .daybook) {
        refreshToday()
        self.page = page
        day = today
    }

    func refreshToday() {
        let current = Day.today
        guard current != today else { return }
        if day == today || day > current {
            day = current
        }
        today = current
    }
}

@MainActor
final class DaymarkLifecycle: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var openWindow: OpenWindowAction?
    private var navigation: WorkspaceNavigation?
    private var store: DaybookStore?
    private var wantsCheckIn = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        LoginItemSettings.reconcileAtLaunch()
    }

    func bindStore(_ store: DaybookStore) {
        guard self.store !== store else { return }
        self.store = store
        ReminderSettings.reconcileAtLaunch(store: store)
    }

    func connectWindow(_ action: OpenWindowAction, navigation: WorkspaceNavigation, store: DaybookStore) {
        openWindow = action
        self.navigation = navigation
        bindStore(store)
        if wantsCheckIn { openDailyCheckIn() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard store != nil, ReminderSettings.needsCheckInScheduleUpdate else { return .terminateNow }
        Task { @MainActor in
            await ReminderSettings.finishCheckInScheduleUpdate()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard !hasVisibleWindows, let openWindow else { return true }
        openWindow(id: WorkspaceNavigation.windowID)
        return false
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let identifier = notification.request.identifier
        let completed = await MainActor.run {
            ReminderSettings.isScheduledCheckInReminder(identifier: identifier)
                && store?.isCheckInComplete(on: .today) == true
        }
        return completed ? [] : [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              ReminderPlan.owns(response.notification.request.identifier) else { return }
        await openDailyCheckIn()
    }

    private func openDailyCheckIn() {
        guard let navigation, let openWindow else {
            wantsCheckIn = true
            return
        }
        wantsCheckIn = false
        navigation.jumpToToday(page: .mood)
        openWindow(id: WorkspaceNavigation.windowID)
        NSApplication.shared.activate()
    }
}

@main
@MainActor
struct DaymarkApp: App {
    @NSApplicationDelegateAdaptor(DaymarkLifecycle.self) private var lifecycle
    @AppStorage("appAppearance") private var appearance: DaymarkAppearance = .light
    @AppStorage("showMenuBarExtra") private var showMenuBarExtra = true
    @AppStorage("avatarSeed") private var avatarSeed = 0
    @State private var store = DaybookStore()
    @State private var navigation = WorkspaceNavigation()

    var body: some Scene {
        Window("Daymark", id: WorkspaceNavigation.windowID) {
            WorkspaceView(store: store, navigation: navigation, avatarSeed: avatarSeed) { action in
                lifecycle.connectWindow(action, navigation: navigation, store: store)
            }
                .frame(minWidth: 780, minHeight: 580)
                .environment(\.locale, Design.german)
                .preferredColorScheme(appearance.colorScheme)
        }
        .defaultSize(width: 1050, height: 760)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Neue Gewohnheit") { navigation.habitForm = .new }
                    .keyboardShortcut("n")
            }
            CommandMenu("Navigation") {
                ForEach(WorkspacePage.allCases) { page in
                    Button(page.rawValue) { navigation.page = page }
                        .keyboardShortcut(page.shortcut)
                }
                Divider()
                Button("Zu heute") { navigation.jumpToToday() }
                    .keyboardShortcut("h", modifiers: [.command, .shift])
            }
        }

        menuBarExtra

        Settings {
            DaymarkSettings(store: store, appearance: $appearance, showMenuBarExtra: $showMenuBarExtra, avatarSeed: $avatarSeed)
                .environment(\.locale, Design.german)
                .preferredColorScheme(appearance.colorScheme)
                .onAppear { lifecycle.bindStore(store) }
        }
    }

    private var menuBarExtra: some Scene {
        let status = DaymarkTodayStatus(store: store, on: navigation.today)
        return MenuBarExtra(isInserted: $showMenuBarExtra) {
            DaymarkStatusMenu(status: status, navigation: navigation, store: store)
        } label: {
            Label(status.menuTitle, systemImage: status.remaining == 0 ? "sun.horizon.fill" : "sun.horizon")
                .labelStyle(.titleAndIcon)
                .accessibilityLabel("Daymark, \(status.accessibleSummary)")
        }
        .menuBarExtraStyle(.menu)
    }
}
