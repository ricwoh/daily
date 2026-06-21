import SwiftUI
import UIKit

// MARK: - Kalender (Wochensicht über volle Breite)

struct CalendarView: View {
    @EnvironmentObject var store: Store
    private let days = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    private let displayHours = Array(8...20)
    private let gridHours = Array(8..<20)
    private let hourH: CGFloat = 46
    private let startOfDay = 8 * 60
    private let endOfDay = 20 * 60

    @State private var showAddEvent = false
    @State private var addDay = 0
    @State private var addStartMinutes = 8 * 60
    @State private var selectedEvent: CalEvent?
    @State private var draggingEventID: UUID?
    @State private var dragTranslation: CGSize = .zero

    private var minuteH: CGFloat { hourH / 60 }
    private var gridHeight: CGFloat { CGFloat(endOfDay - startOfDay) * minuteH }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.bg.ignoresSafeArea()
                ScrollView(.vertical) {
                    HStack(alignment: .top, spacing: 0) {
                        // Stunden-Spalte
                        VStack(spacing: 0) {
                            Color.clear.frame(height: 28)
                            ForEach(displayHours, id: \.self) { h in
                                Text("\(h)")
                                    .font(.system(size: 11)).foregroundColor(.text3)
                                    .frame(width: 30, height: h == 20 ? CGFloat(1) : hourH, alignment: .top)
                            }
                        }
                        // Tages-Spalten (gleichmäßig über volle Breite)
                        ForEach(0..<7, id: \.self) { d in
                            VStack(spacing: 0) {
                                Text(days[d])
                                    .font(.system(size: 13, weight: d == 2 ? .bold : .medium))
                                    .foregroundColor(d == 2 ? .accent : .text2)
                                    .frame(height: 28)
                                ZStack(alignment: .top) {
                                    VStack(spacing: 0) {
                                        ForEach(gridHours, id: \.self) { _ in
                                            VStack(spacing: 0) {
                                                ForEach(0..<4, id: \.self) { slot in
                                                    Color.clear
                                                        .frame(height: hourH / 4)
                                                        .overlay(
                                                            Divider().background(Color.text3.opacity(slot == 0 ? 0.26 : 0.10)),
                                                            alignment: .top
                                                        )
                                                }
                                            }
                                        }
                                    }
                                    // Termine aus dem Store
                                    GeometryReader { geo in
                                        ForEach(store.calendarEvents.filter { $0.day == d }) { ev in
                                            eventPill(ev, columnWidth: geo.size.width)
                                        }
                                    }
                                }
                                .frame(height: gridHeight)
                                .contentShape(Rectangle())
                                .onTapGesture { location in
                                    let rawMin = Int(location.y / minuteH) + startOfDay
                                    let snapped = (rawMin / 15) * 15
                                    addDay = d
                                    addStartMinutes = max(startOfDay, min(endOfDay, snapped))
                                    showAddEvent = true
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.horizontal, 12)
                }
            }
            .navigationTitle("Kalender")
            .sheet(isPresented: $showAddEvent) {
                AddEventSheet(day: addDay, startMinutes: addStartMinutes)
            }
            .sheet(item: $selectedEvent) { event in
                EventEditorSheet(event: event)
            }
        }
    }

    private func eventPill(_ ev: CalEvent, columnWidth: CGFloat) -> some View {
        let isDragging = draggingEventID == ev.id
        let dragY = isDragging ? dragTranslation.height : 0
        let dragX = isDragging ? dragTranslation.width : 0

        return VStack(alignment: .leading, spacing: 2) {
            Text(ev.title).font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white).lineLimit(1)
            Text("\(ev.startLabel)-\(ev.endLabel)").font(.system(size: 9)).foregroundColor(.white.opacity(0.82))
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: max(16, CGFloat(ev.durationMinutes) * minuteH - 4))
        .background(ev.cat.color.opacity(0.86))
        .cornerRadius(7)
        .shadow(color: .black.opacity(isDragging ? 0.35 : 0), radius: isDragging ? 10 : 0, y: isDragging ? 5 : 0)
        .scaleEffect(isDragging ? 1.03 : 1)
        .padding(.horizontal, 3)
        .offset(x: dragX, y: CGFloat(ev.startMinutes - startOfDay) * minuteH + 2 + dragY)
        .zIndex(isDragging ? 10 : 1)
        .contentShape(Rectangle())
        .highPriorityGesture(TapGesture().onEnded { selectedEvent = ev })
        .gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { value in
                    draggingEventID = ev.id
                    dragTranslation = value.translation
                }
                .onEnded { value in
                    let minuteDelta = Int((value.translation.height / minuteH / 15).rounded()) * 15
                    let dayDelta = columnWidth > 0 ? Int((value.translation.width / columnWidth).rounded()) : 0
                    let newStart = max(startOfDay, min(endOfDay - ev.durationMinutes, ev.startMinutes + minuteDelta))
                    store.moveEvent(ev, toDay: ev.day + dayDelta, startMinutes: newStart)
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    draggingEventID = nil
                    dragTranslation = .zero
                }
        )
    }
}

struct AddEventSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let day: Int
    let startMinutes: Int

    @State private var title = ""
    @State private var durationMinutes = 60
    @State private var cat: Category = .focus

    private let dayNames = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    private var startLabel: String { Self.timeLabel(startMinutes) }
    private var durationLabel: String {
        if durationMinutes < 60 { return "\(durationMinutes) min" }
        let h = durationMinutes / 60
        let m = durationMinutes % 60
        return m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Termin") {
                    TextField("Titel", text: $title)
                }
                Section("Zeit") {
                    LabeledContent("Tag", value: dayNames[day])
                    LabeledContent("Start", value: startLabel)
                    Stepper("Dauer: \(durationLabel)", value: $durationMinutes, in: 15...(6 * 60), step: 15)
                }
                Section("Kategorie") {
                    Picker("Kategorie", selection: $cat) {
                        ForEach(Category.allCases) { c in
                            Label(c.label, systemImage: "circle.fill")
                                .foregroundColor(c.color).tag(c)
                        }
                    }
                }
            }
            .navigationTitle("Neuer Termin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        store.addCalendarEvent(
                            CalEvent(day: day, startMinutes: startMinutes,
                                     durationMinutes: durationMinutes, title: title, cat: cat)
                        )
                        dismiss()
                    }
                    .disabled(title.isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private static func timeLabel(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}

struct EventEditorSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss

    @State private var draft: CalEvent

    private let startOfDay = 8 * 60
    private let endOfDay = 20 * 60
    private let dayNames = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    private var durationLabel: String {
        if draft.durationMinutes < 60 { return "\(draft.durationMinutes) min" }
        let h = draft.durationMinutes / 60
        let m = draft.durationMinutes % 60
        return m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }

    init(event: CalEvent) {
        _draft = State(initialValue: event)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Termin") {
                    TextField("Titel", text: $draft.title)
                }
                Section("Zeit") {
                    Picker("Tag", selection: $draft.day) {
                        ForEach(0..<dayNames.count, id: \.self) { i in
                            Text(dayNames[i]).tag(i)
                        }
                    }
                    Stepper("Start: \(draft.startLabel)", value: $draft.startMinutes, in: startOfDay...endOfDay, step: 15)
                    Stepper("Dauer: \(durationLabel)", value: $draft.durationMinutes, in: 15...(6 * 60), step: 15)
                    HStack {
                        Button("Tag -1") {
                            draft.day = max(0, draft.day - 1)
                        }
                        Spacer()
                        Button("Tag +1") {
                            draft.day = min(6, draft.day + 1)
                        }
                    }
                }
                Section("Kategorie") {
                    Picker("Kategorie", selection: $draft.cat) {
                        ForEach(Category.allCases) { c in
                            Label(c.label, systemImage: "circle.fill")
                                .foregroundColor(c.color).tag(c)
                        }
                    }
                }
                Section {
                    Button("Löschen", role: .destructive) {
                        store.deleteCalendarEvent(draft)
                        dismiss()
                    }
                }
            }
            .navigationTitle("Termin bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        draft.startMinutes = max(startOfDay, min(endOfDay - draft.durationMinutes, draft.startMinutes))
                        store.updateCalendarEvent(draft)
                        dismiss()
                    }
                    .disabled(draft.title.isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
