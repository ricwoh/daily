import Foundation

// MARK: - Tippen und Diktat, ein Transkript
//
// Das Textfeld ist die eine Wahrheit für BoxDelta / CaptureCommitStore.
// Sprache schreibt nur hinein, solange der Editor nicht die Hoheit hat.
// Fokus stoppt das Mikrofon nicht — er sperrt nur das Überschreiben.
// Beim Verlassen oder bei „Weiter diktieren“ bleibt der getippte Text,
// und nur eine echte Fortsetzung der beim Fokus laufenden Äußerung
// hängt sich hinten an. Revisionen ersetzen nichts.

enum CaptureTyping {
    static func appendedSpeech(after locked: String, current: String) -> String {
        let a = normalizeSpace(locked)
        let b = normalizeSpace(current)
        guard !b.isEmpty, b != a else { return "" }

        let delta: String
        if a.isEmpty {
            delta = b
        } else if let tail = suffix(of: b, afterPrefix: a) {
            delta = tail
        } else if let tail = suffix(of: b, afterPrefixIgnoringCase: a) {
            delta = tail
        } else {
            return ""
        }

        let cleaned = normalizeSpace(delta)
        guard !cleaned.isEmpty else { return "" }
        // Nur Satzzeichen oder Füllraum ist keine neue Äußerung.
        if cleaned.allSatisfy({ !$0.isLetter && !$0.isNumber }) { return "" }
        return cleaned
    }

    /// Getippter Text bleibt. Delta nur, wenn beim Fokus schon ein Diktat-Stand da war
    /// und die neue Sprache daran anschließt. Leerer Lock + schon getippter Text:
    /// nicht die ganze Äußerung hinten drankleben (das verdoppelt).
    static func mergeEditor(_ editor: String, speechAtLock: String, speechNow: String) -> String {
        let locked = normalizeSpace(speechAtLock)
        let edited = normalizeSpace(editor)
        if locked.isEmpty {
            if edited.isEmpty {
                return edited.isEmpty && normalizeSpace(speechNow).isEmpty ? editor : normalizeSpace(speechNow)
            }
            return editor
        }

        let delta = appendedSpeech(after: locked, current: speechNow)
        if delta.isEmpty { return editor }
        if edited.isEmpty { return delta }
        if edited.hasSuffix(delta) || edited.lowercased().hasSuffix(delta.lowercased()) {
            return editor
        }
        return edited + " " + delta
    }

    private static func normalizeSpace(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func suffix(of full: String, afterPrefix prefix: String) -> String? {
        guard full.hasPrefix(prefix) else { return nil }
        return String(full.dropFirst(prefix.count))
    }

    private static func suffix(of full: String, afterPrefixIgnoringCase prefix: String) -> String? {
        guard full.lowercased().hasPrefix(prefix.lowercased()) else { return nil }
        return String(full.dropFirst(prefix.count))
    }
}

struct CaptureEditorGate {
    private(set) var dictationDrivesField = true
    private(set) var speechAtEditLock = ""
    private(set) var editorAtFocus = ""

    /// Sprache darf das Feld ersetzen. Während des Tippens: nein.
    var speechMayWriteField: Bool { dictationDrivesField }

    struct Resume: Equatable {
        var text: String
        var adoptIntoSpeech: Bool
    }

    mutating func noteFocus(editor: String, speechNow: String) {
        dictationDrivesField = false
        speechAtEditLock = speechNow
        editorAtFocus = editor
    }

    /// Erstes Zeichen, falls die Hoheit noch beim Diktat lag.
    /// Der Lock-Stand bleibt, sobald der Editor schon geschützt ist —
    /// sonst verschwindet das Delta, das während des Tippens dazukam.
    mutating func noteUserEdit(speechNow: String) {
        if dictationDrivesField {
            speechAtEditLock = speechNow
        }
        dictationDrivesField = false
    }

    /// nil = Feld nicht anfassen (Fokus, leeres Partial, gleicher Text).
    func speechReplacement(for editor: String, speechNow: String) -> String? {
        guard dictationDrivesField else { return nil }
        let trimmed = speechNow.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if trimmed == editor.trimmingCharacters(in: .whitespacesAndNewlines) { return nil }
        return speechNow
    }

    mutating func resume(editor: String, speechNow: String) -> Resume {
        let edited = editor.trimmingCharacters(in: .whitespacesAndNewlines)
        let atFocus = editorAtFocus.trimmingCharacters(in: .whitespacesAndNewlines)
        let merged: String
        if edited.isEmpty, !atFocus.isEmpty {
            merged = ""
        } else {
            merged = CaptureTyping.mergeEditor(editor, speechAtLock: speechAtEditLock, speechNow: speechNow)
        }
        dictationDrivesField = true
        let spoken = speechNow.trimmingCharacters(in: .whitespacesAndNewlines)
        let adopt = merged.trimmingCharacters(in: .whitespacesAndNewlines) != spoken
        speechAtEditLock = merged
        editorAtFocus = merged
        return Resume(text: merged, adoptIntoSpeech: adopt)
    }
}
