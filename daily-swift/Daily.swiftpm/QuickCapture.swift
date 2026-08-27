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

    // Diagnose-Felder (für das Status-Panel im Sheet)
    @Published var engineRunning = false
    @Published var recognizerAvailable = false
    @Published var didReceiveAudio = false
    @Published var lastRecognitionEvent = "—"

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
        recognizerAvailable = recognizer?.isAvailable ?? false
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "Spracherkennung für Deutsch ist gerade nicht verfügbar."
            level = 0
            return
        }

        finishRecording(cancelTask: true, markStopped: false)
        transcript = ""
        errorMessage = nil
        receivedAudioFrames = false
        didReceiveAudio = false
        lastRecognitionEvent = "gestartet"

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
                    self?.didReceiveAudio = true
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
            engineRunning = engine.isRunning
            startAudioWatchdog()

            task = recognizer.recognitionTask(with: recognitionRequest) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                        self.lastRecognitionEvent = "Text: \(result.bestTranscription.formattedString.isEmpty ? "(leer)" : "ok")"
                    }
                    if let error {
                        self.lastRecognitionEvent = "Fehler: \(error.localizedDescription)"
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
        engineRunning = false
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
    /// Vorschlag für die "Wann"-Zeile einer Aufgabe.
    @State private var suggestedWhen = "flexibel"
    /// Sobald der Typ von Hand gewählt wurde, mischt sich die Automatik nicht mehr ein.
    @State private var typeChosenManually = false
    @FocusState private var textFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                if let error = speech.errorMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                            .font(.system(size: 13))
                    }
                }
                if speech.isRecording {
                    Section {
                        VoiceWaveView(level: speech.level)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                }
                if !text.trimmingCharacters(in: .whitespaces).isEmpty {
                    Section("Wird angelegt als") {
                        CapturePreviewRow(type: type,
                                          title: text,
                                          date: type == .event ? eventDate : nil,
                                          durationHours: eventDuration,
                                          whenLabel: suggestedWhen)
                    }
                }
                Section("Diagnose (Mikrofon)") {
                    diagRow("Spracherkennung erlaubt", speech.authorized)
                    diagRow("Mikrofon erlaubt", speech.micAuthorized)
                    diagRow("Recognizer verfügbar", speech.recognizerAvailable)
                    diagRow("Audio-Engine läuft", speech.engineRunning)
                    diagRow("Mikrofon-Signal kommt an", speech.didReceiveAudio)
                    HStack {
                        Text("Pegel").font(.system(size: 13))
                        Spacer()
                        Text(String(format: "%.2f", speech.level))
                            .font(.system(size: 13, design: .monospaced)).foregroundColor(.text2)
                    }
                    HStack {
                        Text("Erkennung").font(.system(size: 13))
                        Spacer()
                        Text(speech.lastRecognitionEvent)
                            .font(.system(size: 12)).foregroundColor(.text2)
                            .lineLimit(1)
                    }
                }
                Section("Was hast du auf dem Herzen?") {
                    TextField("Eingabe…", text: $text, axis: .vertical)
                        .focused($textFocused)
                        .lineLimit(3...6)
                }
                Section("Kategorie") {
                    Picker("Typ", selection: Binding(
                        get: { type },
                        // SwiftUI schreibt beim Aufbauen der Ansicht den
                        // aktuellen Wert einmal zurück. Nur eine echte
                        // Änderung zählt als Handauswahl — sonst schaltet
                        // sich die Automatik sofort selbst ab.
                        set: { newValue in
                            guard newValue != type else { return }
                            type = newValue
                            typeChosenManually = true
                        }
                    )) {
                        ForEach(CaptureType.allCases, id: \.self) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                if type == .event {
                    Section("Wann") {
                        DatePicker("Datum & Uhrzeit", selection: $eventDate,
                                   displayedComponents: [.date, .hourAndMinute])
                        Stepper("Dauer: \(eventDuration) h",
                                value: $eventDuration, in: 1...4)
                    }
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
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        save()
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            speech.start()
        }
        .onChange(of: text) { _, newValue in
            applySuggestion(for: newValue)
        }
        .onDisappear {
            speech.stop()
        }
        .onChange(of: speech.transcript) { _, newValue in
            if !textFocused {
                text = newValue
            }
        }
        .onChange(of: textFocused) { _, focused in
            if focused {
                speech.stop()
            }
        }
    }

    /// Ordnet den Text automatisch als Aufgabe, Termin oder Notiz ein.
    /// Ein Fingertipp auf die Kategorie gewinnt immer gegen den Vorschlag.
    private func applySuggestion(for input: String) {
        guard !typeChosenManually else { return }
        let suggestion = CaptureClassifier.classify(input)
        type = suggestion.type
        suggestedWhen = suggestion.whenLabel
        if let date = suggestion.date {
            eventDate = date
            eventDuration = suggestion.durationHours
        }
    }

    private func diagRow(_ label: String, _ ok: Bool) -> some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundColor(ok ? .green : .red)
                .font(.system(size: 14))
            Text(label).font(.system(size: 13))
            Spacer()
        }
    }

    private func save() {
        speech.stop()
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        switch type {
        case .todo:
            store.addTask(trimmed, important: false, when: suggestedWhen)
        case .note:
            store.addNote(trimmed, body: "")
        case .event:
            let cal = Calendar.current
            let h = cal.component(.hour, from: eventDate)
            let m = cal.component(.minute, from: eventDate)
            let weekday = (cal.component(.weekday, from: eventDate) + 5) % 7 // 0=Mo
            store.addCalendarEvent(
                CalEvent(day: weekday, startMinutes: max(8*60, min(20*60, h*60 + m)),
                         durationMinutes: eventDuration*60, title: trimmed, cat: .focus)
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
