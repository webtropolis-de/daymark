import AppKit
import ServiceManagement
import SwiftUI

struct LoginItemSettings: View {
    @State private var requested = LoginItem.requested
    @State private var status = LoginItem.status
    @State private var message = LoginItem.message

    var body: some View {
        Toggle("Daymark bei der Anmeldung öffnen", isOn: Binding(get: { requested }, set: changePreference))
            .disabled(LoginItem.isTransient)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                refresh()
            }
            .onAppear(perform: refresh)

        if LoginItem.isTransient {
            Text("Lege Daymark in einem festen Ordner wie „Programme“ ab, um den Autostart zu nutzen.")
                .foregroundStyle(.secondary)
        } else if let message {
            Text(message).foregroundStyle(.secondary)
        } else if requested && status == .enabled {
            Text("Autostart ist aktiv.")
                .foregroundStyle(.secondary)
        } else if requested && status == .notRegistered {
            Text("Der Autostart ist noch nicht aktiv.")
                .foregroundStyle(.secondary)
        }

        if !LoginItem.isTransient && requested && status == .notRegistered {
            Button("Erneut versuchen") {
                LoginItem.reconcile()
                refresh()
            }
        } else if !LoginItem.isTransient
                    && (status == .requiresApproval || (!requested && status == .enabled)) {
            Text(status == .requiresApproval
                 ? "Prüfe in den Systemeinstellungen, ob Daymark als Anmeldeobjekt zugelassen ist."
                 : "Entferne Daymark in den Systemeinstellungen aus den Anmeldeobjekten.")
                .foregroundStyle(.secondary)
            Button("Anmeldeobjekte öffnen") { SMAppService.openSystemSettingsLoginItems() }
        }

    }

    static func reconcileAtLaunch() {
        LoginItem.reconcile()
    }

    private func changePreference(_ enabled: Bool) {
        LoginItem.requested = enabled
        LoginItem.reconcile()
        refresh()
    }

    private func refresh() {
        requested = LoginItem.requested
        status = LoginItem.status
        let matchesPreference = requested ? status == .enabled : (status == .notRegistered || status == .notFound)
        message = matchesPreference ? nil : LoginItem.message
    }
}

@MainActor
private enum LoginItem {
    private static let key = "daymark.launchAtLogin"
    private static let service = SMAppService.mainApp
    private(set) static var message: String?

    static var requested: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static var status: SMAppService.Status { service.status }

    static var isTransient: Bool {
        let path = Bundle.main.bundleURL.resolvingSymlinksInPath().standardizedFileURL.path
        let temporaryPath = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL.path
        return ProcessInfo.processInfo.environment["DAYMARK_DISABLE_LOGIN_ITEM"] == "1"
            || path.hasPrefix(temporaryPath + "/")
            || path.hasPrefix("/private/tmp/")
            || path.hasPrefix("/private/var/folders/")
    }

    static func reconcile() {
        guard !isTransient else { return }
        message = nil

        do {
            switch (requested, status) {
            case (true, .notRegistered):
                try service.register()
            case (false, .enabled), (false, .requiresApproval):
                try service.unregister()
            case (true, .notFound):
                message = "macOS konnte Daymark nicht als Anmeldeobjekt finden. Öffne die App aus „Programme“."
            default:
                break
            }
        } catch {
            if status != .requiresApproval || !requested {
                message = requested
                    ? "macOS konnte den Autostart nicht aktivieren."
                    : "macOS konnte den Autostart nicht ausschalten."
            }
        }
    }
}
