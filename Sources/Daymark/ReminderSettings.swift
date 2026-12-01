import AppKit
import Combine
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
            .disabled(scheduler.busy || scheduler.testing)

            if draftLoaded {
                Section("Mitteilungen") {
                    status
                    if let nextReminder = scheduler.nextReminder {
                        LabeledContent(
                            "Nächste Erinnerung",
                            value: nextReminder.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).hour().minute().locale(Design.german))
                        )
                    }

                    HStack {
                        Button(saveTitle) {
                            Task { await scheduler.enable(times: draftTimes) }
                        }
                        .disabled(scheduler.busy || scheduler.testing || draft.isEmpty || hasDuplicateTimes || !canSave)

                        if scheduler.isEnabled {
                            Button("Erinnerungen ausschalten") {
                                Task { await scheduler.disable() }
                            }
                            .disabled(scheduler.busy || scheduler.testing)
                        }
                    }

                    if scheduler.permission == .denied || scheduler.alertsDisabled {
                        Button("Mitteilungseinstellungen öffnen", action: openNotificationSettings)
                    }

                    Button("Testmitteilung senden") {
                        Task { await scheduler.sendTestNotification() }
                    }
                    .disabled(scheduler.busy || scheduler.testing || scheduler.permission == .denied)

                    if let message = scheduler.testMessage {
                        Text(message)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .task { await scheduler.refresh() }
        .task(id: scheduler.nextReminder) {
            guard let nextReminder = scheduler.nextReminder else { return }
            do {
                try await Task.sleep(for: .seconds(max(0, nextReminder.timeIntervalSinceNow + 1)))
            } catch {
                return
            }
            await scheduler.refresh()
        }
        .onChange(of: scheduler.loaded, initial: true) {
            guard scheduler.loaded, !draftLoaded else { return }
            draft = scheduler.times.map { ReminderTimeRow(date: ReminderClock.date(at: $0)) }
            draftLoaded = true
        }
    }

    static func reconcileAtLaunch(store: DaybookStore) {
        ReminderScheduler.shared.bind(to: store)
    }

    static var needsCheckInScheduleUpdate: Bool {
        ReminderScheduler.shared.needsCheckInScheduleUpdate
    }

    static func finishCheckInScheduleUpdate() async {
        let scheduler = ReminderScheduler.shared
        Task { await scheduler.refresh() }
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while scheduler.needsCheckInScheduleUpdate && scheduler.error == nil && ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    nonisolated static func isScheduledCheckInReminder(identifier: String) -> Bool {
        ReminderPlan.owns(identifier)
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
        } else if scheduler.scheduledCount > 0 && scheduler.completedToday {
            Label("Check-in abgeschlossen. Die Erinnerungen gehen morgen weiter.", systemImage: "checkmark.circle")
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
    private let testIdentifier = "daymark.reminder-test"
    @ObservationIgnored private weak var store: DaybookStore?
    @ObservationIgnored private var calendarUpdates: AnyCancellable?
    @ObservationIgnored private var observingStore = false
    @ObservationIgnored private var observedCompletedDay: Day?
    @ObservationIgnored private var scheduledForCompletedDay: Day?
    @ObservationIgnored private var refreshQueued = false

    private(set) var permission: UNAuthorizationStatus = .notDetermined
    private(set) var alertsDisabled = false
    private(set) var isEnabled = false
    private(set) var times = ReminderClock.defaultTimes
    private(set) var scheduledCount = 0
    private(set) var error: String?
    private(set) var busy = false
    private(set) var loaded = false
    private(set) var nextReminder: Date?
    private(set) var testMessage: String?
    private(set) var testing = false

    var completedToday: Bool { store?.isCheckInComplete(on: .today) == true }

    var needsCheckInScheduleUpdate: Bool {
        isEnabled && canSchedule && scheduledForCompletedDay != (completedToday ? Day.today : nil)
    }

    func bind(to store: DaybookStore) {
        guard self.store !== store else { return }
        self.store = store
        let center = NotificationCenter.default
        calendarUpdates = Publishers.MergeMany([
            center.publisher(for: .NSCalendarDayChanged),
            center.publisher(for: .NSSystemTimeZoneDidChange),
            center.publisher(for: .NSSystemClockDidChange),
            center.publisher(for: NSApplication.didBecomeActiveNotification),
            NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
        ])
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in
            Task { await self?.refresh() }
        }
        observeCompletion()
        Task { await refresh() }
    }

    private func observeCompletion() {
        guard !observingStore, store != nil else { return }
        observingStore = true
        let day = withObservationTracking {
            completedToday ? Day.today : nil
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.observingStore = false
                self.observeCompletion()
            }
        }
        if day != observedCompletedDay {
            observedCompletedDay = day
            Task { await refresh() }
        }
    }

    func refresh() async {
        guard !busy else {
            refreshQueued = true
            return
        }
        await update()
    }

    func sendTestNotification() async {
        guard !busy, !testing else { return }
        testing = true
        testMessage = nil
        defer { testing = false }

        do {
            setPermission(await center.notificationSettings())
            if permission == .notDetermined {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
                setPermission(await center.notificationSettings())
                if canSchedule { await refresh() }
            }
            guard canSchedule else {
                testMessage = "Erlaube Mitteilungen für Daymark, um eine Testmitteilung zu erhalten."
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "Daymark-Testmitteilung"
            content.body = "So sieht eine Mitteilung von Daymark aus."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            center.removeDeliveredNotifications(withIdentifiers: [testIdentifier])
            try await center.add(UNNotificationRequest(identifier: testIdentifier, content: content, trigger: trigger))
            testMessage = "Die Testmitteilung wurde eingeplant."
        } catch {
            setPermission(await center.notificationSettings())
            testMessage = "Die Testmitteilung konnte nicht eingeplant werden."
        }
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
            if refreshQueued {
                refreshQueued = false
                Task { await refresh() }
            }
        }

        let pending = await center.pendingNotificationRequests().filter { request in
            ReminderPlan.owns(request.identifier)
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
        scheduledCount = canSchedule ? ReminderClock.normalized(pending.compactMap(time(of:))).count : 0
        nextReminder = canSchedule ? pending.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }.min() : nil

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
                nextReminder = nil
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
            nextReminder = nil
            scheduledForCompletedDay = nil
            return
        }
        guard canSchedule else {
            scheduledCount = 0
            nextReminder = nil
            return
        }

        let now = Date.now
        let day = Day(now)
        let completed = store?.isCheckInComplete(on: day) == true
        let plan = ReminderPlan.requests(
            times: times,
            now: now,
            calendar: .current,
            checkInComplete: completed
        )
        let desired = Set(plan.map(\.identifier))
        let existing = Dictionary(uniqueKeysWithValues: pending.map { ($0.identifier, $0) })
        let obsolete = pending.map(\.identifier).filter { !desired.contains($0) }
        var added: [String] = []
        var next: Date?

        do {
            for entry in plan {
                let trigger = UNCalendarNotificationTrigger(dateMatching: entry.components, repeats: entry.repeats)
                if let date = trigger.nextTriggerDate(), next.map({ date < $0 }) ?? true {
                    next = date
                }
                if let previous = existing[entry.identifier]?.trigger as? UNCalendarNotificationTrigger,
                   previous.dateComponents == entry.components,
                   previous.repeats == entry.repeats {
                    continue
                }
                try await center.add(request(identifier: entry.identifier, trigger: trigger))
                if existing[entry.identifier] == nil { added.append(entry.identifier) }
            }
        } catch {
            center.removePendingNotificationRequests(withIdentifiers: added)
            throw error
        }

        center.removePendingNotificationRequests(withIdentifiers: obsolete)
        scheduledCount = times.count
        nextReminder = next
        scheduledForCompletedDay = completed ? day : nil
    }

    private func request(identifier: String, trigger: UNCalendarNotificationTrigger) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Dein Check-in"
        content.body = "Zeit für einen kurzen Blick auf deinen Tag."
        content.sound = .default

        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }
}
