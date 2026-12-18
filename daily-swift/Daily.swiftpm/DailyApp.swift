import SwiftUI

// =====================================================================
// Daily – iPad/iPhone-App für Swift Playgrounds
// Multi-File. Daten liegen als JSON im Documents-Ordner (Persistence.swift).
// =====================================================================

@main
struct DailyApp: App {
    init() {
        // Benachrichtigungen auch anzeigen, während die App offen ist.
        NotificationPresenter.shared.install()
    }

    var body: some Scene {
        WindowGroup { RootView() }
    }
}
