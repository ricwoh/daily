import SwiftUI

// MARK: - Heute / Tagesband (Claude Design · Daily.dc.html)

struct TodayView: View {
    @EnvironmentObject var store: Store
    @State private var weatherIndex = 0
    @State private var showMic = false
    @State private var showRoutine = false
    @State private var fillGap: PlanGap? = nil
    @State private var selectedEvent: CalEvent? = nil
    @State private var toast: String? = nil

    private let dayNames = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.bg.ignoresSafeArea()

            // Sanfter Akzent-Glow oben, wie im Design
            RadialGradient(
                colors: [Color.accent.opacity(0.16), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 320
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                        .padding(.horizontal, Nocturne.padX)
                        .padding(.top, 8)

                    nowCard
                        .padding(.horizontal, Nocturne.padX)
                        .padding(.top, 16)

                    weatherStrip
                        .padding(.top, 16)

                    if store.showOutfit, let day = currentWeather {
                        HStack(spacing: 10) {
                            Image(systemName: "tshirt")
                                .font(.system(size: 15))
                                .foregroundColor(.accent)
                            Text("\(day.desc) · \(day.outfit)")
                                .font(.system(size: 12.5))
                                .foregroundColor(.text2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, Nocturne.padX)
                        .padding(.top, 12)
                    }

                    if store.briefingOpen {
                        briefingCard
                            .padding(.horizontal, Nocturne.padX)
                            .padding(.top, 18)
                    }

                    NocturneSectionLabel(
                        text: "Tagesband · \(planDayLabel)",
                        trailing: planSummary
                    )
                    .padding(.horizontal, Nocturne.padX)
                    .padding(.top, 24)
                    .padding(.bottom, 10)

                    timeline
                        .padding(.horizontal, Nocturne.padX)

                    NocturneSectionLabel(text: "Flexibel heute")
                        .padding(.horizontal, Nocturne.padX)
                        .padding(.top, 22)
                        .padding(.bottom, 8)

                    flexList
                        .padding(.horizontal, Nocturne.padX)

                    Color.clear.frame(height: 110)
                }
            }

            Button { showMic = true } label: {
                Image(systemName: "mic.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(.accentLight)
                    .frame(width: 60, height: 60)
                    .background(Color.bgElev)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.accent, lineWidth: 1))
                    .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
            }
            .padding(.bottom, 18)

            if let toast {
                Text(toast)
                    .font(.system(size: 13))
                    .foregroundColor(.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.bgElev2)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(Color.edgeMuted, lineWidth: 1)
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $showMic) { QuickCaptureSheet() }
        .sheet(isPresented: $showRoutine) { RoutineSheet() }
        .sheet(item: $selectedEvent) { EventEditorSheet(event: $0) }
        .sheet(item: $fillGap) { gap in
            GapFillSheet(gap: gap) { task in
                store.planTask(task, into: gap)
                fillGap = nil
                flashToast("„\(task.title)“ eingeplant")
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(headerKicker.uppercased())
                    .font(.system(size: 11, weight: .medium))
                    .tracking(1.4)
                    .foregroundColor(.text3)
                Text(headerDate)
                    .font(.system(size: 26, weight: .medium))
                    .tracking(-0.4)
                    .foregroundColor(.textPrimary)
            }
            Spacer()
            NocturneIconButton(systemName: "slider.horizontal.3") {
                showRoutine = true
            }
        }
    }

    private var headerKicker: String {
        if weatherIndex == 0 {
            let cal = Calendar.current
            let weekday = cal.component(.weekday, from: Date())
            let name = dayNames[(weekday + 5) % 7]
            let week = cal.component(.weekOfYear, from: Date())
            return "\(name) · KW \(week)"
        }
        return "Vorschau"
    }

    private var headerDate: String {
        if weatherIndex == 0 {
            let f = DateFormatter()
            f.locale = Locale(identifier: "de_DE")
            f.dateFormat = "d. MMMM"
            return f.string(from: Date())
        }
        return "\(currentWeather?.label ?? "Tag") · Plan"
    }

    // MARK: - Jetzt

    private var nowCard: some View {
        let now = store.nowMinutes
        let ev = store.currentEvent(on: store.todayWeekday)
        return NocturneCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Circle().fill(Color.accent).frame(width: 7, height: 7)
                    Text("JETZT")
                        .font(.system(size: 11, weight: .medium))
                        .tracking(1.2)
                        .foregroundColor(.accent)
                    Text(Self.fmt(now))
                        .font(.system(size: 11))
                        .foregroundColor(.text3)
                        .monospacedDigit()
                }
                Text(ev?.title ?? "Freier Block")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundColor(.textPrimary)
                    .padding(.top, 8)
                Text(nowMeta(for: ev, now: now))
                    .font(.system(size: 12.5))
                    .foregroundColor(.text2)
                    .padding(.top, 3)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.365, green: 0.322, blue: 0.580), .accentMid],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: geo.size.width * progress(for: ev, now: now))
                    }
                }
                .frame(height: 3)
                .padding(.top, 12)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 14)
        }
    }

    private func nowMeta(for ev: CalEvent?, now: Int) -> String {
        guard let ev else {
            return "Nichts geplant — Lücke im Tagesband füllen"
        }
        let left = max(0, ev.endMinutes - now)
        return "bis \(ev.endLabel) · \(ev.cat.label) · \(left) min übrig"
    }

    private func progress(for ev: CalEvent?, now: Int) -> CGFloat {
        guard let ev, ev.durationMinutes > 0 else { return 0 }
        return CGFloat(max(0, min(1, Double(now - ev.startMinutes) / Double(ev.durationMinutes))))
    }

    // MARK: - Wetter

    private var weatherStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(store.weather.enumerated()), id: \.element.id) { idx, day in
                    let selected = idx == weatherIndex
                    Button {
                        weatherIndex = idx
                    } label: {
                        VStack(spacing: 5) {
                            Text(day.label)
                                .font(.system(size: 11))
                                .tracking(0.6)
                                .foregroundColor(.text2)
                            Image(systemName: day.symbol)
                                .font(.system(size: 18))
                                .foregroundColor(selected ? .accentLight : .text2)
                                .symbolRenderingMode(.hierarchical)
                            Text("\(day.temp)°")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.textPrimary)
                        }
                        .frame(width: 60)
                        .padding(.vertical, 9)
                        .background(selected ? Color.accentSoft : Color.bgElev)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(selected ? Color.accent : Color.hairline, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Nocturne.padX)
        }
    }

    // MARK: - Briefing

    private var briefingCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13))
                Text("BRIEFING")
                    .font(.system(size: 11, weight: .medium))
                    .tracking(1.2)
            }
            .foregroundColor(.accentLight)

            Text(store.briefingText)
                .font(.system(size: 13.5))
                .foregroundColor(.textPrimary)
                .lineSpacing(3)
                .padding(.top, 8)

            HStack(spacing: 8) {
                Button {
                    store.briefingOpen = false
                    flashToast("Tag umgeplant · 2 Blöcke verschoben")
                } label: {
                    Text("Umplanen")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(.accentLight)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.accent, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    store.briefingOpen = false
                } label: {
                    Text("Passt so")
                        .font(.system(size: 12.5))
                        .foregroundColor(.text2)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 12)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 14)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.259, green: 0.227, blue: 0.416).opacity(0.55),
                    Color.bgElev.opacity(0.9)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: Nocturne.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Nocturne.radiusCard, style: .continuous)
                .stroke(Color(red: 0.259, green: 0.227, blue: 0.416), lineWidth: 1)
        )
    }

    // MARK: - Timeline

    private var timeline: some View {
        let items = store.planBand(for: planWeekday)
        return VStack(spacing: 0) {
            ForEach(items) { item in
                HStack(alignment: .top, spacing: 11) {
                    Text(item.timeLabel)
                        .font(.system(size: 11))
                        .foregroundColor(item.isNow ? .accentLight : .text3)
                        .monospacedDigit()
                        .frame(width: 38, alignment: .trailing)
                        .padding(.top, 12)

                    VStack(spacing: 0) {
                        Circle()
                            .fill(item.dot)
                            .frame(width: 7, height: 7)
                            .shadow(color: item.isNow ? Color.accent.opacity(0.45) : .clear, radius: 4)
                            .padding(.top, 14)
                        Rectangle()
                            .fill(Color.white.opacity(0.14))
                            .frame(width: 1)
                            .frame(maxHeight: .infinity)
                    }
                    .frame(width: 9)

                    Group {
                        switch item.kind {
                        case .gap(let gap):
                            Button {
                                fillGap = gap
                            } label: {
                                HStack {
                                    Text("Lücke · \(Self.dur(gap.lengthMinutes))")
                                        .font(.system(size: 12.5))
                                    Spacer()
                                    Image(systemName: "plus")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(.accent)
                                }
                                .foregroundColor(.text2)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(Color.accent.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                                )
                            }
                            .buttonStyle(.plain)

                        case .event(let ev):
                            let done = store.isEventDone(ev)
                            HStack(alignment: .top, spacing: 11) {
                                Button {
                                    store.toggleEventDone(ev)
                                } label: {
                                    NocturneCheck(done: done)
                                }
                                .buttonStyle(.plain)
                                .padding(.top, 1)

                                Button {
                                    selectedEvent = ev
                                } label: {
                                    HStack(alignment: .top) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(ev.title)
                                                .font(.system(size: 15, weight: .medium))
                                                .foregroundColor(done ? .text3 : .textPrimary)
                                                .strikethrough(done)
                                            Text("bis \(ev.endLabel) · \(Self.dur(ev.durationMinutes)) · \(ev.cat.label)")
                                                .font(.system(size: 11.5))
                                                .foregroundColor(.text3)
                                        }
                                        Spacer(minLength: 4)
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12))
                                            .foregroundColor(.text2)
                                            .padding(.top, 4)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 11)
                            .background(ev.cat.color.opacity(item.isNow ? 0.22 : 0.10))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(item.isNow ? Color.accent.opacity(0.5) : Color.hairline, lineWidth: 1)
                            )
                            .overlay(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(ev.cat.color)
                                    .frame(width: 2)
                                    .padding(.vertical, 1)
                            }
                        }
                    }
                    .padding(.bottom, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // MARK: - Flex

    private var flexList: some View {
        NocturneCard {
            VStack(spacing: 0) {
                ForEach(Array(store.flexTodos.enumerated()), id: \.element.id) { idx, task in
                    Button {
                        store.toggleFlex(task)
                    } label: {
                        HStack(spacing: 12) {
                            NocturneCheck(done: task.done)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(task.title)
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundColor(task.done ? .text3 : .textPrimary)
                                    .strikethrough(task.done)
                                Text(task.meta)
                                    .font(.system(size: 11.5))
                                    .foregroundColor(.text3)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 13)
                    }
                    .buttonStyle(.plain)
                    if idx < store.flexTodos.count - 1 {
                        Divider().background(Color.white.opacity(0.08))
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private var currentWeather: WeatherDay? {
        guard !store.weather.isEmpty else { return nil }
        return store.weather[min(weatherIndex, store.weather.count - 1)]
    }

    private var planWeekday: Int {
        (store.todayWeekday + weatherIndex) % 7
    }

    private var planDayLabel: String {
        currentWeather?.label ?? "Heute"
    }

    private var planSummary: String {
        let evs = store.eventsOn(planWeekday)
        let total = evs.reduce(0) { $0 + $1.durationMinutes }
        return "\(evs.count) Blöcke · \(Self.dur(total))"
    }

    private func flashToast(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            await MainActor.run {
                withAnimation { if toast == text { toast = nil } }
            }
        }
    }

    static func fmt(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    static func dur(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        if minutes % 60 == 0 { return "\(minutes / 60) h" }
        return "\(minutes / 60) h \(minutes % 60) min"
    }
}

// MARK: - Routine-Sheet

struct RoutineSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Das Skript baut den Tag aus diesem Schema. Die KI greift nur bei Abweichungen ein.")
                            .font(.system(size: 12.5))
                            .foregroundColor(.text2)
                            .padding(.bottom, 4)

                        ForEach($store.routine) { $row in
                            HStack(spacing: 11) {
                                Circle().fill(row.cat.color).frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.title)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(row.on ? .textPrimary : .text3)
                                    Text(row.meta)
                                        .font(.system(size: 11.5))
                                        .foregroundColor(.text3)
                                }
                                Spacer()
                                Toggle("", isOn: $row.on)
                                    .labelsHidden()
                                    .tint(.accent)
                            }
                            .padding(12)
                            .background(Color.bgElev)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .nocturneHairline(10)
                        }

                        NocturneOutlineButton(title: "Tag neu bauen") {
                            store.briefingOpen = true
                            dismiss()
                        }
                        .padding(.top, 8)
                    }
                    .padding(18)
                }
            }
            .navigationTitle("Wochen-Routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Lücke füllen

struct GapFillSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let gap: PlanGap
    let onPick: (TaskItem) -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                Color.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(TodayView.fmt(gap.startMinutes)) · \(TodayView.dur(gap.lengthMinutes)) offen")
                            .font(.system(size: 12.5))
                            .foregroundColor(.text2)
                            .padding(.bottom, 4)

                        ForEach(store.poolTasks) { task in
                            Button {
                                onPick(task)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: task.important ? "exclamationmark.circle.fill" : "circle.dashed")
                                        .foregroundColor(task.important ? .accent : .text3)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(task.title)
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundColor(.textPrimary)
                                        Text(task.meta)
                                            .font(.system(size: 11))
                                            .foregroundColor(.text3)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.right")
                                        .foregroundColor(.text2)
                                }
                                .padding(12)
                                .background(Color.bg)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .nocturneHairline(10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(18)
                }
            }
            .navigationTitle("Lücke füllen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
