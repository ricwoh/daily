import SwiftUI
import UIKit

// MARK: - Constants

private let calHH: CGFloat  = 52      // points per hour
private let calStart        = 8
private let calEnd          = 20
private let days            = ["Mo","Di","Mi","Do","Fr","Sa","So"]
private let todayIndex      = 2
private let panelH: CGFloat = 136
private let zoneRadius: CGFloat = 110  // invisible joystick zone half-size
private let maxSpeed: Double    = 60   // minutes/sec at full deflection (|ndy|=1)

// MARK: - Helpers

private func timeFmt(_ m: Int) -> String {
    String(format: "%02d:%02d", m / 60, m % 60)
}
private func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { max(lo, min(hi, v)) }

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
    .init(id:"1", title:"Schule",       day:2, startMinutes:8*60,  durationMinutes:225, color:Color(red:0.66,green:0.33,blue:0.97)),
    .init(id:"2", title:"Sport",        day:0, startMinutes:8*60,  durationMinutes:60,  color:Color(red:0.23,green:0.51,blue:0.96)),
    .init(id:"3", title:"Meeting",      day:1, startMinutes:10*60, durationMinutes:90,  color:Color(red:0.96,green:0.62,blue:0.27)),
    .init(id:"4", title:"Mittagessen",  day:2, startMinutes:13*60, durationMinutes:45,  color:Color(red:0.96,green:0.62,blue:0.27)),
    .init(id:"5", title:"Hausaufgaben", day:2, startMinutes:15*60, durationMinutes:120, color:Color(red:0.06,green:0.72,blue:0.51)),
    .init(id:"6", title:"Yoga",         day:3, startMinutes:9*60,  durationMinutes:75,  color:Color(red:0.93,green:0.27,blue:0.61)),
    .init(id:"7", title:"Lesung",       day:4, startMinutes:14*60, durationMinutes:90,  color:Color(red:0.39,green:0.40,blue:0.95)),
    .init(id:"8", title:"Fussball",     day:5, startMinutes:10*60, durationMinutes:120, color:Color(red:0.94,green:0.27,blue:0.27)),
]

// MARK: - Preference key — collects event screen frames from tiles

private struct EventFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] { [:] }
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

// MARK: - CADisplayLink bridge (ObjC selector → Swift closure)

private final class DisplayLinkDriver: NSObject {
    private var link: CADisplayLink?
    var onTick: ((CFTimeInterval) -> Void)?

    func start(handler: @escaping (CFTimeInterval) -> Void) {
        stop()
        onTick = handler
        link = CADisplayLink(target: self, selector: #selector(step(_:)))
        link?.add(to: .main, forMode: .common)
    }

    func stop() { link?.invalidate(); link = nil }

    @objc private func step(_ link: CADisplayLink) { onTick?(link.timestamp) }
}

// MARK: - Controller

@MainActor
final class TimeboxController: ObservableObject {

    enum PanelSide   { case left, right }
    enum HandleTarget { case start, end }

    // Internal joystick state — lives in a value type so writes are atomic
    private struct Joystick {
        let eventId: String
        let cx, cy: CGFloat        // zone center in global screen coords (= initial touch)
        var px, py: CGFloat        // live pointer in global screen coords
        var lastT:  CFTimeInterval
        var fracStart: Double = 0  // sub-minute accumulators (one per quadrant)
        var fracEnd:   Double = 0
        var fracPos:   Double = 0
    }

    @Published var events:       [TimeboxEvent]  = initialEvents
    @Published var editingId:    String?
    @Published var panelSide:    PanelSide?
    @Published var activeTarget: HandleTarget = .start
    @Published var panelVisible: Bool         = false
    @Published var eventFrames:  [String: CGRect] = [:]

    // Non-published: read in gesture closures to guard against duplicate touchDown
    private(set) var activeGestureEventId: String?

    private var joystick: Joystick?
    private let driver = DisplayLinkDriver()

    // MARK: Gesture lifecycle

    func touchDown(on event: TimeboxEvent, at globalPt: CGPoint) {
        driver.stop()
        editingId            = event.id
        panelVisible         = false
        panelSide            = nil
        activeTarget         = .start
        activeGestureEventId = event.id

        joystick = Joystick(
            eventId: event.id,
            cx: globalPt.x, cy: globalPt.y,
            px: globalPt.x, py: globalPt.y,
            lastT: CACurrentMediaTime()
        )
        driver.start { [weak self] t in
            DispatchQueue.main.async { self?.tick(t) }
        }
    }

    func touchMove(to globalPt: CGPoint) {
        guard joystick != nil else { return }
        joystick?.px = globalPt.x
        joystick?.py = globalPt.y
        guard let j = joystick else { return }

        let dist = hypot(globalPt.x - j.cx, globalPt.y - j.cy)
        guard dist > 14 else { return }  // dead zone before panels appear

        panelVisible = true
        panelSide    = (globalPt.x - j.cx) < 0 ? .left : .right
        activeTarget = (globalPt.y - j.cy) < 0 ? .start : .end
    }

    func touchUp() {
        driver.stop()
        joystick             = nil
        activeGestureEventId = nil
        // editingId stays set — the user dismisses by tapping the backdrop
    }

    func closeEdit() {
        driver.stop()
        joystick             = nil
        activeGestureEventId = nil
        editingId            = nil
        panelSide            = nil
        panelVisible         = false
    }

    // MARK: Panel button discrete steps

    func adjustStart(delta: Int) {
        mutate { ev in
            let ns = clamp(ev.startMinutes + delta, calStart * 60, ev.endMinutes - 1)
            ev.durationMinutes -= ns - ev.startMinutes
            ev.startMinutes     = ns
        }
    }

    func adjustEnd(delta: Int) {
        mutate { ev in
            let ne = clamp(ev.endMinutes + delta, ev.startMinutes + 1, calEnd * 60)
            ev.durationMinutes = ne - ev.startMinutes
        }
    }

    func shiftPosition(delta: Int) {
        mutate { ev in
            ev.startMinutes = clamp(
                ev.startMinutes + delta,
                calStart * 60,
                calEnd * 60 - ev.durationMinutes
            )
        }
    }

    private func mutate(transform: (inout TimeboxEvent) -> Void) {
        guard let id  = editingId,
              let idx = events.firstIndex(where: { $0.id == id }) else { return }
        transform(&events[idx])
    }

    // MARK: Display-link tick (~60 fps)
    //
    // Joystick model:
    //   ndx < 0  → left half  → resize mode
    //   ndx ≥ 0  → right half → move mode
    //   ndy < 0  → top half   → earlier / move up
    //   ndy ≥ 0  → bottom     → later  / move down
    //
    //   speed = ndy × |ndy| × maxSpeed   (quadratic: slow near center, fast near edge)
    //   Accumulate fractional minutes; apply integer steps each frame.
    //   Reset non-active accumulators on quadrant change → no ghost changes.

    private func tick(_ t: CFTimeInterval) {
        guard var j = joystick else { driver.stop(); return }

        let dt = min(t - j.lastT, 0.1)  // cap to prevent large jumps on tab-switches etc.
        j.lastT = t

        let ndx = Double(clamp((j.px - j.cx) / zoneRadius, -1, 1))
        let ndy = Double(clamp((j.py - j.cy) / zoneRadius, -1, 1))

        // Quadratic speed curve: sign(ndy) × ndy² × maxSpeed  (min/sec, signed)
        let speed = ndy * abs(ndy) * maxSpeed

        let isLeft = ndx < 0
        let isTop  = ndy < 0

        if isLeft && isTop {
            j.fracStart += speed * dt;  j.fracEnd = 0; j.fracPos = 0
        } else if isLeft {
            j.fracEnd += speed * dt;    j.fracStart = 0; j.fracPos = 0
        } else {
            j.fracPos += speed * dt;    j.fracStart = 0; j.fracEnd = 0
        }

        let ds = Int(j.fracStart)
        let de = Int(j.fracEnd)
        let dp = Int(j.fracPos)

        if (ds != 0 || de != 0 || dp != 0),
           let idx = events.firstIndex(where: { $0.id == j.eventId }) {

            var ev = events[idx]
            let origEnd = ev.endMinutes

            if ds != 0 {
                let ns = clamp(ev.startMinutes + ds, calStart * 60, origEnd - 1)
                ev.durationMinutes = origEnd - ns
                ev.startMinutes    = ns
            }
            if de != 0 {
                let ne = clamp(origEnd + de, ev.startMinutes + 1, calEnd * 60)
                ev.durationMinutes = ne - ev.startMinutes
            }
            if dp != 0 {
                ev.startMinutes = clamp(
                    ev.startMinutes + dp,
                    calStart * 60,
                    calEnd * 60 - ev.durationMinutes
                )
            }
            events[idx]  = ev
            j.fracStart -= Double(ds)
            j.fracEnd   -= Double(de)
            j.fracPos   -= Double(dp)
        }

        joystick = j
    }
}

// MARK: - Time Badge

private struct TimeBadgeView: View {
    let time:   String
    let active: Bool

    var body: some View {
        Text(time)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .fill(active ? Color.purple.opacity(0.28) : Color(white: 0.05))
                    .overlay {
                        RoundedRectangle(cornerRadius: 5)
                            .stroke(active ? Color.purple.opacity(0.42) : .white.opacity(0.09))
                    }
            }
    }
}

// MARK: - Panel Track (the 44×136 pill that appears beside the event)

private struct PanelTrackView: View {
    let isLeft: Bool
    let onUp:   () -> Void
    let onDown: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onUp) {
                Image(systemName: "chevron.up")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .buttonStyle(.plain)
            .frame(height: 30)

            Spacer()

            if isLeft {
                // Resize panel: simple horizontal divider between start / end handles
                Color.white.opacity(0.16).frame(width: 18, height: 1)
            } else {
                // Move panel: 3 grip lines
                VStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(.white.opacity(0.22))
                            .frame(width: 16, height: 1.5)
                    }
                }
            }

            Spacer()

            Button(action: onDown) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .buttonStyle(.plain)
            .frame(height: 30)
        }
        .frame(width: 44, height: panelH)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(.black.opacity(0.42))
                .overlay { RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.08)) }
        }
    }
}

// MARK: - Week Calendar

struct TimeboxPrototypeView: View {
    @StateObject private var ctrl = TimeboxController()

    private let totalH = CGFloat(calEnd - calStart) * calHH

    var body: some View {
        ZStack {
            // Backdrop: tapping anywhere outside an event closes editing
            if ctrl.editingId != nil {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { ctrl.closeEdit() }
                    .ignoresSafeArea()
            }

            VStack(spacing: 0) {
                dayHeader
                ScrollView(.vertical, showsIndicators: false) {
                    calendarGrid
                }
                // Disable scroll while editing so finger controls the joystick, not the scroll
                .scrollDisabled(ctrl.editingId != nil)
            }
        }
        .background(Color(red: 0.06, green: 0.06, blue: 0.10))
        // Collect reported event frames and store them in the controller
        .onPreferenceChange(EventFrameKey.self) { frames in
            DispatchQueue.main.async { ctrl.eventFrames = frames }
        }
        // Full-screen panel overlay (fixed position, above everything)
        .overlay { panelOverlay }
    }

    // MARK: Day header

    private var dayHeader: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 26)
            ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                Text(d)
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(i == todayIndex ? Color.purple : Color(white: 0.29))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
            }
        }
        .overlay(alignment: .bottom) {
            Color.white.opacity(0.06).frame(height: 1)
        }
    }

    // MARK: Calendar grid

    private var calendarGrid: some View {
        HStack(alignment: .top, spacing: 0) {
            timeGutter
            ForEach(Array(days.indices), id: \.self) { di in
                dayColumn(di: di).frame(maxWidth: .infinity)
            }
        }
        .frame(height: totalH)
    }

    private var timeGutter: some View {
        ZStack(alignment: .topTrailing) {
            Color.clear
            VStack(spacing: 0) {
                ForEach(calStart..<calEnd, id: \.self) { h in
                    Text(String(format: "%02d", h))
                        .font(.system(size: 7))
                        .foregroundStyle(Color(white: 0.24))
                        .frame(height: calHH, alignment: .top)
                }
            }
            .padding(.trailing, 3)
        }
        .frame(width: 26, height: totalH)
    }

    // MARK: Day column

    private func dayColumn(di: Int) -> some View {
        ZStack(alignment: .topLeading) {
            // Hour separator lines
            VStack(spacing: 0) {
                ForEach(0..<(calEnd - calStart), id: \.self) { _ in
                    VStack(spacing: 0) {
                        Color.white.opacity(0.055).frame(height: 1)
                        Color.clear.frame(height: calHH - 1)
                    }
                }
            }
            // Event tiles
            ForEach(ctrl.events.filter { $0.day == di }) { ev in
                eventTile(ev: ev)
            }
        }
        .frame(height: totalH)
        .overlay(alignment: .leading) {
            Color.white.opacity(0.05).frame(width: 1)
        }
    }

    // MARK: Event tile
    //
    // Uses a VStack spacer to position the tile accurately so that GeometryReader
    // can report the correct global frame (`.offset` alone would not update the
    // layout frame, making geo.frame(in: .global) incorrect).

    @ViewBuilder
    private func eventTile(ev: TimeboxEvent) -> some View {
        let top       = CGFloat(ev.startMinutes - calStart * 60) * (calHH / 60)
        let height    = max(CGFloat(ev.durationMinutes) * (calHH / 60) - 2, 8)
        let isEditing = ev.id == ctrl.editingId
        let isDimmed  = ctrl.editingId != nil && !isEditing

        VStack(spacing: 0) {
            // Spacer pushes the tile to the correct Y position
            Color.clear.frame(height: max(0, top + 1)).allowsHitTesting(false)

            // GeometryReader wraps the tile so its global frame is captured accurately
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 4)
                    .fill(isEditing
                        ? AnyShapeStyle(LinearGradient(
                            colors: [ev.color.opacity(0.93), ev.color.opacity(0.73)],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                        : AnyShapeStyle(ev.color.opacity(0.6))
                    )
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(ev.title)
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if height > 22 {
                                Text("\(timeFmt(ev.startMinutes))–\(timeFmt(ev.endMinutes))")
                                    .font(.system(size: 7))
                                    .foregroundStyle(.white.opacity(0.72))
                            }
                        }
                        .padding(2)
                    }
                    .padding(.horizontal, 1)
                    // Report this tile's global frame so the panel overlay can position itself
                    .preference(key: EventFrameKey.self, value: [ev.id: geo.frame(in: .global)])
            }
            .frame(height: height)
            .opacity(isDimmed ? 0.32 : 1)
            .saturation(isDimmed ? 0.38 : 1)
            .allowsHitTesting(!isDimmed)
            // Joystick gesture — high priority so it beats the ScrollView's pan recognizer
            .highPriorityGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { val in
                        // Guard: call touchDown only at the start of a new gesture.
                        // activeGestureEventId is set to ev.id during the gesture,
                        // so subsequent onChanged calls skip re-initialisation.
                        if ctrl.activeGestureEventId != ev.id {
                            ctrl.touchDown(on: ev, at: val.startLocation)
                        }
                        ctrl.touchMove(to: val.location)
                    }
                    .onEnded { _ in ctrl.touchUp() }
            )

            Spacer().allowsHitTesting(false)
        }
        .frame(height: totalH, alignment: .top)
    }

    // MARK: Panel overlay
    //
    // Shown full-screen so it can escape the column's clipping bounds.
    // Positioned using the stored global frame of the editing event.

    @ViewBuilder
    private var panelOverlay: some View {
        if let id   = ctrl.editingId,
           let ev   = ctrl.events.first(where: { $0.id == id }),
           ctrl.panelVisible,
           let side  = ctrl.panelSide,
           let frame = ctrl.eventFrames[id] {

            let screenH = UIScreen.main.bounds.height
            let trackTop = clamp(frame.midY - panelH / 2, 28.0, screenH - panelH - 28)
            let trackCenterY = trackTop + panelH / 2
            // Centre the 44pt-wide panel track to the left or right of the event
            let panelCenterX: CGFloat = side == .left
                ? frame.minX - 28   // 44/2 + 6pt gap
                : frame.maxX + 28

            let isLeft = side == .left

            GeometryReader { geo in
                // Event frames are global, .position() is local: subtract the overlay's
                // own global origin so the panel lands beside the event even though this
                // view sits below the navigation bar and the Woche/Monat/Timebox picker.
                let origin = geo.frame(in: .global).origin

                // VStack: badge → track → badge, all centred on trackCenterY
                // Because the track occupies the middle of the VStack (badges above/below),
                // .position(y: trackCenterY) correctly centres the track at the event midpoint.
                VStack(spacing: 5) {
                    TimeBadgeView(
                        time: timeFmt(ev.startMinutes),
                        active: isLeft && ctrl.activeTarget == .start
                    )
                    PanelTrackView(
                        isLeft: isLeft,
                        onUp: {
                            isLeft ? ctrl.adjustStart(delta: -1) : ctrl.shiftPosition(delta: -15)
                        },
                        onDown: {
                            isLeft ? ctrl.adjustEnd(delta: 1) : ctrl.shiftPosition(delta: 15)
                        }
                    )
                    TimeBadgeView(
                        time: timeFmt(ev.endMinutes),
                        active: isLeft && ctrl.activeTarget == .end
                    )
                }
                .position(x: panelCenterX - origin.x, y: trackCenterY - origin.y)
            }
            .ignoresSafeArea()
            .allowsHitTesting(true)
        }
    }
}

#Preview {
    TimeboxPrototypeView()
}
