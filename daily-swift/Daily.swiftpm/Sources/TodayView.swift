import SwiftUI
import UIKit

// MARK: - Heute / Dashboard

struct TodayView: View {
    @EnvironmentObject var store: Store
    @State private var weatherIndex = 0
    @State private var showMic = false
    @StateObject private var backgroundSpeech = SpeechManager()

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
                        .background(backgroundSpeech.isRecording ? Color.red : Color.accent)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(Color.red.opacity(backgroundSpeech.isRecording ? 0.45 : 0), lineWidth: 8)
                                .scaleEffect(backgroundSpeech.isRecording ? 1.25 : 1.0)
                                .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                                           value: backgroundSpeech.isRecording)
                        )
                        .shadow(color: (backgroundSpeech.isRecording ? Color.red : Color.accent).opacity(0.4), radius: 12, y: 4)
                }
                .onLongPressGesture(minimumDuration: 0.2, maximumDistance: 40) {
                } onPressingChanged: { pressing in
                    if pressing {
                        startBackgroundCapture()
                    } else {
                        finishBackgroundCapture()
                    }
                }
                .padding(.bottom, 20)
            }
            .navigationTitle("Heute")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .sheet(isPresented: $showMic) { QuickCaptureSheet() }
            .onAppear { backgroundSpeech.requestAuth() }
            .onDisappear { backgroundSpeech.stop() }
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

    private func startBackgroundCapture() {
        guard !backgroundSpeech.isRecording else { return }
        backgroundSpeech.start()
    }

    private func finishBackgroundCapture() {
        guard backgroundSpeech.isRecording || !backgroundSpeech.transcript.isEmpty else { return }
        backgroundSpeech.stop()
        let transcript = backgroundSpeech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !transcript.isEmpty else { return }
        store.addNote(transcript, body: transcript)
        haptic(.medium)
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
