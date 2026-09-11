import SwiftUI

// MARK: - Root (Tab-Navigation, Nocturne)

struct RootView: View {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Heute", systemImage: "sun.horizon.fill") }
            CalendarView()
                .tabItem { Label("Kalender", systemImage: "calendar") }
            TasksView()
                .tabItem { Label("Aufgaben", systemImage: "checkmark.square") }
            NotesView()
                .tabItem { Label("Notizen", systemImage: "note.text") }
        }
        .environmentObject(store)
        .tint(.accent)
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.saveNow() }
        }
    }
}
