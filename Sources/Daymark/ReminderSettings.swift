import AppKit
import Observation
import SwiftUI
import UserNotifications

struct ReminderSettings: View {
    @State private var draft: [ReminderTimeRow] = []
    @State private var draftLoaded = false
    private let scheduler = ReminderScheduler.shared

    private var draftTimes: [Int] {
        draft.map { ReminderClock.minute(of: $0.date) }.sorted()
    }

    private var hasDuplicateTimes: Bool {
        Set(draftTimes).count != draftTimes.count
    }

    var body: some View {
        Form {
            Section("Tägliche Check-in-Erinnerungen") {
                Text("Lege fest, wann Daymark dich an deinen Check-in erinnert.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if draftLoaded {
                    ForEach($draft) { $row in
                        HStack {
                            DatePicker("Uhrzeit", selection: $row.date, displayedComponents: .hourAndMinute)
                                .labelsHidden()
                                .accessibilityLabel("Erinnerung um \(row.date.formatted(.dateTime.hour().minute().locale(Design.german)))")
                            Spacer()
                            Button(role: .destructive) {
                                draft.removeAll { $0.id == row.id }
                            } label: {
                                Label("Uhrzeit entfernen", systemImage: "minus.circle")
                                    .labelStyle(.iconOnly)
                            }
                            .buttonStyle(.borderless)
                            .help("Uhrzeit entfernen")
                        }
                    }

                    Button(action: addTime) {
                        Label("Uhrzeit hinzufügen", systemImage: "plus.circle")
                    }

                    if hasDuplicateTimes {
                        Text("Wähle für jede Erinnerung eine andere Uhrzeit.")
                            .foregroundStyle(.secondary)
                    } else if draft.isEmpty {
                        Text("Füge eine Uhrzeit hinzu, um Mitteilungen zu erhalten.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .disabled(scheduler.busy)

            if draftLoaded {
                Section("Mitteilungen") {
                    status

                    HStack {
                        Button(saveTitle) {
                            Task { await scheduler.enable(times: draftTimes) }
                        }
                        .disabled(scheduler.busy || draft.isEmpty || hasDuplicateTimes || !canSave)

                        if scheduler.isEnabled {
                            Button("Erinnerungen ausschalten") {
                                Task { await scheduler.disable() }
                            }
                            .disabled(scheduler.busy)
                        }
                    }

                    if scheduler.permission == .denied || scheduler.alertsDisabled {
                        Button("Mitteilungseinstellungen öffnen", action: openNotificationSettings)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .task { await scheduler.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await scheduler.refresh() }
        }
        .onChange(of: scheduler.loaded, initial: true) {
            guard scheduler.loaded, !draftLoaded else { return }
            draft = scheduler.times.map { ReminderTimeRow(date: ReminderClock.date(at: $0)) }
            draftLoaded = true
        }
    }

    static func reconcileAtLaunch() {
        Task { await ReminderScheduler.shared.refresh() }
    }

    private var canSave: Bool {
        guard scheduler.isEnabled else { return true }
        return draftTimes != scheduler.times || scheduler.permission == .notDetermined || scheduler.error != nil
    }

    private var saveTitle: String {
        guard scheduler.isEnabled else { return "Erinnerungen aktivieren" }
        return scheduler.permission == .notDetermined ? "Freigabe anfordern" : "Uhrzeiten sichern"
    }

    @ViewBuilder
    private var status: some View {
        if let message = scheduler.error {
            Label(message, systemImage: "exclamationmark.triangle")
        } else if scheduler.permission == .denied {
            Label(
                scheduler.isEnabled
                    ? "Deine Uhrzeiten sind gespeichert. Erlaube in macOS Mitteilungen für Daymark, damit die Erinnerungen starten."
                    : "Erlaube Mitteilungen für Daymark in den macOS-Systemeinstellungen.",
                systemImage: "bell.slash"
            )
        } else if scheduler.alertsDisabled {
            Label("Mitteilungen sind erlaubt. Aktiviere in macOS einen Hinweisstil, wenn du Banner sehen möchtest.", systemImage: "bell")
        } else if scheduler.isEnabled && scheduler.permission == .notDetermined {
            Label("Die Freigabe steht noch aus. Bitte fordere sie erneut an.", systemImage: "bell.badge")
        } else if scheduler.scheduledCount > 0 {
            let count = scheduler.scheduledCount
            Label(
                count == 1 ? "Eine tägliche Erinnerung ist aktiv." : "\(count) tägliche Erinnerungen sind aktiv.",
                systemImage: "bell.badge"
            )
        } else {
            Label("Erinnerungen sind ausgeschaltet.", systemImage: "bell.slash")
        }
    }

    private func addTime() {
        let used = Set(draftTimes)
        let candidates = ReminderClock.defaultTimes + Array(stride(from: 0, to: ReminderClock.minutesPerDay, by: 60))
        if let minute = candidates.first(where: { !used.contains($0) })
            ?? (0..<ReminderClock.minutesPerDay).first(where: { !used.contains($0) }) {
            draft.append(ReminderTimeRow(date: ReminderClock.date(at: minute)))
        }
    }

    private func openNotificationSettings() {
        guard let settings = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") else { return }
        if !NSWorkspace.shared.open(settings),
           let application = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
            NSWorkspace.shared.open(application)
        }
    }
}

private struct ReminderTimeRow: Identifiable {
    let id = UUID()
    var date: Date
}

private enum ReminderClock {
    static let minutesPerDay = 24 * 60
    static let defaultTimes = [9 * 60, 14 * 60, 20 * 60]

    static func minute(of date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    static func minute(of components: DateComponents) -> Int? {
        guard let hour = components.hour, (0..<24).contains(hour),
              let minute = components.minute, (0..<60).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    static func date(at minute: Int) -> Date {
        // A date without a DST transition keeps all 24 wall-clock times editable.
        Calendar.current.date(from: DateComponents(year: 2020, month: 1, day: 15, hour: minute / 60, minute: minute % 60)) ?? .now
    }

    static func normalized(_ times: [Int]) -> [Int] {
        Set(times.filter { (0..<minutesPerDay).contains($0) }).sorted()
    }
}

@Observable
@MainActor
private final class ReminderScheduler {
    static let shared = ReminderScheduler()

    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard
    private let key = "daymark.reminders"
    private let identifier = "daymark.daily-check-in"

    private(set) var permission: UNAuthorizationStatus = .notDetermined
    private(set) var alertsDisabled = false
    private(set) var isEnabled = false
    private(set) var times = ReminderClock.defaultTimes
    private(set) var scheduledCount = 0
    private(set) var error: String?
    private(set) var busy = false
    private(set) var loaded = false

    func refresh() async {
        await update()
    }

    func enable(times: [Int]) async {
        let selected = ReminderClock.normalized(times)
        guard !busy, !selected.isEmpty, selected.count == times.count else { return }
        persist(enabled: true, times: selected)
        await update(requestPermission: true)
    }

    func disable() async {
        guard !busy else { return }
        persist(enabled: false, times: times)
        await update()
    }

    private func persist(enabled: Bool, times: [Int]) {
        isEnabled = enabled
        self.times = times
        defaults.set(["enabled": enabled, "times": times], forKey: key)
    }

    private func update(requestPermission: Bool = false) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer {
            busy = false
            loaded = true
        }

        let pending = await center.pendingNotificationRequests().filter { request in
            request.identifier == identifier || request.identifier.hasPrefix(identifier + ".")
        }

        if let saved = defaults.dictionary(forKey: key),
           let enabled = saved["enabled"] as? Bool,
           let savedTimes = saved["times"] as? [Int] {
            times = ReminderClock.normalized(savedTimes)
            isEnabled = enabled && !times.isEmpty
        } else {
            let existing = ReminderClock.normalized(pending.compactMap(time(of:)))
            persist(enabled: !existing.isEmpty, times: existing.isEmpty ? ReminderClock.defaultTimes : existing)
        }

        let settings = await center.notificationSettings()
        setPermission(settings)
        scheduledCount = canSchedule ? pending.count : 0

        do {
            if isEnabled && requestPermission && permission == .notDetermined {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
                setPermission(await center.notificationSettings())
            }
            try await reconcile(pending: pending)
        } catch {
            setPermission(await center.notificationSettings())
            if permission == .denied {
                scheduledCount = 0
            } else {
                self.error = "Die Erinnerungen konnten nicht aktualisiert werden. Versuche es erneut."
            }
        }
    }

    private func setPermission(_ settings: UNNotificationSettings) {
        permission = settings.authorizationStatus
        alertsDisabled = canSchedule && settings.alertSetting != .enabled
    }

    private var canSchedule: Bool {
        switch permission {
        case .authorized, .provisional, .ephemeral: true
        default: false
        }
    }

    private func time(of request: UNNotificationRequest) -> Int? {
        guard let trigger = request.trigger as? UNCalendarNotificationTrigger else { return nil }
        return ReminderClock.minute(of: trigger.dateComponents)
    }

    private func reconcile(pending: [UNNotificationRequest]) async throws {
        if !isEnabled {
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier))
            scheduledCount = 0
            return
        }
        guard canSchedule else {
            scheduledCount = 0
            return
        }

        let desired = Set(times.map { identifier(for: $0) })
        let existing = Dictionary(uniqueKeysWithValues: pending.map { ($0.identifier, $0) })
        let obsolete = pending.map(\.identifier).filter { !desired.contains($0) }
        var added: [String] = []

        do {
            for minute in times {
                let key = identifier(for: minute)
                if let request = existing[key], time(of: request) == minute, request.trigger?.repeats == true {
                    continue
                }
                try await center.add(request(at: minute, identifier: key))
                if existing[key] == nil { added.append(key) }
            }
        } catch {
            center.removePendingNotificationRequests(withIdentifiers: added)
            throw error
        }

        center.removePendingNotificationRequests(withIdentifiers: obsolete)
        scheduledCount = desired.count
    }

    private func identifier(for minute: Int) -> String {
        "\(identifier).\(minute)"
    }

    private func request(at minute: Int, identifier: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Dein Check-in"
        content.body = "Zeit für einen kurzen Blick auf deinen Tag."
        content.sound = .default

        let time = DateComponents(hour: minute / 60, minute: minute % 60)
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }
}
