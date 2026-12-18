import SwiftUI
import UIKit

// MARK: - Heute / Dashboard

struct TodayView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var systemCalendar: SystemCalendar
    @State private var weatherIndex = 0
    @State private var showMic = false
    @State private var showNotificationSettings = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Color.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 0) {
                        TabView(selection: $weatherIndex) {
                            ForEach(Array(store.weather.enumerated()), id: \.element.id) { idx, w in
                                WeatherFullBleedHeader(day: w).tag(idx)
                            }
                        }
                        .frame(height: 360)
                        .tabViewStyle(.page(indexDisplayMode: .never))
                        .overlay(alignment: .bottom) {
                            DayScrubberBar(count: store.weather.count, index: weatherIndex)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 14)
                        }

                        VStack(alignment: .leading, spacing: 18) {
                            BriefingCard()

                            VStack(alignment: .leading, spacing: 10) {
                                let dayLabel = store.weather.isEmpty ? "Heute" : store.weather[min(weatherIndex, store.weather.count - 1)].label
                                let dayEvents = eventsForWeatherIndex(weatherIndex)

                                SectionHeader("Tagesplan · \(dayLabel)")
                                VStack(spacing: 0) {
                                    if dayEvents.isEmpty {
                                        Text("Keine Termine")
                                            .font(.system(size: 14))
                                            .foregroundColor(.text2)
                                            .padding(.vertical, 12)
                                            .padding(.horizontal, 14)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    } else {
                                        ForEach(dayEvents) { ev in CalEventRow(ev: ev) }
                                    }
                                }
                                .background(Color.bgElev).cornerRadius(12)
                            }

                            // Apple-Kalender + Erinnerungen: nur für heute.
                            if weatherIndex == 0 {
                                AppleTodaySection()
                            }

                            SectionHeader("Flexibel heute")
                            VStack(spacing: 0) {
                                ForEach(store.flexTodos) { t in
                                    FlexRow(task: t).onTapGesture { store.toggleFlex(t) }
                                }
                            }
                            .background(Color.bgElev).cornerRadius(14)

                            Color.clear.frame(height: 90)
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 4)
                    }
                }
                .ignoresSafeArea(edges: .top)

                Button { showMic = true } label: {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.bg)
                        .frame(width: 60, height: 60)
                        .background(Color.accent)
                        .clipShape(Circle())
                        .shadow(color: Color.accent.opacity(0.4), radius: 12, y: 4)
                }
                .padding(.bottom, 20)
            }
            .navigationTitle("Heute")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showNotificationSettings = true } label: {
                        Image(systemName: "bell")
                    }
                    .accessibilityLabel("Benachrichtigungen")
                }
            }
            .sheet(isPresented: $showMic) { QuickCaptureSheet() }
            .sheet(isPresented: $showNotificationSettings) { NotificationSettingsView() }
        }
    }

    private func eventsForWeatherIndex(_ idx: Int) -> [CalEvent] {
        let calendar = Calendar.current
        let todayWeekday = calendar.component(.weekday, from: Date())
        let todayDay = (todayWeekday + 5) % 7
        let targetDay = (todayDay + idx) % 7

        return store.calendarEvents.filter { $0.day == targetDay }
            .sorted { $0.startMinutes < $1.startMinutes }
    }
}

struct SectionHeader: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 12.5, weight: .medium))
            .foregroundColor(.text2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WeatherFullBleedHeader: View {
    let day: WeatherDay
    var body: some View {
        VStack(spacing: 0) {
            Text(day.label.uppercased())
                .font(.system(size: 14, weight: .semibold))
                .tracking(1.5)
                .foregroundColor(.white.opacity(0.85))

            Spacer(minLength: 10)

            // Mitte: großes Wettersymbol + Temperatur füllen die Fläche
            Image(systemName: day.symbol)
                .font(.system(size: 84))
                .symbolRenderingMode(.multicolor)
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)

            Text("\(day.temp)°")
                .font(.system(size: 92, weight: .semibold))
                .foregroundColor(.white)
                .padding(.top, 6)

            Text(day.desc)
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.white.opacity(0.9))
                .multilineTextAlignment(.center)
                .padding(.top, 2)

            Spacer(minLength: 14)

            // Outfit-Empfehlung als Pille unten
            HStack(spacing: 8) {
                Image(systemName: "tshirt.fill")
                    .font(.system(size: 14))
                Text(day.outfit)
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .foregroundColor(.white.opacity(0.95))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.14))
            .clipShape(Capsule())
            .padding(.bottom, 30)
        }
        .padding(.horizontal, 24)
        .padding(.top, 54)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .background(weatherGradient(for: day))
    }

    private func weatherGradient(for day: WeatherDay) -> LinearGradient {
        let colors: (top: Color, middle: Color)

        if day.rainy || day.symbol == "cloud.rain.fill" {
            colors = (
                Color(red: 0.20, green: 0.26, blue: 0.36),
                Color(red: 0.08, green: 0.11, blue: 0.17)
            )
        } else if day.symbol == "sun.max.fill" {
            colors = (
                Color(red: 0.26, green: 0.52, blue: 0.85),
                Color(red: 0.13, green: 0.24, blue: 0.46)
            )
        } else if day.symbol == "cloud.fill" {
            colors = (
                Color(red: 0.28, green: 0.33, blue: 0.40),
                Color(red: 0.12, green: 0.15, blue: 0.20)
            )
        } else {
            colors = (
                Color(red: 0.30, green: 0.42, blue: 0.58),
                Color(red: 0.13, green: 0.19, blue: 0.30)
            )
        }

        return LinearGradient(
            stops: [
                .init(color: colors.top, location: 0.0),
                .init(color: colors.middle, location: 0.45),
                .init(color: colors.middle.opacity(0.72), location: 0.78),
                .init(color: .black, location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

struct DayScrubberBar: View {
    let count: Int
    let index: Int

    private let trackHeight: CGFloat = 6
    private let markerWidth: CGFloat = 22

    var body: some View {
        GeometryReader { geometry in
            let availableWidth = geometry.size.width
            let travelWidth = max(0, availableWidth - markerWidth)
            let clampedCount = max(1, count)
            let clampedIndex = min(max(0, index), clampedCount - 1)
            let progress = Double(clampedIndex) / Double(max(1, clampedCount - 1))
            let markerCenterX = travelWidth * progress + markerWidth / 2

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(height: trackHeight)

                Capsule()
                    .fill(clampedIndex == 0 ? Color.orange : Color.white.opacity(0.9))
                    .frame(width: markerWidth, height: trackHeight)
                    .position(x: markerCenterX, y: trackHeight / 2)
            }
            .frame(width: availableWidth, height: trackHeight)
        }
        .frame(height: trackHeight)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: index)
    }
}

struct OutfitCard: View {
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "tshirt.fill")
                .font(.system(size: 17)).foregroundColor(.accent)
                .frame(width: 34, height: 34).background(Color.accentSoft).cornerRadius(8)
            Text(text).font(.system(size: 14))
            Spacer()
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(Color.bgElev).cornerRadius(14)
    }
}

struct TimelineRow: View {
    let ev: PlanEvent
    var body: some View {
        HStack(spacing: 9) {
            Text(ev.time)
                .font(.system(size: 12)).foregroundColor(.text2)
                .frame(width: 46, alignment: .trailing)
            Circle().fill(ev.cat.color).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(ev.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(ev.now ? .accent : .white)
                Text(ev.meta).font(.system(size: 11.5)).foregroundColor(.text2)
            }
            Spacer()
        }
        .padding(.vertical, 9).padding(.horizontal, 14)
        .background(ev.now ? Color.accentSoft : Color.clear)
        .overlay(Divider().background(Color.text3.opacity(0.4)), alignment: .bottom)
    }
}

struct CalEventRow: View {
    let ev: CalEvent
    var body: some View {
        HStack(spacing: 9) {
            Text(ev.startLabel)
                .font(.system(size: 12)).foregroundColor(.text2)
                .frame(width: 46, alignment: .trailing)
            Circle().fill(ev.cat.color).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(ev.title)
                    .font(.system(size: 14, weight: .medium))
                Text("bis \(ev.endLabel)")
                    .font(.system(size: 11.5)).foregroundColor(.text2)
            }
            Spacer()
        }
        .padding(.vertical, 9).padding(.horizontal, 14)
        .overlay(Divider().background(Color.text3.opacity(0.4)), alignment: .bottom)
    }
}

struct FlexRow: View {
    let task: TaskItem
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(task.done ? Color.accent : Color.text3, lineWidth: 1.5)
                    .frame(width: 22, height: 22)
                if task.done {
                    Circle().fill(Color.accent).frame(width: 22, height: 22)
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundColor(.bg)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(task.title)
                    .font(.system(size: 15.5, weight: .medium))
                    .foregroundColor(task.done ? .text2 : .white)
                    .strikethrough(task.done)
                Text(task.meta).font(.system(size: 12.5)).foregroundColor(.text2)
            }
            Spacer()
        }
        .padding(.vertical, 11).padding(.horizontal, 14)
        .contentShape(Rectangle())
        .overlay(Divider().background(Color.text3.opacity(0.4)), alignment: .bottom)
    }
}

// MARK: - Apple-Kalender und Erinnerungen (heute)

struct AppleTodaySection: View {
    @EnvironmentObject var systemCalendar: SystemCalendar
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if systemCalendar.needsPermission {
                connectCard
            }

            if systemCalendar.eventAccess == .granted {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader("Apple-Kalender · heute")
                    VStack(spacing: 0) {
                        if systemCalendar.todayEvents.isEmpty {
                            emptyRow("Keine Termine im Apple-Kalender")
                        } else {
                            ForEach(systemCalendar.todayEvents) { ev in SystemEventRow(ev: ev) }
                        }
                    }
                    .background(Color.bgElev).cornerRadius(12)
                }
            }

            if systemCalendar.reminderAccess == .granted {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader("Erinnerungen · heute fällig")
                    VStack(spacing: 0) {
                        if systemCalendar.todayReminders.isEmpty {
                            emptyRow("Keine fälligen Erinnerungen")
                        } else {
                            ForEach(systemCalendar.todayReminders) { r in SystemReminderRow(reminder: r) }
                        }
                    }
                    .background(Color.bgElev).cornerRadius(12)
                }
            }

            if systemCalendar.anyDenied && !systemCalendar.needsPermission {
                deniedHint
            }
        }
    }

    private func emptyRow(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundColor(.text2)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Erster Kontakt: erklärt kurz, was passiert, bevor iOS fragt.
    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "calendar.badge.checkmark")
                    .font(.system(size: 18)).foregroundColor(.accent)
                    .frame(width: 34, height: 34).background(Color.accentSoft).cornerRadius(8)
                Text("Kalender & Erinnerungen verbinden")
                    .font(.system(size: 15.5, weight: .semibold))
            }
            Text("Daily liest deine heutigen Termine und fälligen Erinnerungen aus den Apple-Apps. Nur lesen, nichts wird geändert oder gespeichert.")
                .font(.system(size: 13)).foregroundColor(.text2)
            if let err = systemCalendar.requestError {
                Text("iOS hat die Abfrage abgelehnt: \(err)")
                    .font(.system(size: 12)).foregroundColor(.redA)
            }
            Button {
                Task { await systemCalendar.requestAccess() }
            } label: {
                Text("Zugriff erlauben")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.bg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.accent)
                    .cornerRadius(10)
            }
        }
        .padding(14)
        .background(Color.bgElev).cornerRadius(14)
    }

    /// iOS fragt nur einmal. Danach geht es nur noch über die Einstellungen.
    private var deniedHint: some View {
        let what: String
        switch (systemCalendar.eventAccess == .denied, systemCalendar.reminderAccess == .denied) {
        case (true, true): what = "Kalender und Erinnerungen"
        case (true, false): what = "Kalender"
        default: what = "Erinnerungen"
        }
        return Button {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "lock.fill").font(.system(size: 12))
                Text("Kein Zugriff auf \(what). In den Einstellungen erlauben")
                    .font(.system(size: 12.5))
                    .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 11))
            }
            .foregroundColor(.text2)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Color.bgElev).cornerRadius(12)
        }
    }
}

struct SystemEventRow: View {
    let ev: SystemEvent

    private static let timeFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private var timeLabel: String {
        if ev.isAllDay { return "ganzt." }
        // Begann gestern (z. B. Nachtschicht): statt Uhrzeit von gestern "seit".
        if ev.start < Calendar.current.startOfDay(for: Date()) { return "seit" }
        return Self.timeFormat.string(from: ev.start)
    }

    private var metaLabel: String {
        var parts: [String] = []
        if !ev.isAllDay { parts.append("bis \(Self.timeFormat.string(from: ev.end))") }
        if let loc = ev.location { parts.append(loc) }
        parts.append(ev.calendarTitle)
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 9) {
            Text(timeLabel)
                .font(.system(size: 12)).foregroundColor(.text2)
                .frame(width: 46, alignment: .trailing)
            Circle().fill(ev.color).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(ev.title)
                    .font(.system(size: 14, weight: .medium))
                Text(metaLabel)
                    .font(.system(size: 11.5)).foregroundColor(.text2)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.vertical, 9).padding(.horizontal, 14)
        .overlay(Divider().background(Color.text3.opacity(0.4)), alignment: .bottom)
    }
}

struct SystemReminderRow: View {
    let reminder: SystemReminder

    private static let timeFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "EEE d. MMM"
        return f
    }()

    private var metaLabel: String {
        var parts: [String] = []
        if let due = reminder.due {
            if reminder.isOverdue {
                parts.append("überfällig seit \(Self.dayFormat.string(from: due))")
            } else if reminder.hasTime {
                parts.append(Self.timeFormat.string(from: due))
            } else {
                parts.append("heute")
            }
        }
        parts.append(reminder.listTitle)
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            Circle().stroke(reminder.color, lineWidth: 1.5)
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(reminder.title)
                    .font(.system(size: 15.5, weight: .medium))
                Text(metaLabel)
                    .font(.system(size: 12.5))
                    .foregroundColor(reminder.isOverdue ? .redA : .text2)
            }
            Spacer()
        }
        .padding(.vertical, 11).padding(.horizontal, 14)
        .overlay(Divider().background(Color.text3.opacity(0.4)), alignment: .bottom)
    }
}
