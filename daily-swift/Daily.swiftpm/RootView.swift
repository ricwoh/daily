import SwiftUI

// MARK: - Root (Tab-Navigation, iPhone + iPad)

struct RootView: View {
    @StateObject private var store = Store()
    @StateObject private var systemCalendar = SystemCalendar()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Heute",    systemImage: "sun.max.fill") }
            CalendarView()
                .tabItem { Label("Kalender", systemImage: "calendar") }
            TasksView()
                .tabItem { Label("Aufgaben", systemImage: "checklist") }
            NotesView()
                .tabItem { Label("Notizen",  systemImage: "note.text") }
        }
        .environmentObject(store)
        .environmentObject(systemCalendar)
        .tint(.accent)
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, phase in
            // App wird weggelegt oder geschlossen: letzten Stand sofort sichern.
            if phase != .active { store.saveNow() }
            // Zurück in der App: Apple-Kalender und Erinnerungen frisch lesen
            // (könnten sich inzwischen geändert haben, oder es ist ein neuer Tag).
            if phase == .active { Task { await systemCalendar.reload() } }
        }
        .task { await systemCalendar.reload() }
    }
}
