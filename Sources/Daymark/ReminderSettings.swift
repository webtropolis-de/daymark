import SwiftUI
import UserNotifications

struct ReminderSettings: View {
    @Environment(\.scenePhase) private var scenePhase
    @Binding var appearance: DaymarkAppearance
    @Binding var showMenuBarExtra: Bool
    @State private var time = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: .now) ?? .now
    @State private var scheduledTime: DateComponents?
    @State private var permissionDenied = false
    @State private var busy = true
    @State private var message: String?

    private let identifier = "daymark.daily-check-in"

    var body: some View {
        Form {
            Section("Darstellung") {
                Picker("Erscheinungsbild", selection: $appearance) {
                    ForEach(DaymarkAppearance.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                Toggle("Daymark in der Menüleiste anzeigen", isOn: $showMenuBarExtra)
            }
            Section("Tägliche Erinnerung") {
                Text("macOS erinnert dich daran, deine Gewohnheiten und deinen Check-in einzutragen.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                DatePicker("Uhrzeit", selection: $time, displayedComponents: .hourAndMinute)
                    .disabled(busy)

                HStack {
                    Button(scheduledTime == nil ? "Aktivieren" : "Uhrzeit sichern") {
                        Task { await schedule() }
                    }
                    .disabled(busy || (scheduledTime == selectedTime && !permissionDenied))

                    if scheduledTime != nil {
                        Button("Ausschalten") { remove() }
                            .disabled(busy)
                    }
                }

                if let message {
                    Text(message).font(.callout)
                } else if permissionDenied {
                    Text("Erlaube Daymark Mitteilungen in den Systemeinstellungen unter „Mitteilungen“.")
                        .font(.callout)
                } else if let scheduledTime, let date = Calendar.current.date(from: scheduledTime) {
                    Label("Aktiv · täglich um \(date.formatted(.dateTime.hour().minute().locale(Design.german))) Uhr", systemImage: "bell.badge")
                        .font(.callout)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .task { await load() }
        .onChange(of: scenePhase) {
            if scenePhase == .active { Task { await refreshPermission() } }
        }
    }

    private var selectedTime: DateComponents {
        Calendar.current.dateComponents([.hour, .minute], from: time)
    }

    private func load() async {
        let center = UNUserNotificationCenter.current()
        let requests = await center.pendingNotificationRequests()
        if let request = requests.first(where: { $0.identifier == identifier }),
           let trigger = request.trigger as? UNCalendarNotificationTrigger {
            let components = trigger.dateComponents
            if let hour = components.hour, let minute = components.minute {
                scheduledTime = DateComponents(hour: hour, minute: minute)
                time = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
            }
        }
        await refreshPermission()
        busy = false
    }

    private func refreshPermission() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        permissionDenied = settings.authorizationStatus == .denied
    }

    private func schedule() async {
        busy = true
        message = nil
        defer { busy = false }

        let center = UNUserNotificationCenter.current()
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                permissionDenied = true
                return
            }
            permissionDenied = false
            let components = selectedTime
            let content = UNMutableNotificationContent()
            content.title = "Dein Tagesblatt"
            content.body = "Wie lief dein Tag? Zeit für einen kurzen Check-in."
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
            scheduledTime = components
        } catch {
            message = "Die Erinnerung konnte nicht eingerichtet werden. Versuche es erneut."
        }
    }

    private func remove() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        scheduledTime = nil
        message = nil
    }
}
