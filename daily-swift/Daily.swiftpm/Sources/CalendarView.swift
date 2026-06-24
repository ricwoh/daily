import SwiftUI
import UIKit

// MARK: - Kalender (Wochensicht über volle Breite)

struct CalendarView: View {
    @EnvironmentObject var store: Store
    enum CalMode: String, CaseIterable { case week = "Woche", month = "Monat" }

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
    @State private var selectedEventID: UUID?
    @State private var bodyDragEventID: UUID?
    @State private var bodyDragTranslation: CGSize = .zero
    @State private var activeDraft: CalEvent?
    @State private var mode: CalMode = .week

    private var minuteH: CGFloat { hourH / 60 }
    private var gridHeight: CGFloat { CGFloat(endOfDay - startOfDay) * minuteH }

    private struct EventLayout: Identifiable {
        let event: CalEvent
        let columnIndex: Int
        let columnCount: Int

        var id: UUID { event.id }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.bg.ignoresSafeArea()
                VStack(spacing: 0) {
                    Picker("Ansicht", selection: $mode) {
                        ForEach(CalMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 12)
                    .padding(.top, 6)

                    Group {
                        switch mode {
                        case .week:
                            weekView
                        case .month:
                            MonthGridView { mode = .week }
                        }
                    }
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

    private var weekView: some View {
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
                                ForEach(layoutEvents(for: d)) { item in
                                    eventPill(item.event, layout: item, columnWidth: geo.size.width)
                                }
                            }
                        }
                        .frame(height: gridHeight)
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            if selectedEventID != nil {
                                selectedEventID = nil
                                activeDraft = nil
                                bodyDragEventID = nil
                                bodyDragTranslation = .zero
                                return
                            }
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

    @ViewBuilder
    private func eventPill(_ ev: CalEvent, layout: EventLayout, columnWidth: CGFloat) -> some View {
        let displayEvent = activeDraft?.id == ev.id ? activeDraft! : ev
        let isSelected = selectedEventID == ev.id
        let isBodyDragging = bodyDragEventID == ev.id
        let columnGap: CGFloat = 3
        let usableWidth = max(10, columnWidth - 6)
        let totalGap = columnGap * CGFloat(max(0, layout.columnCount - 1))
        let pillWidth = max(10, (usableWidth - totalGap) / CGFloat(max(1, layout.columnCount)))
        let pillHeight = max(16, CGFloat(displayEvent.durationMinutes) * minuteH - 4)
        let baseCenterX = 3 + pillWidth / 2 + CGFloat(layout.columnIndex) * (pillWidth + columnGap)
        let baseCenterY = CGFloat(displayEvent.startMinutes - startOfDay) * minuteH + 2 + pillHeight / 2
        let isOverlapping = overlapsAnother(ev)
        let dragX = isBodyDragging ? bodyDragTranslation.width : 0
        let dragY = isBodyDragging ? bodyDragTranslation.height : 0

        let pill = VStack(alignment: .leading, spacing: 2) {
            Text(displayEvent.title).font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white).lineLimit(1)
            Text("\(displayEvent.startLabel)-\(displayEvent.endLabel)").font(.system(size: 9))
                .foregroundColor(.white.opacity(0.82))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(width: pillWidth, height: pillHeight, alignment: .topLeading)
        .background(displayEvent.cat.color.opacity(isSelected ? 0.95 : (isOverlapping ? 0.55 : 0.9)))
        .cornerRadius(7)
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .stroke(Color.white.opacity(isSelected ? 0.95 : (isOverlapping ? 0.5 : 0)), lineWidth: isSelected ? 2 : 1)
        )
        .overlay(alignment: .top) {
            if isSelected {
                grabHandle(width: 28, height: 10)
                    .offset(y: -5)
                    .gesture(resizeStartGesture(for: ev))
            }
        }
        .overlay(alignment: .bottom) {
            if isSelected {
                grabHandle(width: 28, height: 10)
                    .offset(y: 5)
                    .gesture(resizeEndGesture(for: ev))
            }
        }
        .overlay(alignment: .trailing) {
            if isSelected {
                grabHandle(width: 10, height: 28)
                    .offset(x: 5)
                    .gesture(moveInDayGesture(for: ev))
            }
        }
        .shadow(color: .black.opacity(isSelected || isBodyDragging ? 0.35 : 0), radius: isSelected || isBodyDragging ? 10 : 0, y: isSelected || isBodyDragging ? 5 : 0)
        .scaleEffect(isSelected ? 1.03 : 1)
        .contentShape(Rectangle())
        .position(x: baseCenterX + dragX, y: baseCenterY + dragY)
        .zIndex(isSelected ? 200 : (isOverlapping ? 2 : 1))
        .onTapGesture {
            activeDraft = nil
            if selectedEventID != nil, selectedEventID != ev.id {
                selectedEventID = ev.id
                bodyDragEventID = nil
                bodyDragTranslation = .zero
                return
            }
            selectedEventID = nil
            selectedEvent = ev
        }
        .onLongPressGesture(minimumDuration: 0.35) {
            selectedEventID = ev.id
            activeDraft = nil
            bodyDragEventID = nil
            bodyDragTranslation = .zero
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        }

        if isSelected {
            pill.gesture(bodyMoveGesture(for: ev, columnWidth: columnWidth))
        } else {
            pill
        }
    }

    private func layoutEvents(for day: Int) -> [EventLayout] {
        let events = store.calendarEvents
            .filter { $0.day == day }
            .sorted {
                if $0.startMinutes != $1.startMinutes { return $0.startMinutes < $1.startMinutes }
                return $0.endMinutes < $1.endMinutes
            }

        var result: [EventLayout] = []
        var group: [CalEvent] = []
        var groupEnd = 0

        func appendGroup(_ groupEvents: [CalEvent]) {
            guard !groupEvents.isEmpty else { return }
            var columnEnds: [Int] = []
            var assigned: [(event: CalEvent, column: Int)] = []

            for event in groupEvents {
                if let column = columnEnds.firstIndex(where: { $0 <= event.startMinutes }) {
                    columnEnds[column] = event.endMinutes
                    assigned.append((event, column))
                } else {
                    columnEnds.append(event.endMinutes)
                    assigned.append((event, columnEnds.count - 1))
                }
            }

            let columnCount = max(1, columnEnds.count)
            for item in assigned {
                result.append(EventLayout(event: item.event, columnIndex: item.column, columnCount: columnCount))
            }
        }

        for event in events {
            if group.isEmpty {
                group = [event]
                groupEnd = event.endMinutes
            } else if event.startMinutes < groupEnd {
                group.append(event)
                groupEnd = max(groupEnd, event.endMinutes)
            } else {
                appendGroup(group)
                group = [event]
                groupEnd = event.endMinutes
            }
        }

        appendGroup(group)
        return result
    }

    private func grabHandle(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: min(width, height) / 2)
            .fill(Color.white.opacity(0.75))
            .frame(width: width, height: height)
            .overlay(
                RoundedRectangle(cornerRadius: min(width, height) / 2)
                    .stroke(Color.black.opacity(0.16), lineWidth: 1)
            )
    }

    private func resizeStartGesture(for ev: CalEvent) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let minuteDelta = snappedMinuteDelta(value.translation.height)
                var draft = ev
                draft.startMinutes = max(startOfDay, min(ev.endMinutes - 15, ev.startMinutes + minuteDelta))
                draft.durationMinutes = ev.endMinutes - draft.startMinutes
                activeDraft = draft
            }
            .onEnded { value in
                let minuteDelta = snappedMinuteDelta(value.translation.height)
                var updated = ev
                updated.startMinutes = max(startOfDay, min(ev.endMinutes - 15, ev.startMinutes + minuteDelta))
                updated.durationMinutes = ev.endMinutes - updated.startMinutes
                store.updateCalendarEvent(updated)
                activeDraft = nil
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
    }

    private func resizeEndGesture(for ev: CalEvent) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let minuteDelta = snappedMinuteDelta(value.translation.height)
                var draft = ev
                let newEnd = max(ev.startMinutes + 15, min(endOfDay, ev.endMinutes + minuteDelta))
                draft.durationMinutes = newEnd - ev.startMinutes
                activeDraft = draft
            }
            .onEnded { value in
                let minuteDelta = snappedMinuteDelta(value.translation.height)
                var updated = ev
                let newEnd = max(ev.startMinutes + 15, min(endOfDay, ev.endMinutes + minuteDelta))
                updated.durationMinutes = newEnd - ev.startMinutes
                store.updateCalendarEvent(updated)
                activeDraft = nil
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
    }

    private func moveInDayGesture(for ev: CalEvent) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let minuteDelta = snappedMinuteDelta(value.translation.height)
                var draft = ev
                draft.startMinutes = clampedStart(ev.startMinutes + minuteDelta, duration: ev.durationMinutes)
                activeDraft = draft
            }
            .onEnded { value in
                let minuteDelta = snappedMinuteDelta(value.translation.height)
                let newStart = clampedStart(ev.startMinutes + minuteDelta, duration: ev.durationMinutes)
                store.moveEvent(ev, toDay: ev.day, startMinutes: newStart)
                activeDraft = nil
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
    }

    private func bodyMoveGesture(for ev: CalEvent, columnWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                bodyDragEventID = ev.id
                bodyDragTranslation = value.translation
            }
            .onEnded { value in
                let moved = abs(value.translation.width) > 6 || abs(value.translation.height) > 6
                guard moved else {
                    bodyDragEventID = nil
                    bodyDragTranslation = .zero
                    return
                }
                let minuteDelta = snappedMinuteDelta(value.translation.height)
                let dayDelta = columnWidth > 0 ? Int((value.translation.width / columnWidth).rounded()) : 0
                let newStart = clampedStart(ev.startMinutes + minuteDelta, duration: ev.durationMinutes)
                store.moveEvent(ev, toDay: ev.day + dayDelta, startMinutes: newStart)
                bodyDragEventID = nil
                bodyDragTranslation = .zero
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
    }

    private func snappedMinuteDelta(_ points: CGFloat) -> Int {
        Int((points / minuteH / 15).rounded()) * 15
    }

    private func clampedStart(_ startMinutes: Int, duration: Int) -> Int {
        max(startOfDay, min(endOfDay - duration, startMinutes))
    }

    private func overlapsAnother(_ ev: CalEvent) -> Bool {
        store.calendarEvents.contains { other in
            other.id != ev.id
            && other.day == ev.day
            && other.startMinutes < ev.endMinutes
            && ev.startMinutes < other.endMinutes
        }
    }
}

struct MonthGridView: View {
    @EnvironmentObject var store: Store
    let onSelectDay: () -> Void
    private let weekdayLabels = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        let cal = Calendar.current
        let today = Date()
        let monthRange = cal.range(of: .day, in: .month, for: today)!
        let firstOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: today))!
        let firstWeekdayIndex = (cal.component(.weekday, from: firstOfMonth) + 5) % 7

        ScrollView {
            VStack(spacing: 10) {
                Text(monthTitle(today, cal: cal))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)

                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(weekdayLabels, id: \.self) { d in
                        Text(d)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.text2)
                    }
                }

                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(0..<firstWeekdayIndex, id: \.self) { _ in
                        Color.clear.frame(height: 56)
                    }
                    ForEach(1...monthRange.count, id: \.self) { dayNum in
                        let weekdayIdx = (firstWeekdayIndex + dayNum - 1) % 7
                        let dayEvents = store.calendarEvents.filter { $0.day == weekdayIdx }
                        let isToday = cal.component(.day, from: today) == dayNum
                        dayCell(dayNum: dayNum, events: dayEvents, isToday: isToday)
                            .onTapGesture { onSelectDay() }
                    }
                }
            }
            .padding(12)
        }
    }

    private func dayCell(dayNum: Int, events: [CalEvent], isToday: Bool) -> some View {
        VStack(spacing: 6) {
            Text("\(dayNum)")
                .font(.system(size: 13, weight: isToday ? .bold : .medium))
                .foregroundColor(isToday ? .accent : .white)
                .frame(maxWidth: .infinity, alignment: .topLeading)

            HStack(spacing: 3) {
                ForEach(events.prefix(3)) { event in
                    Circle()
                        .fill(event.cat.color)
                        .frame(width: 6, height: 6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(height: 56)
        .background(isToday ? Color.accentSoft : Color.bgElev)
        .cornerRadius(7)
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .stroke(isToday ? Color.accent : Color.text3.opacity(0.18), lineWidth: 1)
        )
        .contentShape(Rectangle())
    }

    private func monthTitle(_ date: Date, cal: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = cal
        formatter.locale = Locale.current
        formatter.dateFormat = "LLLL yyyy"
        return formatter.string(from: date)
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
