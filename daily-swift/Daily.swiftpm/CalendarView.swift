import SwiftUI
import UIKit

// MARK: - Kalender (Wochensicht über volle Breite)

struct CalendarView: View {
    @EnvironmentObject var store: Store
    enum CalMode: String, CaseIterable { case week = "Woche", month = "Monat", timebox = "Timebox" }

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
    @State private var activeDrag: ActiveDrag?
    @State private var mode: CalMode = .week

    private enum DragKind { case body, moveInDay, resizeTop, resizeBottom }
    private struct ActiveDrag {
        let id: UUID
        let kind: DragKind
        var translation: CGSize
    }
    private enum ResizeEdge { case top, bottom }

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
                    HStack(spacing: 4) {
                        ForEach(CalMode.allCases, id: \.self) { m in
                            Button {
                                mode = m
                            } label: {
                                Text(m.rawValue)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(mode == m ? .accentLight : .text3)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(mode == m ? Color.bgElev : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .padding(.horizontal, Nocturne.padX)
                    .padding(.top, 8)

                    Group {
                        switch mode {
                        case .week:
                            weekView
                        case .month:
                            MonthGridView { mode = .week }
                        case .timebox:
                            // Prototyp aus dem Figma-Export: eigenes Bediensystem,
                            // eigene Demo-Termine, kein Zugriff auf den Store.
                            TimeboxPrototypeView()
                        }
                    }

                    if mode == .week {
                        legend
                        Text("Kachel ziehen verschiebt den Block · Tap öffnet den Editor · Tap auf freie Fläche legt einen Termin an")
                            .font(.system(size: 11.5))
                            .foregroundColor(.text2)
                            .padding(.horizontal, Nocturne.padX)
                            .padding(.vertical, 10)
                    }
                }
            }
            .navigationTitle("Kalender")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NocturneIconButton(systemName: "plus") {
                        addDay = store.todayWeekday
                        addStartMinutes = 15 * 60
                        showAddEvent = true
                    }
                }
            }
            .sheet(isPresented: $showAddEvent) {
                AddEventSheet(day: addDay, startMinutes: addStartMinutes)
            }
            .sheet(item: $selectedEvent) { event in
                EventEditorSheet(event: event)
            }
        }
    }

    private var legend: some View {
        FlowLegend(items: Category.allCases.map { ($0.label, $0.color) })
            .padding(.horizontal, Nocturne.padX)
            .padding(.top, 12)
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
                    let isToday = d == store.todayWeekday
                    VStack(spacing: 0) {
                        Text(days[d])
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(isToday ? .accentLight : .text3)
                            .frame(height: 28)
                        ZStack(alignment: .top) {
                            (isToday ? Color.accent.opacity(0.05) : Color.clear)
                            VStack(spacing: 0) {
                                ForEach(gridHours, id: \.self) { _ in
                                    VStack(spacing: 0) {
                                        ForEach(0..<4, id: \.self) { slot in
                                            Color.clear
                                                .frame(height: hourH / 4)
                                                .overlay(
                                                    Divider().background(Color.white.opacity(slot == 0 ? 0.10 : 0.04)),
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
                                activeDrag = nil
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
        let isSelected = selectedEventID == ev.id
        let columnGap: CGFloat = 3
        let usableWidth = max(10, columnWidth - 6)
        let totalGap = columnGap * CGFloat(max(0, layout.columnCount - 1))
        let pillWidth = max(10, (usableWidth - totalGap) / CGFloat(max(1, layout.columnCount)))

        // Basis-Geometrie ohne Drag
        let baseTop = CGFloat(ev.startMinutes - startOfDay) * minuteH + 2
        let baseHeight = max(16, CGFloat(ev.durationMinutes) * minuteH - 4)
        let baseCenterX = 3 + pillWidth / 2 + CGFloat(layout.columnIndex) * (pillWidth + columnGap)

        // Live-Geometrie aus dem aktiven Drag — pixelgenau dem Finger folgend, kein Snapping
        let drag = activeDrag?.id == ev.id ? activeDrag : nil
        let off = liveOffsets(drag)
        let liveHeight = max(16, baseHeight + off.height)
        let liveCenterX = baseCenterX + off.x
        let liveCenterY = baseTop + off.top + liveHeight / 2

        let times = liveTimes(ev: ev, drag: drag)
        let isOverlapping = overlapsAnother(ev)

        let content = ZStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(ev.title).font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white).lineLimit(1)
                Text("\(timeLabel(times.start))-\(timeLabel(times.end))").font(.system(size: 9))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(6)
            .frame(width: pillWidth, height: liveHeight, alignment: .topLeading)
            .background(ev.cat.color.opacity(isSelected ? 0.98 : (isOverlapping ? 0.55 : 0.9)))
            .cornerRadius(7)
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(Color.white.opacity(isSelected ? 1 : (isOverlapping ? 0.5 : 0)),
                            lineWidth: isSelected ? 2 : 1)
            )

            if isSelected {
                controlHandles(ev: ev, pillWidth: pillWidth, pillHeight: liveHeight)
            }
        }
        .frame(width: pillWidth, height: liveHeight)
        .shadow(color: .black.opacity(isSelected ? 0.4 : 0), radius: isSelected ? 10 : 0, y: isSelected ? 5 : 0)
        .scaleEffect(isSelected ? 1.02 : 1)
        .contentShape(Rectangle())
        .position(x: liveCenterX, y: liveCenterY)
        .zIndex(isSelected ? 200 : (isOverlapping ? 2 : 1))
        .onTapGesture {
            if selectedEventID == ev.id {
                selectedEventID = nil            // ausgewählt -> Tap beendet die Auswahl
            } else if selectedEventID != nil {
                selectedEventID = ev.id           // andere Auswahl -> auf diese wechseln
            } else {
                selectedEvent = ev                // nichts ausgewählt -> Editor öffnen
            }
        }
        .onLongPressGesture(minimumDuration: 0.4) {
            selectedEventID = ev.id
            activeDrag = nil
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        }

        // Body-Drag (Tag wechseln) nur im ausgewählten Zustand — sonst keine Drag-Geste,
        // damit der ScrollView normal scrollt und nichts ruckelt.
        if isSelected {
            content.gesture(bodyDrag(ev, columnWidth: columnWidth))
        } else {
            content
        }
    }

    // Drei sichtbare Regler: oben = Startzeit, unten = Endzeit, rechts = ganze Kachel im Tag
    private func controlHandles(ev: CalEvent, pillWidth: CGFloat, pillHeight: CGFloat) -> some View {
        ZStack {
            handleCircle(system: "arrow.up.and.down")
                .position(x: pillWidth / 2, y: 0)
                .gesture(resizeDrag(ev, edge: .top))
            handleCircle(system: "arrow.up.and.down")
                .position(x: pillWidth / 2, y: pillHeight)
                .gesture(resizeDrag(ev, edge: .bottom))
            handleCircle(system: "arrow.up.and.down.and.arrow.left.and.right")
                .position(x: pillWidth, y: pillHeight / 2)
                .gesture(moveInDayDrag(ev))
        }
        .frame(width: pillWidth, height: pillHeight)
    }

    private func handleCircle(system: String) -> some View {
        Image(systemName: system)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(.black.opacity(0.72))
            .frame(width: 26, height: 26)
            .background(Color.white)
            .clipShape(Circle())
            .overlay(Circle().stroke(Color.black.opacity(0.15), lineWidth: 1))
            .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
    }

    private func liveOffsets(_ drag: ActiveDrag?) -> (x: CGFloat, top: CGFloat, height: CGFloat) {
        guard let d = drag else { return (0, 0, 0) }
        switch d.kind {
        case .body:         return (d.translation.width, d.translation.height, 0)
        case .moveInDay:    return (0, d.translation.height, 0)
        case .resizeTop:    return (0, d.translation.height, -d.translation.height)
        case .resizeBottom: return (0, 0, d.translation.height)
        }
    }

    private func liveTimes(ev: CalEvent, drag: ActiveDrag?) -> (start: Int, end: Int) {
        guard let d = drag else { return (ev.startMinutes, ev.endMinutes) }
        let deltaMin = Int((d.translation.height / minuteH).rounded())
        switch d.kind {
        case .body, .moveInDay:
            let s = clampedStart(ev.startMinutes + deltaMin, duration: ev.durationMinutes)
            return (s, s + ev.durationMinutes)
        case .resizeTop:
            let s = max(startOfDay, min(ev.endMinutes - 15, ev.startMinutes + deltaMin))
            return (s, ev.endMinutes)
        case .resizeBottom:
            let e = max(ev.startMinutes + 15, min(endOfDay, ev.endMinutes + deltaMin))
            return (ev.startMinutes, e)
        }
    }

    private func timeLabel(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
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

    // Oberer/unterer Regler: dehnt jeweils nur EIN Ende (nicht gespiegelt). Erst beim
    // Loslassen wird auf 15 min gesnappt und gespeichert -> flüssiges Ziehen.
    private func resizeDrag(_ ev: CalEvent, edge: ResizeEdge) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                activeDrag = ActiveDrag(id: ev.id,
                                        kind: edge == .top ? .resizeTop : .resizeBottom,
                                        translation: value.translation)
            }
            .onEnded { value in
                let deltaMin = snappedMinuteDelta(value.translation.height)
                var updated = ev
                if edge == .top {
                    let newStart = max(startOfDay, min(ev.endMinutes - 15, ev.startMinutes + deltaMin))
                    updated.startMinutes = newStart
                    updated.durationMinutes = ev.endMinutes - newStart
                } else {
                    let newEnd = max(ev.startMinutes + 15, min(endOfDay, ev.endMinutes + deltaMin))
                    updated.durationMinutes = newEnd - ev.startMinutes
                }
                store.updateCalendarEvent(updated)
                activeDrag = nil
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
    }

    // Rechter Regler: verschiebt die ganze Kachel, aber nur im selben Tag.
    private func moveInDayDrag(_ ev: CalEvent) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                activeDrag = ActiveDrag(id: ev.id, kind: .moveInDay, translation: value.translation)
            }
            .onEnded { value in
                let deltaMin = snappedMinuteDelta(value.translation.height)
                let newStart = clampedStart(ev.startMinutes + deltaMin, duration: ev.durationMinutes)
                store.moveEvent(ev, toDay: ev.day, startMinutes: newStart)
                activeDrag = nil
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
    }

    // Kachel-Body ziehen: über Wochentage hinweg verschieben.
    private func bodyDrag(_ ev: CalEvent, columnWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                activeDrag = ActiveDrag(id: ev.id, kind: .body, translation: value.translation)
            }
            .onEnded { value in
                let deltaMin = snappedMinuteDelta(value.translation.height)
                let dayDelta = columnWidth > 0 ? Int((value.translation.width / columnWidth).rounded()) : 0
                let newStart = clampedStart(ev.startMinutes + deltaMin, duration: ev.durationMinutes)
                store.moveEvent(ev, toDay: ev.day + dayDelta, startMinutes: newStart)
                activeDrag = nil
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
        .frame(height: 52)
        .background(isToday ? Color.accentSoft : Color.bgElev)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isToday ? Color.accent : Color.hairline, lineWidth: 1)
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

struct FlowLegend: View {
    let items: [(String, Color)]

    var body: some View {
        HStack(spacing: 0) {
            FlexibleLegend(items: items)
        }
    }
}

private struct FlexibleLegend: View {
    let items: [(String, Color)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Zwei Zeilen à max. 3–4 Einträgen, ohne Lazy-Layout-Magie.
            HStack(spacing: 14) {
                ForEach(Array(items.prefix(3).enumerated()), id: \.offset) { _, item in
                    legendItem(item.0, item.1)
                }
            }
            HStack(spacing: 14) {
                ForEach(Array(items.dropFirst(3).enumerated()), id: \.offset) { _, item in
                    legendItem(item.0, item.1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func legendItem(_ label: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(.text2)
        }
    }
}
