import Foundation

// Gleiche Quelle wie die App: CaptureTyping.swift und CaptureDiagnostics.swift
// werden mitkompiliert.
// swiftc -o /tmp/test_capture_typing Daily.swiftpm/CaptureTyping.swift \
//     Daily.swiftpm/CaptureDiagnostics.swift tools/test_capture_typing.swift

@main
enum CaptureTypingTests {
    static func main() {
        var failures = 0
        func check(_ condition: Bool, _ message: String) {
            if condition { return }
            failures += 1
            fputs("FAIL \(message)\n", stderr)
        }
        run(check)
        if failures > 0 {
            fputs("\(failures) Fehler\n", stderr)
            exit(1)
        }
        print("capture typing ok")
    }
}

private func run(_ check: (Bool, String) -> Void) {

// MARK: - Delta

check(CaptureTyping.appendedSpeech(after: "Käse", current: "Käse") == "",
      "gleicher Stand hat kein Delta")
check(CaptureTyping.appendedSpeech(after: "Käse", current: "Käse kaufen") == "kaufen",
      "Fortsetzung wird angehängt")
check(CaptureTyping.appendedSpeech(after: "Käse", current: "käse kaufen") == "kaufen",
      "Großschreibung zählt nicht als neue Äußerung")
check(CaptureTyping.appendedSpeech(after: "Käse kaufen", current: "Käse holen") == "",
      "Revision ersetzt den Text nicht")
check(CaptureTyping.appendedSpeech(after: "Käse", current: "Käse.") == "",
      "nur Satzzeichen ist kein Delta")
check(CaptureTyping.appendedSpeech(after: "Käse", current: "Käse 17:00") == "17:00",
      "Uhrzeit bleibt als Delta")

check(CaptureTyping.mergeEditor("Milch kaufen", speechAtLock: "", speechNow: "Hallo") == "Milch kaufen",
      "leerer Lock klebt die ganze Äußerung nicht an getippten Text")
check(CaptureTyping.mergeEditor("", speechAtLock: "", speechNow: "Käse kaufen") == "Käse kaufen",
      "leeres Feld übernimmt Diktat, wenn noch nichts getippt wurde")
check(CaptureTyping.mergeEditor("Käse", speechAtLock: "Käse", speechNow: "Käse kaufen") == "Käse kaufen",
      "ohne Edit wächst der Text mit dem Diktat")
check(CaptureTyping.mergeEditor("Käse bitte", speechAtLock: "Käse", speechNow: "Käse kaufen") == "Käse bitte kaufen",
      "Edit bleibt, Fortsetzung hängt sich an")
check(CaptureTyping.mergeEditor("Käse bitte", speechAtLock: "Käse kaufen", speechNow: "Käse holen") == "Käse bitte",
      "Revision während des Tippens gewinnt nicht")
check(CaptureTyping.mergeEditor("Käse kaufen", speechAtLock: "Käse", speechNow: "Käse kaufen") == "Käse kaufen",
      "schon getippte Fortsetzung wird nicht verdoppelt")

// MARK: - Hoheit

var gate = CaptureEditorGate()
check(gate.speechMayWriteField, "am Anfang schreibt das Diktat")
check(gate.speechReplacement(for: "", speechNow: "Käse") == "Käse",
      "Partial landet im Feld, solange niemand tippt")
check(gate.speechReplacement(for: "Käse", speechNow: "   ") == nil,
      "leeres Partial wischt das Feld nicht")

// Tippen bei laufendem Mikrofon: Fokus sperrt, Mikrofon-Flag gibt es hier nicht.
gate.noteFocus(editor: "Käse", speechNow: "Käse")
check(!gate.speechMayWriteField, "Fokus nimmt der Sprache das Schreiben")
check(gate.speechReplacement(for: "Käse", speechNow: "Käse kaufen und Brot") == nil,
      "Partial während des Tippens fasst den Cursor nicht an")
gate.noteUserEdit(speechNow: "Käse kaufen und Brot")
let typedWhileMic = gate.resume(editor: "Käse bitte", speechNow: "Käse kaufen und Brot")
check(typedWhileMic.text == "Käse bitte kaufen und Brot",
      "nach dem Feld bleibt der getippte Text, neue Wörter hängen an")
check(typedWhileMic.adoptIntoSpeech, "Speech-Baseline wird auf den Edit gezogen")
check(gate.speechMayWriteField, "danach darf Diktat wieder schreiben")

let stable = gate.resume(editor: typedWhileMic.text, speechNow: typedWhileMic.text)
check(stable.text == typedWhileMic.text && !stable.adoptIntoSpeech,
      "zweites Resume (Fokus weg + Button) startet nicht noch einmal")

// Ohne Mikrofon: nur getippter Text, nichts wird überschrieben.
var typedOnly = CaptureEditorGate()
typedOnly.noteFocus(editor: "", speechNow: "")
check(typedOnly.speechReplacement(for: "", speechNow: "") == nil, "Mic aus, kein Wipe")
typedOnly.noteUserEdit(speechNow: "")
let milk = typedOnly.resume(editor: "Milch kaufen", speechNow: "")
check(milk.text == "Milch kaufen" && milk.adoptIntoSpeech,
      "Tippen allein bleibt der Text und wird zur Speech-Baseline")
check(typedOnly.speechReplacement(for: "Milch kaufen", speechNow: "Milch kaufen und Brot")
      == "Milch kaufen und Brot",
      "Diktat nach dem Tippen hängt sich an")

// Versehentlicher Fokus ganz am Anfang, ohne Tastendruck: Diktat bleibt erhalten.
var accidental = CaptureEditorGate()
accidental.noteFocus(editor: "", speechNow: "")
let kept = accidental.resume(editor: "", speechNow: "Käse kaufen")
check(kept.text == "Käse kaufen", "Fokus ohne Edit verwirft die Äußerung nicht")

// Feld geleert: gelöschter Text kommt nicht zurück.
var cleared = CaptureEditorGate()
cleared.noteFocus(editor: "Käse kaufen", speechNow: "Käse kaufen")
let empty = cleared.resume(editor: "   ", speechNow: "Käse kaufen und Brot")
check(empty.text == "" && empty.adoptIntoSpeech, "Leeren gewinnt gegen nachlaufende Partials")

// MARK: - Nachweis für die Statuszeile

check(!KeyboardReadiness.unknown.isReady, "ohne Feld ist nichts bereit")
check(KeyboardReadiness.unknown.summary.contains("nicht im Baum"),
      "fehlendes Feld wird benannt")

let ready = KeyboardReadiness(found: true, inWindow: true, editable: true,
                              focusable: true, firstResponder: false)
check(ready.isReady, "Fenster + editierbar + fokussierbar reicht der Tastatur")
check(ready.summary == "Feld: Fenster ✓ editierbar ✓ fokussierbar ✓ Fokus ✗",
      "Statuszeile zeigt jede Bedingung einzeln")

var noWindow = ready
noWindow.inWindow = false
check(!noWindow.isReady, "ohne Fenster kein First Responder")

var notEditable = ready
notEditable.editable = false
check(!notEditable.isReady, "nicht editierbar heißt keine Tastatur")

check(AudioReadiness.idle.isSilent, "Ausgangszustand hält keine Route")
check(AudioReadiness.idle.summary == "Audio: aus · ambient/default",
      "Mikrofon aus wird als aus gemeldet")

let recording = AudioReadiness(recording: true, engineRunning: true,
                               category: "playAndRecord", mode: "measurement")
check(!recording.isSilent, "laufende Aufnahme ist nicht still")
check(recording.summary == "Audio: an · playAndRecord/measurement",
      "laufende Aufnahme nennt Kategorie und Modus")

// Mikrofon aus, aber die Aufnahme-Kategorie steht noch: das ist der Fall,
// den die Zeile auf dem iPad sichtbar machen soll.
let stuck = AudioReadiness(recording: false, engineRunning: false,
                           category: "playAndRecord", mode: "measurement",
                           releaseFailed: true)
check(!stuck.isSilent, "hängende Record-Kategorie zählt nicht als aus")
check(stuck.summary.contains("hängt") && stuck.summary.contains("Freigabe abgelehnt"),
      "hängende Route wird als solche benannt")

let engineStuck = AudioReadiness(recording: false, engineRunning: true,
                                 category: "ambient", mode: "default")
check(!engineStuck.isSilent, "laufende Engine zählt nicht als aus")

check(AudioSessionNaming.short("AVAudioSessionCategoryPlayAndRecord") == "playAndRecord",
      "Kategorie wird auf den kurzen Namen gekürzt")
check(AudioSessionNaming.short("AVAudioSessionModeMeasurement") == "measurement",
      "Modus wird auf den kurzen Namen gekürzt")
check(AudioSessionNaming.short("AVAudioSessionCategoryAmbient") == "ambient",
      "ambient bleibt ambient")
check(AudioSessionNaming.short("AVAudioSessionModeDefault") == "default",
      "default bleibt default")
}
