import SwiftUI

// MARK: - Root (Tab-Navigation, iPhone + iPad)

struct RootView: View {
    @StateObject private var store = Store()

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
        .tint(.accent)
        .preferredColorScheme(.dark)
    }
}
