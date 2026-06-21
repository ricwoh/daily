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

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE"))
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let engine = AVAudioEngine()
    private var hasInputTap = false
    private var wantsRecording = false

    func requestAuth() {
        requestAuth(startAfterAuthorization: false)
    }

    func start() {
        wantsRecording = true
        guard !isRecording else { return }
        guard authorized else {
            requestAuth(startAfterAuthorization: true)
            return
        }
        guard let recognizer, recognizer.isAvailable else { return }

        finishRecording(cancelTask: true, markStopped: false)
        transcript = ""

        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            let inputNode = engine.inputNode
            let recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
            recognitionRequest.shouldReportPartialResults = true
            request = recognitionRequest

            let recordingFormat = inputNode.outputFormat(forBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak recognitionRequest] buffer, _ in
                recognitionRequest?.append(buffer)
            }
            hasInputTap = true

            engine.prepare()
            try engine.start()
            isRecording = true

            task = recognizer.recognitionTask(with: recognitionRequest) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                    }
                    if error != nil || result?.isFinal == true {
                        self.finishRecording(cancelTask: false)
                    }
                }
            }
        } catch {
            finishRecording(cancelTask: true)
        }
    }

    func stop() {
        wantsRecording = false
        finishRecording(cancelTask: true)
    }

    private func requestAuth(startAfterAuthorization: Bool) {
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                self.authorized = (status == .authorized)
                if self.authorized && startAfterAuthorization && self.wantsRecording {
                    self.start()
                }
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
    @FocusState private var textFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                if speech.isRecording {
                    Section {
                        VoiceWaveView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                }
                Section("Was hast du auf dem Herzen?") {
                    TextField("Eingabe…", text: $text, axis: .vertical)
                        .focused($textFocused)
                        .lineLimit(3...6)
                }
                Section("Kategorie") {
                    Picker("Typ", selection: $type) {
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
            // TODO: echte Klassifizierung
            type = .note
            speech.requestAuth()
            speech.start()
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

    private func save() {
        speech.stop()
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        switch type {
        case .todo:
            store.addTask(trimmed, important: false, when: "heute")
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

struct VoiceWaveView: View {
    @State private var animate = false
    private let heights: [CGFloat] = [12, 22, 34, 26, 42, 28, 36, 20, 14]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(heights.indices, id: \.self) { idx in
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.accent)
                    .frame(width: 5, height: animate ? heights[idx] : max(8, heights[idx] * 0.45))
                    .animation(
                        .easeInOut(duration: 0.58)
                        .repeatForever(autoreverses: true)
                        .delay(Double(idx) * 0.06),
                        value: animate
                    )
            }
        }
        .frame(height: 48)
        .onAppear { animate = true }
        .onDisappear { animate = false }
    }
}
