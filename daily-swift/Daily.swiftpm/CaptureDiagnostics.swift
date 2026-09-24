import Foundation

// MARK: - Nachweis für Tastatur und Audio
//
// Reine Werte, damit der Zustand, den die Schnellerfassung auf dem iPad
// anzeigt, auch ohne Gerät prüfbar ist: liegt das Textfeld in einem Fenster,
// ist es editierbar und fokussierbar — und hält die Audio-Session noch eine
// Aufnahme-Route, obwohl das Mikrofon aus ist.

struct KeyboardReadiness: Equatable {
    var found = false
    var inWindow = false
    var editable = false
    var focusable = false
    var firstResponder = false

    static let unknown = KeyboardReadiness()

    /// Alles da, was UIKit für die Systemtastatur verlangt.
    var isReady: Bool { found && inWindow && editable && focusable }

    var summary: String {
        guard found else { return "Feld: noch nicht im Baum" }
        return "Feld: "
            + Self.flag("Fenster", inWindow)
            + " " + Self.flag("editierbar", editable)
            + " " + Self.flag("fokussierbar", focusable)
            + " " + Self.flag("Fokus", firstResponder)
    }

    private static func flag(_ name: String, _ ok: Bool) -> String {
        ok ? "\(name) ✓" : "\(name) ✗"
    }
}

struct AudioReadiness: Equatable {
    var recording = false
    var engineRunning = false
    var category = "ambient"
    var mode = "default"
    /// `setActive(false)` hat die Route nicht hergegeben (meist `isBusy`).
    var releaseFailed = false

    static let idle = AudioReadiness()

    /// Mikrofon aus heißt: keine Aufnahme-Route und keine Messung mehr aktiv.
    var isSilent: Bool {
        !recording
            && !engineRunning
            && category != "playAndRecord"
            && category != "record"
            && mode != "measurement"
    }

    var summary: String {
        if recording { return "Audio: an · \(category)/\(mode)" }
        if isSilent { return "Audio: aus · \(category)/\(mode)" }
        let reason = releaseFailed ? " · Freigabe abgelehnt" : ""
        return "Audio: hängt · \(category)/\(mode)\(reason)"
    }
}

enum AudioSessionNaming {
    /// `AVAudioSessionCategoryPlayAndRecord` → `playAndRecord`.
    static func short(_ raw: String) -> String {
        var name = raw
        for prefix in ["AVAudioSessionCategory", "AVAudioSessionMode"] where name.hasPrefix(prefix) {
            name = String(name.dropFirst(prefix.count))
        }
        guard let first = name.first else { return raw }
        return first.lowercased() + name.dropFirst()
    }
}
