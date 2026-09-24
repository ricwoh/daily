import SwiftUI
import Speech
import AVFoundation
import UIKit

// MARK: - Schnellerfassung (Mic-Button)
// Swift Playgrounds braucht NSMicrophoneUsageDescription und NSSpeechRecognitionUsageDescription in den App-Settings.
//
// Architektur: provisorischer Schwanz sofort, BoxDelta async (eine Op pro Fenster).
// Tippen und Diktat teilen sich ein Transkript (`text`).
// Das Feld ist ein SwiftUI-`TextEditor` mit `@FocusState` — derselbe Weg wie in
// AddNoteSheet. Niemand überschreibt `becomeFirstResponder`, niemand reicht den
// Fokus nach. Der Tipp bekommt die Tastatur im selben Ereignis; das Mikrofon
// wird danach gestoppt und die Audio-Session freigegeben.
// Das Mikrofon ist ein Schalter unter dem Sheet, nicht eine Zeile im Text.
// Committete Boxen bleiben sticky. Pause steuert keine Grenze.
// Pause steuert NICHTS: kein Silence-Timer, kein Segment-Commit, kein Clear.
// SFSpeech ersetzt bestTranscription nach Pause — deshalb app-seitig akkumulieren
// (`finalizedPrefix`) und fertige Karten nur aus dem Commit-Store lesen.

/// Hält die aktuelle Recognition-Request für den Audio-Tap (nicht MainActor-gebunden).
private final class SpeechRequestBox: @unchecked Sendable {
    var request: SFSpeechAudioBufferRecognitionRequest?
}

@MainActor
final class SpeechManager: ObservableObject {
    /// Wachsendes Session-Transkript über Pausen hinweg (finalized + aktueller Partial).
    @Published var transcript = ""
    /// Weitere Lesarten der Spracherkennung (ohne bestTranscription) — für Rückfragen.
    @Published var transcriptionAlternatives: [String] = []
    @Published var isRecording = false
    @Published var authorized = false
    @Published var micAuthorized = false
    @Published var level: CGFloat = 0
    @Published var errorMessage: String?
    /// true, wenn die Anfrage on-device laufen soll/kann.
    @Published var prefersOnDevice = false
    /// Was die Audio-Session gerade hält — Beleg dafür, dass bei „Mikrofon aus“
    /// keine Aufnahme-Route mehr aktiv ist.
    @Published private(set) var audio = AudioReadiness.idle

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE"))
    /// Vom Audio-Tap und MainActor gemeinsam genutzt — append ist thread-sicher seitens SFSpeech.
    private let requestBox = SpeechRequestBox()
    private var task: SFSpeechRecognitionTask?
    /// `var`, weil die Engine nach dem Stopp ersetzt wird. Der Input-Node
    /// hält sonst die Aufnahme-Route, auch wenn `stop()` schon gelaufen ist.
    private var engine = AVAudioEngine()
    private var hasInputTap = false
    private var wantsRecording = false
    /// Nächster `beginRecording` behält `finalizedPrefix` (getippter Text).
    private var preserveTranscriptOnStart = false
    private var receivedAudioFrames = false
    /// Abgeschlossene Äußerungen (nach isFinal) — überleben Recognizer-Neustarts.
    private var finalizedPrefix = ""
    /// Partial der laufenden Recognition-Task (SFSpeech ersetzt das bei neuer Äußerung).
    private var currentHypothesis = ""
    private var isRestartingRecognition = false
    /// Verwirft Callbacks einer abgelösten Recognition-Task nach Pause-Neustart.
    private var recognitionGeneration = 0
    private var lastReleaseFailed = false

    private var request: SFSpeechAudioBufferRecognitionRequest? {
        get { requestBox.request }
        set { requestBox.request = newValue }
    }

    func requestAuth() {
        requestSpeechAuth(startAfterAuthorization: false)
    }

    func start() {
        wantsRecording = true
        guard !isRecording else {
            preserveTranscriptOnStart = false
            return
        }
        ensureSpeechAuthorization(startAfterAuthorization: true)
    }

    /// Mikrofon an, ohne einen schon getippten Text zu verwerfen.
    /// Der Text wird Session-Prefix; die nächste Äußerung hängt sich an.
    func startAppending(to existing: String) {
        let trimmed = existing.trimmingCharacters(in: .whitespacesAndNewlines)
        finalizedPrefix = trimmed
        currentHypothesis = ""
        transcript = trimmed
        preserveTranscriptOnStart = true
        start()
    }

    /// Editor-Text wird die Baseline. Laufende Hypothesis verwerfen und,
    /// falls das Mikrofon läuft, die Recognition neu starten — der nächste
    /// Partial ist nur neue Sprache und ersetzt den getippten Text nicht.
    func adoptEditedTranscript(_ edited: String) {
        let trimmed = edited.trimmingCharacters(in: .whitespacesAndNewlines)
        finalizedPrefix = trimmed
        currentHypothesis = ""
        transcriptionAlternatives = []
        transcript = trimmed
        guard isRecording, wantsRecording, let recognizer, recognizer.isAvailable else { return }
        restartRecognitionAfterUtterance()
    }

    func stop() {
        wantsRecording = false
        isRestartingRecognition = false
        // Offenen Partial noch in den Prefix falten — nichts löschen.
        foldCurrentHypothesisIntoPrefix()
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
        switch AVAudioApplication.shared.recordPermission {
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

    private func beginRecording(resetSession: Bool = true) {
        guard authorized && micAuthorized else {
            ensureSpeechAuthorization(startAfterAuthorization: true)
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "Spracherkennung für Deutsch ist gerade nicht verfügbar."
            level = 0
            return
        }

        // Vor dem Cancel hochzählen: ein synchroner Abbruch-Callback darf
        // nicht als Fehler landen und den Text nicht anfassen.
        recognitionGeneration += 1
        tearDownRecognition(cancelTask: true, stopEngine: true)
        let keepTranscript = preserveTranscriptOnStart
        preserveTranscriptOnStart = false
        if keepTranscript {
            currentHypothesis = ""
            transcriptionAlternatives = []
            publishTranscript()
        } else if resetSession {
            finalizedPrefix = ""
            currentHypothesis = ""
            transcript = ""
            transcriptionAlternatives = []
        }
        errorMessage = nil
        receivedAudioFrames = false
        isRestartingRecognition = false

        let audioSession = AVAudioSession.sharedInstance()
        do {
            lastReleaseFailed = false
            // Messung bleibt fürs Diktat.
            do {
                try audioSession.setCategory(.playAndRecord,
                                             mode: .measurement,
                                             options: [.duckOthers, .defaultToSpeaker, .allowBluetoothHFP])
            } catch {
                try audioSession.setCategory(.playAndRecord,
                                             mode: .measurement,
                                             options: [.duckOthers, .defaultToSpeaker])
            }
            try? audioSession.setAllowHapticsAndSystemSoundsDuringRecording(true)
            try audioSession.setActive(true)

            let inputNode = engine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            guard recordingFormat.sampleRate > 0, recordingFormat.channelCount > 0 else {
                errorMessage = "Mikrofon liefert kein Signal — bitte Berechtigung prüfen."
                finishRecording(cancelTask: true)
                return
            }

            // Tap zeigt immer auf `requestBox`, damit nach Pause/Neustart
            // derselbe Audio-Pfad in die neue Recognition-Request schreibt.
            if !hasInputTap {
                let box = requestBox
                inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
                    box.request?.append(buffer)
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
            }

            if !engine.isRunning {
                engine.prepare()
                try engine.start()
            }
            isRecording = true
            refreshAudioReadiness()
            startAudioWatchdog()
            startRecognitionTask(with: recognizer)
        } catch {
            errorMessage = "Aufnahme konnte nicht gestartet werden: \(error.localizedDescription)"
            finishRecording(cancelTask: true)
        }
    }

    /// Nur Recognition-Task neu — Engine + akkumuliertes Transkript bleiben.
    private func startRecognitionTask(with recognizer: SFSpeechRecognizer) {
        let recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        recognitionRequest.shouldReportPartialResults = true
        let onDevice = recognizer.supportsOnDeviceRecognition
        prefersOnDevice = onDevice
        if onDevice {
            recognitionRequest.requiresOnDeviceRecognition = true
        }
        request = recognitionRequest
        let generation = recognitionGeneration

        task = recognizer.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                guard self.recognitionGeneration == generation else { return }
                if self.isRestartingRecognition { return }

                if let result {
                    let best = result.bestTranscription.formattedString
                    self.applyHypothesis(best, isFinal: result.isFinal)

                    if result.isFinal {
                        let alts = result.transcriptions
                            .map(\.formattedString)
                            .filter { !$0.isEmpty && $0 != best }
                        var unique: [String] = []
                        for a in alts where !unique.contains(a) {
                            unique.append(a)
                            if unique.count == 3 { break }
                        }
                        self.transcriptionAlternatives = unique
                    }
                }

                // isFinal = SFSpeech-Utterance-Ende. Transkript behalten, Task neu —
                // KEIN Segment-Commit, KEIN Clear der Session.
                if result?.isFinal == true {
                    self.foldCurrentHypothesisIntoPrefix()
                    if self.wantsRecording {
                        self.restartRecognitionAfterUtterance()
                    } else {
                        self.finishRecording(cancelTask: false)
                    }
                    return
                }

                if error != nil {
                    self.foldCurrentHypothesisIntoPrefix()
                    if self.wantsRecording {
                        self.restartRecognitionAfterUtterance()
                    } else {
                        self.errorMessage = "Spracherkennung-Fehler: \(error?.localizedDescription ?? "unbekannt")"
                        self.finishRecording(cancelTask: false)
                    }
                }
            }
        }
    }

    /// Partial/Final in Session-Transkript schreiben. Leere Recognizer-Texte
    /// dürfen den akkumulierten Text nie überschreiben. Diskontinuierliche
    /// Hypothesis (Pause ohne isFinal) → alten Partial zuerst in den Prefix falten.
    private func applyHypothesis(_ best: String, isFinal: Bool) {
        let trimmed = best.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.isEmpty && !isFinal {
            publishTranscript()
            return
        }

        if !trimmed.isEmpty {
            if Self.isDiscontinuousHypothesis(previous: currentHypothesis, next: trimmed) {
                foldCurrentHypothesisIntoPrefix()
            }
            currentHypothesis = trimmed
        }
        publishTranscript()
    }

    /// SFSpeech ersetzt nach Pause oft den Partial ohne isFinal — neuer Text
    /// hängt nicht am alten. Dann Prefix sichern, sonst bleibt nur „der letzte“.
    private static func isDiscontinuousHypothesis(previous: String, next: String) -> Bool {
        let a = previous.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = next.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !a.isEmpty, !b.isEmpty else { return false }
        if b.hasPrefix(a) || a.hasPrefix(b) { return false }
        // Leichte Revision desselben Satzes (Wort am Ende korrigiert).
        let na = normalizeWords(a)
        let nb = normalizeWords(b)
        if na.isEmpty || nb.isEmpty { return false }
        // [String] hat kein hasPrefix — starts(with:) für Wort-Sequenzen.
        if nb.starts(with: na) || na.starts(with: nb) { return false }
        let shared = zip(na, nb).prefix(while: { $0 == $1 }).count
        if shared >= 2, shared >= min(na.count, nb.count) / 2 { return false }
        return true
    }

    private static func normalizeWords(_ s: String) -> [String] {
        s.lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
    }

    private func foldCurrentHypothesisIntoPrefix() {
        let combined = Self.join(committed: finalizedPrefix, current: currentHypothesis)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !combined.isEmpty {
            finalizedPrefix = combined
        }
        currentHypothesis = ""
        publishTranscript()
    }

    private func publishTranscript() {
        let combined = Self.join(committed: finalizedPrefix, current: currentHypothesis)
        // Nie absichtlich leeren, wenn wir schon Text hatten (Wipe-Schutz).
        if combined.isEmpty, !transcript.isEmpty {
            return
        }
        if transcript == combined { return }
        transcript = combined
    }

    private static func join(committed: String, current: String) -> String {
        let left = committed.trimmingCharacters(in: .whitespacesAndNewlines)
        let right = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if left.isEmpty { return right }
        if right.isEmpty { return left }
        // Final schon im Prefix / Partial deckt Prefix ab (STT wiederholt Kontext).
        if left.hasSuffix(right) { return left }
        if right.hasPrefix(left) { return right }
        let nLeft = normalizeWords(left).joined(separator: " ")
        let nRight = normalizeWords(right).joined(separator: " ")
        if !nLeft.isEmpty, nRight.hasPrefix(nLeft) { return right }
        if !nRight.isEmpty, nLeft.hasSuffix(nRight) { return left }
        return left + " " + right
    }

    private func restartRecognitionAfterUtterance() {
        guard wantsRecording, let recognizer, recognizer.isAvailable else {
            finishRecording(cancelTask: false)
            return
        }
        isRestartingRecognition = true
        recognitionGeneration += 1
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        isRestartingRecognition = false
        startRecognitionTask(with: recognizer)
    }

    private func tearDownRecognition(cancelTask: Bool, stopEngine: Bool) {
        request?.endAudio()
        request = nil
        if cancelTask {
            task?.cancel()
        }
        task = nil

        if stopEngine {
            // Tap zuerst weg, dann stoppen. Danach die Engine verwerfen:
            // `stop()` allein lässt den Input-Node die Aufnahme-Route halten.
            if hasInputTap {
                engine.inputNode.removeTap(onBus: 0)
                hasInputTap = false
            }
            if engine.isRunning {
                engine.stop()
            }
            engine.reset()
            engine = AVAudioEngine()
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

    private func finishRecording(cancelTask: Bool) {
        recognitionGeneration += 1
        wantsRecording = false
        tearDownRecognition(cancelTask: cancelTask, stopEngine: true)
        if isRecording {
            isRecording = false
        }
        if level != 0 {
            level = 0
        }
        receivedAudioFrames = false
        isRestartingRecognition = false
        releaseAudioSession()
    }

    /// Route abgeben, sobald das Mikrofon aus ist. Die Tastatur wartet darauf
    /// nicht mehr — sie hängt am SwiftUI-Fokus, nicht an dieser Session.
    private func releaseAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
            lastReleaseFailed = false
        } catch {
            lastReleaseFailed = true
        }
        if session.category != .ambient || session.mode != .default {
            try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        }
        refreshAudioReadiness()
    }

    /// Liest Kategorie, Modus und Engine neu — auch ohne Start/Stopp, damit die
    /// Statuszeile beim Öffnen des Sheets schon den echten Stand zeigt.
    func refreshAudioReadiness() {
        let session = AVAudioSession.sharedInstance()
        let next = AudioReadiness(recording: isRecording,
                                  engineRunning: engine.isRunning || hasInputTap,
                                  category: AudioSessionNaming.short(session.category.rawValue),
                                  mode: AudioSessionNaming.short(session.mode.rawValue),
                                  releaseFailed: lastReleaseFailed)
        if audio != next { audio = next }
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
    /// Fertige Karten nur aus dem Commit-Store (sticky); nie aus SFSpeech-Buffer.
    @StateObject private var commitStore = CaptureCommitStore()
    /// Ein Transkript für Tippen und Diktat. BoxDelta liest nur das.
    @State private var text = ""
    /// Fokus sperrt Sprache im Feld. Die Aufnahme pausiert dafür, der Text bleibt.
    @State private var gate = CaptureEditorGate()
    /// Systemfokus des Textfelds. SwiftUI holt damit die Tastatur — kein
    /// eigener First Responder, kein Nachreichen.
    @FocusState private var editorFocused: Bool
    /// Was das echte UITextView hinter dem Editor meldet (Statuszeile).
    @State private var readiness = KeyboardReadiness.unknown
    /// Verhindert, dass ein Sprach-Update als Tastendruck die Hoheit zurückholt.
    @State private var speechAppliedText: String?
    /// Letzter Text, der schon im Commit-Store liegt. Save zieht nach, falls Resume
    /// im selben Tipp noch Wörter angehängt hat.
    @State private var ingestedText = ""
    @State private var type: CaptureType = .note
    @State private var eventDate = Date()
    @State private var eventDuration = 1
    @State private var suggestedWhen = "flexibel"
    @State private var typeChosenManually = false
    @State private var smartTasks: [UUID: Task<Void, Never>] = [:]
    @State private var refiningIDs: Set<UUID> = []
    @State private var usedSmartCapture = false
    @State private var classifyTask: Task<Void, Never>?
    /// Laufende BoxDelta für ein eingefrorenes 8-Wort-Fenster. Nicht bei jedem Partial abbrechen.
    @State private var deltaTask: Task<Void, Never>?
    @State private var deltaDebounce: Task<Void, Never>?
    @State private var inFlightWindow: String?
    @State private var debouncedWindow: String?

    /// Preview = committed + live aus dem Store.
    private var suggestions: [CaptureSuggestion] { commitStore.displayCards }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                captureField
                    .layoutPriority(1)
                captureForm
                    .frame(maxHeight: .infinity)
                microphoneToggle
                    .layoutPriority(1)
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
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fertig") { editorFocused = false }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            speech.refreshAudioReadiness()
            speech.startAppending(to: text)
        }
        .onChange(of: text) { _, newValue in
            if speechAppliedText == newValue {
                speechAppliedText = nil
            } else if editorFocused {
                let spoken = speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                let typed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if typed != spoken {
                    var next = gate
                    next.noteUserEdit(speechNow: speech.transcript)
                    gate = next
                }
                speechAppliedText = nil
            }
            scheduleContentSplit(for: newValue)
        }
        .onDisappear {
            speech.stop()
            classifyTask?.cancel()
            deltaDebounce?.cancel()
            deltaTask?.cancel()
            for (_, task) in smartTasks { task.cancel() }
            smartTasks.removeAll()
        }
        .onChange(of: speech.transcript) { _, newValue in
            // Während des Tippens schreibt Sprache den Cursor nicht um.
            guard let replacement = gate.speechReplacement(for: text, speechNow: newValue) else { return }
            speechAppliedText = replacement
            text = replacement
        }
        .onChange(of: editorFocused) { _, focused in
            if focused {
                var next = gate
                next.noteFocus(editor: text, speechNow: speech.transcript)
                gate = next
                // Erst der Fokus, dann das Mikrofon aus. Die Tastatur ist schon
                // unterwegs; das Stoppen gibt nur noch die Audio-Route frei.
                if speech.isRecording { speech.stop() }
            } else {
                resumeDictationFromEditor()
            }
        }
    }

    /// SwiftUI-`TextEditor` mit `@FocusState`. Der Tipp bekommt die Tastatur im
    /// selben Ereignis — genau wie in AddNoteSheet, das auf dem iPad tippt.
    private var captureField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Was hast du auf dem Herzen?")
                .font(.footnote)
                .foregroundStyle(Color.text2)
                .textCase(.uppercase)
                .frame(maxWidth: .infinity, alignment: .leading)
            ZStack(alignment: .topLeading) {
                TextEditor(text: $text)
                    .focused($editorFocused)
                    .font(.system(size: 17))
                    .tint(.accent)
                    .scrollContentBackground(.hidden)
                    .textInputAutocapitalization(.sentences)
                    .frame(minHeight: 120)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.bgElev, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .background {
                        KeyboardProbe(focused: editorFocused, text: text) { state in
                            if readiness != state { readiness = state }
                        }
                    }
                if text.isEmpty {
                    Text("Hier tippen")
                        .font(.system(size: 17))
                        .foregroundColor(.text3)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 14)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            // Fällt der Tipp neben die Textzeilen, holt dieser Fokus die Tastatur.
            // Simultan, damit der Editor seinen eigenen Tipp (Cursor) behält.
            .simultaneousGesture(TapGesture().onEnded { editorFocused = true })
            Text("Tippen und Diktat landen im selben Text.")
                .font(.footnote)
                .foregroundStyle(Color.text2)
            Text("\(readiness.summary) · \(speech.audio.summary)")
                .font(.system(size: 11))
                .foregroundStyle(Color.text3)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var captureForm: some View {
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
                if suggestions.count == 1 {
                    Section {
                        CapturePreviewRow(type: type,
                                          title: suggestions[0].title,
                                          date: type == .event ? eventDate : nil,
                                          durationHours: eventDuration,
                                          whenLabel: suggestedWhen,
                                          refining: refiningIDs.contains(suggestions[0].id))
                    } header: {
                        Text("Wird angelegt als")
                    } footer: {
                        sourceHint
                    }
                } else if suggestions.count > 1 {
                    Section {
                        ForEach(suggestions) { item in
                            CapturePreviewRow(type: item.type,
                                              title: item.title,
                                              date: item.date,
                                              durationHours: item.durationHours,
                                              whenLabel: item.whenLabel,
                                              refining: refiningIDs.contains(item.id))
                        }
                    } header: {
                        Text("Wird angelegt als \(suggestions.count) Einträge")
                    } footer: {
                        sourceHint
                    }
                }
                if !speech.isRecording, !speech.transcriptionAlternatives.isEmpty {
                    Section {
                        ForEach(speech.transcriptionAlternatives, id: \.self) { alt in
                            Button {
                                var next = gate
                                next.noteFocus(editor: alt, speechNow: alt)
                                gate = next
                                speech.adoptEditedTranscript(alt)
                                speechAppliedText = alt
                                text = alt
                                editorFocused = true
                            } label: {
                                Text(alt)
                                    .font(.system(size: 14))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    } header: {
                        Text("Andere Lesarten")
                    } footer: {
                        Text(speech.prefersOnDevice
                             ? "On-Device-Erkennung · Antippen ersetzt den Text"
                             : "Antippen ersetzt den Text")
                    }
                }
                if suggestions.count <= 1 {
                    Section("Kategorie") {
                        Picker("Typ", selection: Binding(
                            get: { type },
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
        }
        .scrollDismissesKeyboard(.never)
    }

    /// Ein Schalter, unter dem Sheet-Inhalt. Kein safeAreaInset — das hängt in
    /// der Keyboard-Safe-Area.
    private var microphoneToggle: some View {
        Button {
            toggleMicrophone()
        } label: {
            Label(speech.isRecording ? "Mikrofon an" : "Mikrofon aus",
                  systemImage: speech.isRecording ? "mic.fill" : "mic.slash")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(speech.isRecording ? Color.bg : .white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(speech.isRecording ? Color.accent : Color.bgElev2)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Color.bg)
    }

    /// Mikrofon an/aus, ohne das Textfeld zu leeren.
    private func toggleMicrophone() {
        if speech.isRecording {
            speech.stop()
            return
        }
        if editorFocused || !gate.speechMayWriteField {
            resumeDictationFromEditor()
        }
        editorFocused = false
        speech.startAppending(to: text)
    }

    /// Feld verlassen: getippter Text bleibt, neue Sprache hängt sich an
    /// und darf das Feld wieder schreiben.
    private func resumeDictationFromEditor() {
        var next = gate
        let result = next.resume(editor: text, speechNow: speech.transcript)
        gate = next
        if result.text != text {
            speechAppliedText = result.text
            text = result.text
        }
        if result.adoptIntoSpeech {
            speech.adoptEditedTranscript(result.text)
        }
    }

    @ViewBuilder private var sourceHint: some View {
        if usedSmartCapture {
            Label("Von Apple Intelligence auf dem Gerät geordnet",
                  systemImage: "sparkles")
                .font(.system(size: 11.5))
        } else if !refiningIDs.isEmpty || SmartCapture.isAvailable {
            Text("Provisorisch · Apple Intelligence routet Boxes gleich")
                .font(.system(size: 11.5))
        } else {
            Text("Nach Regeln geordnet (ohne Apple Intelligence)")
                .font(.system(size: 11.5))
        }
    }

    /// Provisorische Karte sofort; BoxDelta async, sobald 8 neue Wörter da sind.
    private func scheduleContentSplit(for input: String) {
        ingestedText = input
        classifyTask?.cancel()
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            // Nur bei wirklich leerem User-Text leeren — nicht bei Speech-Glitch.
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                deltaDebounce?.cancel()
                deltaTask?.cancel()
                inFlightWindow = nil
                debouncedWindow = nil
                commitStore.reset()
                refiningIDs.removeAll()
                usedSmartCapture = false
            }
            return
        }

        if SmartCapture.isAvailable {
            commitStore.enableDeltaRouting()
        }

        // Hot-Path: mit BoxDelta nur den uncommitted Schwanz. Sonst Heuristik.
        let newIDs = commitStore.ingest(trimmed)
        if suggestions.count == 1 {
            applySingleDefaults()
        }

        if commitStore.deltaRoutingEnabled {
            scheduleBoxDelta()
            return
        }

        for id in newIDs {
            if let draft = commitStore.committed.first(where: { $0.id == id }) {
                scheduleSmartCapture(for: draft)
            }
        }

        // Leicht entprellt: Live-Segment optional verfeinern — blockiert Mic/UI nicht.
        // Nur ohne BoxDelta (AI aus). Sonst würde der Refiner sticky Splits wieder anfassen.
        classifyTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            if Task.isCancelled { return }
            guard input == text else { return }
            if let live = commitStore.live,
               !commitStore.refinedIDs.contains(live.id) {
                scheduleSmartCapture(for: live)
            }
        }
    }

    /// Startet eine BoxDelta für das aktuelle Fenster.
    /// Ein laufendes Fenster wird nicht abgebrochen, nur weil weitere Wörter kommen.
    /// Der Commit-Store wird hier nicht geleert — propose sieht die schon offenen Boxen.
    private func scheduleBoxDelta() {
        guard SmartCapture.isAvailable else { return }
        guard let pending = commitStore.peekDeltaWindow() else { return }
        if inFlightWindow == pending.text { return }
        if debouncedWindow == pending.text, deltaDebounce != nil { return }

        deltaDebounce?.cancel()
        debouncedWindow = pending.text
        let snapshot = pending.text
        deltaDebounce = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 280_000_000)
            if Task.isCancelled { return }
            debouncedWindow = nil
            guard let now = commitStore.peekDeltaWindow(), now.text == snapshot else {
                scheduleBoxDelta()
                return
            }
            launchBoxDelta(snapshot)
        }
    }

    private func launchBoxDelta(_ window: String) {
        if inFlightWindow == window { return }
        inFlightWindow = window
        deltaTask = Task { @MainActor in
            // Snapshot der offenen Boxen. Kein reset vor oder nach dem Call.
            let boxes = commitStore.committed
            let delta = await SmartCapture.proposeBoxDelta(openBoxes: boxes, window: window)
            if Task.isCancelled {
                if inFlightWindow == window { inFlightWindow = nil }
                return
            }
            if inFlightWindow == window { inFlightWindow = nil }
            if let delta, commitStore.applyBoxDelta(delta) {
                usedSmartCapture = true
                if suggestions.count == 1 {
                    applySingleDefaults()
                }
                scheduleBoxDelta()
            } else if let next = commitStore.peekDeltaWindow(), next.text != window {
                scheduleBoxDelta()
            }
        }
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

    /// KI nur für dieses Segment — ersetzt nie die ganze Liste / Geschwister.
    private func scheduleSmartCapture(for draft: CaptureSuggestion) {
        guard SmartCapture.isAvailable else { return }
        let id = draft.id
        let raw = draft.rawSpoken.isEmpty ? draft.title : draft.rawSpoken
        guard raw.count >= 3 else { return }
        smartTasks[id]?.cancel()
        refiningIDs.insert(id)
        smartTasks[id] = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 200_000_000)
            if Task.isCancelled {
                refiningIDs.remove(id)
                return
            }
            let smarter = await SmartCapture.refineSegment(raw, preserving: draft)
            if Task.isCancelled {
                refiningIDs.remove(id)
                return
            }
            refiningIDs.remove(id)
            if let smarter {
                if SmartCapture.isDiscardSuggestion(smarter) {
                    commitStore.discard(id: id)
                    usedSmartCapture = true
                } else {
                    commitStore.applyRefinement(smarter)
                    usedSmartCapture = true
                    if suggestions.count == 1 {
                        applySingleDefaults()
                    }
                }
            }
            // Nach Segment-Refine, nur ohne BoxDelta: Merge bleibt die alte Hilfe.
            if !commitStore.unsureRouteIDs.isEmpty {
                await maybeApplyBoxRoutes()
            }
            smartTasks[id] = nil
        }
    }

    /// Async Box-Routing (Apple Intelligence) — blockiert Mic/Save nie.
    private func maybeApplyBoxRoutes() async {
        let cards = commitStore.displayCards
        guard cards.count >= 2 else { return }
        guard let merges = await SmartCapture.suggestBoxRoutes(boxes: cards) else { return }
        for pair in merges {
            commitStore.applyRetarget(from: pair.from, into: pair.into)
            usedSmartCapture = true
        }
    }

    private func save() {
        if !gate.speechMayWriteField {
            resumeDictationFromEditor()
        }
        if text != ingestedText {
            scheduleContentSplit(for: text)
        }
        for (_, task) in smartTasks { task.cancel() }
        smartTasks.removeAll()
        classifyTask?.cancel()
        deltaDebounce?.cancel()
        deltaTask?.cancel()
        inFlightWindow = nil
        debouncedWindow = nil
        refiningIDs.removeAll()
        speech.stop()

        // Live final committen (Session-Ende — kein Pause-Commit).
        commitStore.finalizeLiveForSave()

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Sticky BoxDelta-Karten bleiben. classifyAll darf sie nicht wieder zusammenziehen
        // und ein leeres Discard nicht als Notiz auferstehen lassen.
        if commitStore.mustKeepStickyBoxes {
            let sticky = commitStore.committed
            if sticky.isEmpty { return }
            if sticky.count > 1 {
                for item in sticky { create(item) }
                return
            }
            let only = sticky[0]
            create(CaptureSuggestion(type: typeChosenManually ? type : only.type,
                                     title: only.title,
                                     date: (typeChosenManually && type == .event) ? eventDate : only.date,
                                     durationHours: (typeChosenManually && type == .event) ? eventDuration : only.durationHours,
                                     whenLabel: typeChosenManually ? suggestedWhen : only.whenLabel,
                                     rawSpoken: only.rawSpoken))
            return
        }

        var items = commitStore.committed
        // Heuristik nur als Last Resort, solange keine BoxDelta committet hat.
        let split = CaptureClassifier.classifyAll(trimmed)
        if split.count > items.count {
            items = split
        } else if items.isEmpty {
            items = split
        }
        if items.isEmpty { return }

        if items.count > 1 {
            for item in items { create(item) }
            return
        }

        let title = items.first?.title ?? text
        create(CaptureSuggestion(type: type,
                                 title: title,
                                 date: type == .event ? eventDate : items.first?.date,
                                 durationHours: type == .event ? eventDuration : (items.first?.durationHours ?? 1),
                                 whenLabel: suggestedWhen,
                                 rawSpoken: trimmed))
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
            let weekday = (cal.component(.weekday, from: date) + 5) % 7 // 0=Mo
            store.addCalendarEvent(
                CalEvent(day: weekday,
                         startMinutes: max(8*60, min(20*60, h*60 + m)),
                         durationMinutes: item.durationHours*60,
                         title: title, cat: .focus)
            )
        }
    }
}

struct CapturePreviewRow: View {
    let type: CaptureType
    let title: String
    let date: Date?
    let durationHours: Int
    let whenLabel: String
    var refining: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundColor(.accent)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(type.rawValue.uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.accent)
                    if refining {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10))
                            .foregroundColor(.text2)
                    }
                }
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
            guard let date else { return "ohne Uhrzeit" }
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

/// Liest den echten Zustand des `UITextView`, das SwiftUI hinter dem
/// `TextEditor` anlegt: Fenster, Editierbarkeit, `canBecomeFirstResponder`.
/// Nur Ablesen — dieser View fasst weder Fokus noch Responder an.
struct KeyboardProbe: UIViewRepresentable {
    /// `focused` und `text` werden nur gelesen, damit SwiftUI `updateUIView`
    /// aufruft, wenn sich am Feld etwas ändert.
    var focused: Bool
    var text: String
    var report: (KeyboardReadiness) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.report = report
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.report = report
        uiView.scheduleRead()
    }

    final class ProbeView: UIView {
        var report: ((KeyboardReadiness) -> Void)?
        private var last: KeyboardReadiness?
        private var pending = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            scheduleRead()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            scheduleRead()
        }

        /// Nie im laufenden SwiftUI-Update melden, sonst schreibt der Probe
        /// State während eines Renders.
        func scheduleRead() {
            guard !pending else { return }
            pending = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.pending = false
                self.read()
            }
        }

        private func read() {
            let state: KeyboardReadiness
            if let field = Self.findTextView(near: self) {
                state = KeyboardReadiness(found: true,
                                          inWindow: field.window != nil,
                                          editable: field.isEditable && field.isUserInteractionEnabled,
                                          focusable: field.canBecomeFirstResponder,
                                          firstResponder: field.isFirstResponder)
            } else {
                state = .unknown
            }
            guard state != last else { return }
            last = state
            report?(state)
        }

        /// Der `TextEditor` ist ein Geschwister dieses Hintergrunds. Ein paar
        /// Ebenen nach oben, dann in die Breite — begrenzt, damit das Suchen
        /// nicht durch das ganze Fenster läuft.
        private static func findTextView(near view: UIView) -> UITextView? {
            var ancestor: UIView? = view.superview
            var level = 0
            while let current = ancestor, level < 6 {
                if let found = firstTextView(in: current) { return found }
                ancestor = current.superview
                level += 1
            }
            return nil
        }

        private static func firstTextView(in root: UIView) -> UITextView? {
            var queue: [UIView] = [root]
            var seen = 0
            while !queue.isEmpty, seen < 400 {
                let node = queue.removeFirst()
                seen += 1
                if let field = node as? UITextView { return field }
                queue.append(contentsOf: node.subviews)
            }
            return nil
        }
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
