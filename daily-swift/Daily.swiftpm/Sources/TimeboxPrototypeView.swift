import SwiftUI
import UIKit

// MARK: - Constants

private let calHH: CGFloat = 58
private let calStart = 8
private let calEnd = 20
private let days = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
private let todayIndex = 2
private let panelH: CGFloat = 202

// MARK: - Helpers

private func timeFmt(_ minutes: Int) -> String {
    String(format: "%02d:%02d", minutes / 60, minutes % 60)
}

private func clamp<T: Comparable>(_ value: T, _ lower: T, _ upper: T) -> T {
    max(lower, min(upper, value))
}

// MARK: - Model

struct TimeboxEvent: Identifiable {
    let id: String
    var title: String
    var day: Int
    var startMinutes: Int
    var durationMinutes: Int
    var color: Color
    var endMinutes: Int { startMinutes + durationMinutes }
}

private let initialEvents: [TimeboxEvent] = [
    .init(id: "1", title: "Schule",       day: 2, startMinutes: 8 * 60,  durationMinutes: 225, color: Color(red: 0.66, green: 0.33, blue: 0.97)),
    .init(id: "2", title: "Sport",        day: 0, startMinutes: 8 * 60,  durationMinutes: 60,  color: Color(red: 0.23, green: 0.51, blue: 0.96)),
    .init(id: "3", title: "Meeting",      day: 1, startMinutes: 10 * 60, durationMinutes: 90,  color: Color(red: 0.96, green: 0.62, blue: 0.27)),
    .init(id: "4", title: "Mittagessen",  day: 2, startMinutes: 13 * 60, durationMinutes: 45,  color: Color(red: 0.96, green: 0.62, blue: 0.27)),
    .init(id: "5", title: "Hausaufgaben", day: 2, startMinutes: 15 * 60, durationMinutes: 120, color: Color(red: 0.06, green: 0.72, blue: 0.51)),
    .init(id: "6", title: "Yoga",         day: 3, startMinutes: 9 * 60,  durationMinutes: 75,  color: Color(red: 0.93, green: 0.27, blue: 0.61)),
    .init(id: "7", title: "Lesung",       day: 4, startMinutes: 14 * 60, durationMinutes: 90,  color: Color(red: 0.39, green: 0.40, blue: 0.95)),
    .init(id: "8", title: "Fussball",     day: 5, startMinutes: 10 * 60, durationMinutes: 120, color: Color(red: 0.94, green: 0.27, blue: 0.27)),
]

private struct EventFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] { [:] }

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

// MARK: - Controller

@MainActor
final class TimeboxController: ObservableObject {
    enum DragKind: Equatable { case body, start, end }

    struct DragAnchor {
        let eventId: String
        let startMinutes: Int
        let durationMinutes: Int
        let day: Int
        let kind: DragKind
        var lastSnappedMinutes: Int
        var lastDay: Int
    }

    @Published var events = initialEvents
    @Published var editingId: String?
    @Published var eventFrames: [String: CGRect] = [:]

    private var dragAnchor: DragAnchor?

    func select(_ event: TimeboxEvent) {
        editingId = event.id
        dragAnchor = nil
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    func closeEdit() {
        editingId = nil
        dragAnchor = nil
    }

    func beginDrag(on event: TimeboxEvent, kind: DragKind) {
        if let existing = dragAnchor,
           existing.eventId == event.id,
           existing.kind == kind {
            return
        }
        dragAnchor = DragAnchor(
            eventId: event.id,
            startMinutes: event.startMinutes,
            durationMinutes: event.durationMinutes,
            day: event.day,
            kind: kind,
            lastSnappedMinutes: 0,
            lastDay: event.day
        )
    }

    func updateDrag(translation: CGSize, columnWidth: CGFloat) {
        guard var anchor = dragAnchor,
              let index = events.firstIndex(where: { $0.id == anchor.eventId }) else { return }

        let minutesPerPoint = 60.0 / calHH
        let rawDelta = Double(translation.height) * minutesPerPoint
        let snapped = Int((rawDelta / 15).rounded()) * 15
        var changed = false
        var effectiveDay = anchor.day

        switch anchor.kind {
        case .body:
            let newStart = clamp(
                anchor.startMinutes + snapped,
                calStart * 60,
                calEnd * 60 - anchor.durationMinutes
            )
            if events[index].startMinutes != newStart {
                events[index].startMinutes = newStart
                changed = true
            }

            if columnWidth > 0 {
                let dayDelta = Int((translation.width / columnWidth).rounded())
                let newDay = clamp(anchor.day + dayDelta, 0, 6)
                if events[index].day != newDay {
                    events[index].day = newDay
                    changed = true
                }
                effectiveDay = newDay
            }

        case .start:
            let originalEnd = anchor.startMinutes + anchor.durationMinutes
            let newStart = clamp(
                anchor.startMinutes + snapped,
                calStart * 60,
                originalEnd - 15
            )
            if events[index].startMinutes != newStart {
                events[index].startMinutes = newStart
                events[index].durationMinutes = originalEnd - newStart
                changed = true
            }

        case .end:
            let originalEnd = anchor.startMinutes + anchor.durationMinutes
            let newEnd = clamp(
                originalEnd + snapped,
                anchor.startMinutes + 15,
                calEnd * 60
            )
            if events[index].endMinutes != newEnd {
                events[index].durationMinutes = newEnd - anchor.startMinutes
                changed = true
            }
        }

        if changed && (
            anchor.lastSnappedMinutes != snapped || anchor.lastDay != effectiveDay
        ) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        anchor.lastSnappedMinutes = snapped
        anchor.lastDay = effectiveDay
        dragAnchor = anchor
    }

    func endDrag() {
        dragAnchor = nil
    }

    func adjustStart(delta: Int) {
        mutate { event in
            let newStart = clamp(
                event.startMinutes + delta,
                calStart * 60,
                event.endMinutes - 15
            )
            event.durationMinutes = event.endMinutes - newStart
            event.startMinutes = newStart
        }
    }

    func adjustEnd(delta: Int) {
        mutate { event in
            let newEnd = clamp(
                event.endMinutes + delta,
                event.startMinutes + 15,
                calEnd * 60
            )
            event.durationMinutes = newEnd - event.startMinutes
        }
    }

    private func mutate(_ transform: (inout TimeboxEvent) -> Void) {
        guard let id = editingId,
              let index = events.firstIndex(where: { $0.id == id }) else { return }
        transform(&events[index])
    }
}

// MARK: - Controls

private struct TimeBadgeView: View {
    let time: String

    var body: some View {
        Text(time)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color(white: 0.05))
                    .overlay {
                        RoundedRectangle(cornerRadius: 5)
                            .stroke(.white.opacity(0.09))
                    }
            }
    }
}

private struct TimeAdjustPanel: View {
    let start: String
    let end: String
    let startEarlier: () -> Void
    let startLater: () -> Void
    let endEarlier: () -> Void
    let endLater: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            panelButton(systemName: "chevron.up", action: startEarlier)
            TimeBadgeView(time: start)
            panelButton(systemName: "chevron.down", action: startLater)

            Color.white.opacity(0.16)
                .frame(width: 28, height: 1)
                .padding(.vertical, 2)

            panelButton(systemName: "chevron.up", action: endEarlier)
            TimeBadgeView(time: end)
            panelButton(systemName: "chevron.down", action: endLater)
        }
        .padding(.vertical, 8)
        .frame(width: 52, height: panelH)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(.black.opacity(0.72))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(.white.opacity(0.1))
                }
        }
    }

    private func panelButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 34, height: 24)
        }
        .buttonStyle(.plain)
    }
}

private struct ResizeHandle: View {
    var body: some View {
        Image(systemName: "arrow.up.and.down")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.black)
            .frame(width: 26, height: 26)
            .background(Circle().fill(.white))
            .overlay(Circle().stroke(.black.opacity(0.75), lineWidth: 1))
            .shadow(color: .black.opacity(0.32), radius: 3, y: 2)
    }
}

// MARK: - Week Calendar

struct TimeboxPrototypeView: View {
    @StateObject private var ctrl = TimeboxController()

    private let totalH = CGFloat(calEnd - calStart) * calHH

    var body: some View {
        ZStack {
            if ctrl.editingId != nil {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { ctrl.closeEdit() }
                    .ignoresSafeArea()
            }

            VStack(spacing: 0) {
                dayHeader
                ScrollView(.vertical, showsIndicators: false) {
                    GeometryReader { geometry in
                        calendarGrid(columnWidth: (geometry.size.width - 34) / 7)
                    }
                    .frame(height: totalH)
                }
                .scrollDisabled(ctrl.editingId != nil)
            }
        }
        .background(Color(red: 0.06, green: 0.06, blue: 0.10))
        .onPreferenceChange(EventFrameKey.self) { frames in
            DispatchQueue.main.async { ctrl.eventFrames = frames }
        }
        .overlay { panelOverlay }
    }

    private var dayHeader: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 34)
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                Text(day)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(index == todayIndex ? Color.purple : Color(white: 0.29))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
        }
        .overlay(alignment: .bottom) {
            Color.white.opacity(0.06).frame(height: 1)
        }
    }

    private func calendarGrid(columnWidth: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            HStack(alignment: .top, spacing: 0) {
                timeGutter
                ForEach(Array(days.indices), id: \.self) { _ in
                    dayColumn.frame(maxWidth: .infinity)
                }
            }

            ForEach(ctrl.events) { event in
                eventTile(event: event, columnWidth: columnWidth)
                    .frame(width: columnWidth)
                    .offset(x: 34 + CGFloat(event.day) * columnWidth)
                    .zIndex(event.id == ctrl.editingId ? 10 : 1)
            }
        }
        .frame(height: totalH)
    }

    private var timeGutter: some View {
        ZStack(alignment: .topTrailing) {
            Color.clear
            VStack(spacing: 0) {
                ForEach(calStart..<calEnd, id: \.self) { hour in
                    Text(String(format: "%02d", hour))
                        .font(.system(size: 10))
                        .foregroundStyle(Color(white: 0.24))
                        .frame(height: calHH, alignment: .top)
                }
            }
            .padding(.trailing, 3)
        }
        .frame(width: 34, height: totalH)
    }

    private var dayColumn: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(0..<(calEnd - calStart), id: \.self) { _ in
                    VStack(spacing: 0) {
                        Color.white.opacity(0.055).frame(height: 1)
                        Color.clear.frame(height: calHH - 1)
                    }
                }
            }
        }
        .frame(height: totalH)
        .overlay(alignment: .leading) {
            Color.white.opacity(0.05).frame(width: 1)
        }
    }

    @ViewBuilder
    private func eventTile(event: TimeboxEvent, columnWidth: CGFloat) -> some View {
        let top = CGFloat(event.startMinutes - calStart * 60) * (calHH / 60)
        let height = max(CGFloat(event.durationMinutes) * (calHH / 60) - 2, 8)
        let handleInset: CGFloat = 13
        let isEditing = event.id == ctrl.editingId
        let isDimmed = ctrl.editingId != nil && !isEditing

        VStack(spacing: 0) {
            Color.clear.frame(height: max(0, top + 1)).allowsHitTesting(false)

            GeometryReader { geometry in
                let handleOffset = min(
                    handleInset,
                    max(0, geometry.size.width / 2 - handleInset)
                )

                ZStack(alignment: .top) {
                    eventCard(event: event, height: height, isEditing: isEditing)
                        .frame(height: height)
                        .background {
                            GeometryReader { cardGeometry in
                                Color.clear.preference(
                                    key: EventFrameKey.self,
                                    value: [event.id: cardGeometry.frame(in: .global)]
                                )
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { ctrl.select(event) }
                        .modifier(SelectedDragModifier(
                            enabled: isEditing,
                            gesture: bodyDrag(event: event, columnWidth: columnWidth)
                        ))
                        .padding(.horizontal, 1)
                        .offset(y: handleInset)

                    if isEditing {
                        ResizeHandle()
                            .position(
                                x: geometry.size.width / 2 - handleOffset,
                                y: handleInset
                            )
                            .highPriorityGesture(resizeDrag(event: event, kind: .start, columnWidth: columnWidth))

                        ResizeHandle()
                            .position(
                                x: geometry.size.width / 2 + handleOffset,
                                y: handleInset + height
                            )
                            .highPriorityGesture(resizeDrag(event: event, kind: .end, columnWidth: columnWidth))
                    }
                }
            }
            .frame(height: height + handleInset * 2)
            // Der Griff-Container ragt oben und unten je handleInset über die Kachel
            // hinaus; dieser Versatz schiebt ihn zurück, damit die Kachel exakt auf
            // ihrer Startzeit sitzt — auch bei Terminen um 08:00 (top < handleInset).
            .offset(y: -handleInset)
            .opacity(isDimmed ? 0.32 : 1)
            .saturation(isDimmed ? 0.38 : 1)
            .allowsHitTesting(!isDimmed)

            Spacer().allowsHitTesting(false)
        }
        .frame(height: totalH, alignment: .top)
    }

    private func eventCard(event: TimeboxEvent, height: CGFloat, isEditing: Bool) -> some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(isEditing
                ? AnyShapeStyle(LinearGradient(
                    colors: [event.color.opacity(0.93), event.color.opacity(0.73)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                : AnyShapeStyle(event.color.opacity(0.6))
            )
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.title)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if height > 28 {
                        Text("\(timeFmt(event.startMinutes))–\(timeFmt(event.endMinutes))")
                            .font(.system(size: 9))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                    }
                }
                .padding(4)
            }
    }

    private func bodyDrag(event: TimeboxEvent, columnWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                ctrl.beginDrag(on: event, kind: .body)
                ctrl.updateDrag(translation: value.translation, columnWidth: columnWidth)
            }
            .onEnded { _ in ctrl.endDrag() }
    }

    private func resizeDrag(
        event: TimeboxEvent,
        kind: TimeboxController.DragKind,
        columnWidth: CGFloat
    ) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                ctrl.beginDrag(on: event, kind: kind)
                ctrl.updateDrag(translation: value.translation, columnWidth: columnWidth)
            }
            .onEnded { _ in ctrl.endDrag() }
    }

    @ViewBuilder
    private var panelOverlay: some View {
        if let id = ctrl.editingId,
           let event = ctrl.events.first(where: { $0.id == id }),
           let frame = ctrl.eventFrames[id] {
            GeometryReader { geometry in
                let origin = geometry.frame(in: .global).origin
                let screenWidth = UIScreen.main.bounds.width
                let screenHeight = UIScreen.main.bounds.height
                let putOnRight = frame.maxX + 60 < screenWidth
                let panelCenterX = putOnRight ? frame.maxX + 30 : frame.minX - 30
                let panelCenterY = clamp(frame.midY, panelH / 2 + 8, screenHeight - panelH / 2 - 8)

                TimeAdjustPanel(
                    start: timeFmt(event.startMinutes),
                    end: timeFmt(event.endMinutes),
                    startEarlier: { ctrl.adjustStart(delta: -5) },
                    startLater: { ctrl.adjustStart(delta: 5) },
                    endEarlier: { ctrl.adjustEnd(delta: -5) },
                    endLater: { ctrl.adjustEnd(delta: 5) }
                )
                .position(x: panelCenterX - origin.x, y: panelCenterY - origin.y)
            }
            .ignoresSafeArea()
            .allowsHitTesting(true)
        }
    }
}

private struct SelectedDragModifier<G: Gesture>: ViewModifier {
    let enabled: Bool
    let gesture: G

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.gesture(gesture)
        } else {
            content
        }
    }
}

#Preview {
    TimeboxPrototypeView()
}
