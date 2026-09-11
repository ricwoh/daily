import SwiftUI
import Speech
import AVFoundation

// MARK: - Schnellerfassung (Mic-Button)
// Swift Playgrounds braucht NSMicrophoneUsageDescription und NSSpeechRecognitionUsageDescription in den App-Settings.

@MainActor
final class SpeechManager: ObservableObject {
    @Published var transcript = ""
    @Published var isRecording = false
    @Published var authorized = false
    @Published var micAuthorized = false
    @Published var level: CGFloat = 0
    @Published var errorMessage: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE"))
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let engine = AVAudioEngine()
    private var hasInputTap = false
    private var wantsRecording = false
    private var receivedAudioFrames = false

    func requestAuth() {
        requestSpeechAuth(startAfterAuthorization: false)
    }

    func start() {
        wantsRecording = true
        guard !isRecording else { return }
        ensureSpeechAuthorization(startAfterAuthorization: true)
    }

    func stop() {
        wantsRecording = false
        finishRecording(cancelTask: true)
    }

    private func ensureSpeechAuthorization(startAfterAuthorization: Bool) {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            requestSpeechAuth(startAfterAuthorization: startAfterAuthorization)
            return
        }

        authorized = true
        ensureMicrophoneAuthorization(startAfterAuthorization: startAfterAuthorization)
    }

    private func ensureMicrophoneAuthorization(startAfterAuthorization: Bool) {
        switch AVAudioSession.sharedInstance().recordPermission {
        case .granted:
            micAuthorized = true
            errorMessage = nil
            if startAfterAuthorization && wantsRecording {
                beginRecording()
            }
        case .denied:
            micAuthorized = false
            errorMessage = "Bitte Mikrofon in den Einstellungen erlauben."
            level = 0
        case .undetermined:
            AVAudioApplication.requestRecordPermission { [weak self] granted in
                Task { @MainActor in
                    guard let self else { return }
                    self.micAuthorized = granted
                    if granted {
                        self.errorMessage = nil
                        if startAfterAuthorization && self.wantsRecording {
                            self.beginRecording()
                        }
                    } else {
                        self.errorMessage = "Bitte Mikrofon in den Einstellungen erlauben."
                        self.level = 0
                    }
                }
            }
        @unknown default:
            micAuthorized = false
            errorMessage = "Mikrofon-Berechtigung konnte nicht geprüft werden."
            level = 0
        }
    }

    private func beginRecording() {
        guard authorized && micAuthorized else {
            ensureSpeechAuthorization(startAfterAuthorization: true)
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "Spracherkennung für Deutsch ist gerade nicht verfügbar."
            level = 0
            return
        }

        finishRecording(cancelTask: true, markStopped: false)
        transcript = ""
        errorMessage = nil
        receivedAudioFrames = false

        let audioSession = AVAudioSession.sharedInstance()
        do {
            // .default statt .measurement: zuverlässigeres Mikrofon-Routing auf dem iPad
            try audioSession.setCategory(.record, mode: .default, options: [.duckOthers])
            try audioSession.setActive(true)

            let inputNode = engine.inputNode
            let recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
            recognitionRequest.shouldReportPartialResults = true
            request = recognitionRequest

            let recordingFormat = inputNode.outputFormat(forBus: 0)
            guard recordingFormat.sampleRate > 0, recordingFormat.channelCount > 0 else {
                errorMessage = "Mikrofon liefert kein Signal — bitte Berechtigung prüfen."
                finishRecording(cancelTask: true)
                return
            }

            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self, weak recognitionRequest] buffer, _ in
                recognitionRequest?.append(buffer)
                let frames = Int(buffer.frameLength)
                guard frames > 0 else { return }
                Task { @MainActor in
                    self?.receivedAudioFrames = true
                }
                guard let channel = buffer.floatChannelData?[0] else { return }
                var sum: Float = 0
                for i in 0..<frames {
                    let s = channel[i]
                    sum += s * s
                }
                let rms = sqrt(sum / Float(frames))
                let normalized = CGFloat(min(1, max(0, rms * 12)))
                Task { @MainActor in
                    guard let self else { return }
                    self.level = self.level * 0.6 + normalized * 0.4
                }
            }
            hasInputTap = true

            engine.prepare()
            try engine.start()
            isRecording = true
            startAudioWatchdog()

            task = recognizer.recognitionTask(with: recognitionRequest) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                    }
                    if error != nil || result?.isFinal == true {
                        if error != nil {
                            self.errorMessage = "Spracherkennung-Fehler: \(error?.localizedDescription ?? "unbekannt")"
                        }
                        self.finishRecording(cancelTask: false)
                    }
                }
            }
        } catch {
            errorMessage = "Aufnahme konnte nicht gestartet werden: \(error.localizedDescription)"
            finishRecording(cancelTask: true)
        }
    }

    private func requestSpeechAuth(startAfterAuthorization: Bool) {
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                self.authorized = (status == .authorized)
                if self.authorized {
                    self.errorMessage = nil
                    if startAfterAuthorization && self.wantsRecording {
                        self.ensureMicrophoneAuthorization(startAfterAuthorization: true)
                    }
                } else {
                    self.errorMessage = "Bitte Spracherkennung in den Einstellungen erlauben."
                    self.level = 0
                }
            }
        }
    }

    private func startAudioWatchdog() {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            await MainActor.run {
                guard let self, self.isRecording, !self.receivedAudioFrames else { return }
                self.errorMessage = "Kein Mikrofonsignal empfangen. Bitte Mikrofon-Berechtigung für Daily prüfen."
            }
        }
    }

    private func finishRecording(cancelTask: Bool, markStopped: Bool = true) {
        if markStopped {
            wantsRecording = false
        }
        if engine.isRunning {
            engine.stop()
        }
        if hasInputTap {
            engine.inputNode.removeTap(onBus: 0)
            hasInputTap = false
        }
        request?.endAudio()
        request = nil
        if cancelTask {
            task?.cancel()
        }
        task = nil
        isRecording = false
        level = 0
        receivedAudioFrames = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

enum CaptureType: String, CaseIterable {
    case todo   = "To-Do"
    case note   = "Notiz"
    case event  = "Termin"
}

struct QuickCaptureSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss

    @StateObject private var speech = SpeechManager()
    @State private var text = ""
    @State private var type: CaptureType = .note
    @State private var eventDate = Date()
    @State private var eventDuration = 1
    @State private var suggestedWhen = "flexibel"
    @State private var typeChosenManually = false
    @State private var suggestions: [CaptureSuggestion] = []
    @State private var smartTask: Task<Void, Never>?
    @State private var usedSmartCapture = false
    @FocusState private var textFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                Color.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        captureHeader

                        if let error = speech.errorMessage {
                            Text(error)
                                .font(.system(size: 11.5))
                                .foregroundColor(.accentLight)
                        }

                        TextEditor(text: $text)
                            .scrollContentBackground(.hidden)
                            .focused($textFocused)
                            .frame(minHeight: 78)
                            .padding(11)
                            .background(Color.bgElev)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .nocturneHairline(10)
                            .overlay(alignment: .topLeading) {
                                if text.isEmpty {
                                    Text("Was hast du auf dem Herzen?")
                                        .foregroundColor(.text3)
                                        .padding(19)
                                        .allowsHitTesting(false)
                                }
                            }

                        if suggestions.count == 1 {
                            CapturePreviewRow(type: type,
                                              title: suggestions[0].title,
                                              date: type == .event ? eventDate : nil,
                                              durationHours: eventDuration,
                                              whenLabel: suggestedWhen)
                            sourceHint
                        } else if suggestions.count > 1 {
                            ForEach(suggestions) { item in
                                CapturePreviewRow(type: item.type,
                                                  title: item.title,
                                                  date: item.date,
                                                  durationHours: item.durationHours,
                                                  whenLabel: item.whenLabel)
                            }
                            sourceHint
                        }

                        Text("LANDET ALS")
                            .font(.system(size: 11, weight: .medium))
                            .tracking(1.2)
                            .foregroundColor(.text3)

                        HStack(spacing: 7) {
                            ForEach(CaptureType.allCases, id: \.self) { t in
                                Button {
                                    type = t
                                    typeChosenManually = true
                                } label: {
                                    Text(t.rawValue)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundColor(type == t ? .accentLight : .text2)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(type == t ? Color.accentSoft : Color.bg)
                                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .stroke(type == t ? Color.accent : Color.hairline, lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Text(captureHint)
                            .font(.system(size: 11.5))
                            .foregroundColor(.text2)

                        if type == .event && suggestions.count <= 1 {
                            DatePicker("Datum & Uhrzeit", selection: $eventDate,
                                       displayedComponents: [.date, .hourAndMinute])
                                .tint(.accent)
                            Stepper("Dauer: \(eventDuration) h",
                                    value: $eventDuration, in: 1...4)
                        }

                        NocturneOutlineButton(title: "Sichern") {
                            save()
                            dismiss()
                        }
                        .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                        .opacity(text.trimmingCharacters(in: .whitespaces).isEmpty ? 0.45 : 1)
                    }
                    .padding(18)
                }
            }
            .navigationTitle("Schnellerfassung")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") {
                        speech.stop()
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { speech.start() }
        .onChange(of: text) { _, newValue in applySuggestion(for: newValue) }
        .onDisappear {
            speech.stop()
            smartTask?.cancel()
        }
        .onChange(of: speech.transcript) { _, newValue in
            if !textFocused { text = newValue }
        }
        .onChange(of: textFocused) { _, focused in
            if focused { speech.stop() }
        }
    }

    private var captureHeader: some View {
        HStack(spacing: 14) {
            Button {
                if speech.isRecording { speech.stop() } else { speech.start() }
            } label: {
                ZStack {
                    Circle()
                        .fill(speech.isRecording ? Color.accentSoft : Color.bg)
                        .frame(width: 54, height: 54)
                        .overlay(
                            Circle().stroke(speech.isRecording ? Color.accent : Color.hairline, lineWidth: 1)
                        )
                    Image(systemName: speech.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.accentLight)
                }
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 7) {
                Text(speech.isRecording
                     ? "Hört zu … · Deutsch"
                     : (text.isEmpty ? "Antippen und sprechen — oder tippen" : "Transkript · antippen zum Ändern"))
                    .font(.system(size: 13))
                    .foregroundColor(.textPrimary)
                VoiceWaveView(level: speech.isRecording ? speech.level : 0)
            }
        }
    }

    private var captureHint: String {
        switch type {
        case .event: return "Landet heute im Tagesband — Zeit danach im Editor anpassbar."
        case .todo:  return "Landet im Pool und füllt die nächste passende Lücke."
        case .note:  return "Landet in den Notizen, #tags werden erkannt."
        }
    }

    @ViewBuilder private var sourceHint: some View {
        if usedSmartCapture {
            Label("Von Apple Intelligence auf dem Gerät geordnet", systemImage: "sparkles")
                .font(.system(size: 11.5))
                .foregroundColor(.text2)
        } else if SmartCapture.isAvailable {
            Text("Nach Regeln geordnet · Apple Intelligence schaut gleich nochmal drüber")
                .font(.system(size: 11.5))
                .foregroundColor(.text2)
        } else {
            Text("Nach Regeln geordnet")
                .font(.system(size: 11.5))
                .foregroundColor(.text2)
        }
    }

    private func applySuggestion(for input: String) {
        suggestions = CaptureClassifier.classifyAll(input)
        usedSmartCapture = false
        applySingleDefaults()
        scheduleSmartCapture(for: input)
    }

    private func applySingleDefaults() {
        guard suggestions.count == 1, !typeChosenManually,
              let first = suggestions.first else { return }
        type = first.type
        suggestedWhen = first.whenLabel
        if let date = first.date {
            eventDate = date
            eventDuration = first.durationHours
        }
    }

    private func scheduleSmartCapture(for input: String) {
        guard SmartCapture.isAvailable else { return }
        smartTask?.cancel()
        smartTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            if Task.isCancelled { return }
            let smarter = await SmartCapture.suggestions(for: input)
            if Task.isCancelled { return }
            guard let smarter, input == text else { return }
            suggestions = smarter
            usedSmartCapture = true
            applySingleDefaults()
        }
    }

    private func save() {
        speech.stop()
        if suggestions.count > 1 {
            for item in suggestions { create(item) }
            return
        }
        let title = suggestions.first?.title ?? text
        create(CaptureSuggestion(type: type,
                                 title: title,
                                 date: eventDate,
                                 durationHours: eventDuration,
                                 whenLabel: suggestedWhen))
    }

    private func create(_ item: CaptureSuggestion) {
        let title = item.title.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        switch item.type {
        case .todo:
            store.addTask(title, important: false, when: item.whenLabel)
        case .note:
            store.addNote(title, body: "")
        case .event:
            let cal = Calendar.current
            let date = item.date ?? Date()
            let h = cal.component(.hour, from: date)
            let m = cal.component(.minute, from: date)
            let weekday = (cal.component(.weekday, from: date) + 5) % 7
            store.addCalendarEvent(
                CalEvent(day: weekday,
                         startMinutes: max(8*60, min(20*60, h*60 + m)),
                         durationMinutes: item.durationHours*60,
                         title: title, cat: .focus)
            )
        }
    }
}

/// Zeigt beim Sprechen live, was aus der Eingabe wird — bevor gesichert wird.
struct CapturePreviewRow: View {
    let type: CaptureType
    let title: String
    let date: Date?
    let durationHours: Int
    let whenLabel: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundColor(.accent)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(type.rawValue.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.accent)
                Text(title)
                    .font(.system(size: 15))
                    .foregroundColor(.textPrimary)
                    .lineLimit(2)
                Text(detail)
                    .font(.system(size: 12.5))
                    .foregroundColor(.text2)
            }
        }
        .padding(.vertical, 4)
    }

    private var symbol: String {
        switch type {
        case .todo:  return "checklist"
        case .note:  return "note.text"
        case .event: return "calendar"
        }
    }

    private var detail: String {
        switch type {
        case .event:
            guard let date else { return "Termin" }
            return "\(Self.dateLabel(date)) · \(durationHours) h"
        case .todo:  return whenLabel
        case .note:  return "wird in den Notizen abgelegt"
        }
    }

    static func dateLabel(_ date: Date) -> String {
        let cal = Calendar.current
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        if cal.isDateInToday(date) {
            f.dateFormat = "'Heute,' HH:mm"
        } else if cal.isDateInTomorrow(date) {
            f.dateFormat = "'Morgen,' HH:mm"
        } else {
            f.dateFormat = "EEEE, d. MMM, HH:mm"
        }
        return f.string(from: date)
    }
}

struct VoiceWaveView: View {
    var level: CGFloat
    private let barCount = 9
    private let baseHeights: [CGFloat] = [12, 22, 34, 26, 42, 28, 36, 20, 14]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<barCount, id: \.self) { idx in
                let factor = 0.35 + level * 1.1
                let h = max(6, baseHeights[idx] * factor)
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.accent)
                    .frame(width: 5, height: h)
                    .animation(.easeOut(duration: 0.12), value: level)
            }
        }
        .frame(height: 48)
    }
}
