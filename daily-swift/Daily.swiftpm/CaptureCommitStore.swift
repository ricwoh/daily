import SwiftUI

// MARK: - Commit-Store (Capture-Architektur)
//
// Splitter → Commit-Store → Refiner (async)
//
// Fertige Segmente landen hier sofort mit stabiler ID + Rohtext.
// Die UI liest fertige Karten NUR aus diesem Store — nie aus SFSpeech
// `bestTranscription` (ephemer, wird nach Pause ersetzt).
//
// Pause/Silence committet NICHTS und löscht NICHTS.

@MainActor
final class CaptureCommitStore: ObservableObject {

    /// Abgeschlossene Segmente — sticky, wachsen nur, nie Wipe durch Recognizer.
    @Published private(set) var committed: [CaptureSuggestion] = []
    /// Noch wachsendes Schluss-Segment (Inhalt noch nicht geschlossen).
    @Published private(set) var live: CaptureSuggestion?

    /// Fertige + optionales Live-Segment für die Preview-Karten.
    var displayCards: [CaptureSuggestion] {
        if let live { return committed + [live] }
        return committed
    }

    /// IDs, die der Refiner schon einmal angefasst hat (Anzeige/Footnote).
    private(set) var refinedIDs: Set<UUID> = []

    /// Neu committe IDs seit dem letzten `ingest` — Caller startet Refiner.
    private(set) var newlyCommittedIDs: [UUID] = []

    // MARK: Ingest

    /// Wachsendes Session-Transkript inhaltsbasiert partitionieren und committen.
    /// Leerer Recognizer-Glitch → no-op (Karten bleiben).
    @discardableResult
    func ingest(_ fullText: String) -> [UUID] {
        newlyCommittedIDs = []
        let trimmed = fullText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            // Wipe-Schutz: nie committed/live wegen leerem Buffer leeren.
            return []
        }

        let parts = CaptureClassifier.partitionGrowing(trimmed)
        commitComplete(parts.complete)
        updateLive(parts.live)
        return newlyCommittedIDs
    }

    /// Explizit leeren (User hat Textfeld geleert / Sheet zu).
    func reset() {
        committed = []
        live = nil
        refinedIDs.removeAll()
        newlyCommittedIDs = []
    }

    /// Live-Segment als fertig übernehmen (Speichern / Session-Ende).
    /// Nicht bei Pause aufrufen — das wäre Silence-Commit.
    func finalizeLiveForSave() {
        guard let live else { return }
        if !committed.contains(where: { $0.id == live.id }) {
            committed.append(live)
            newlyCommittedIDs = [live.id]
        }
        self.live = nil
    }

    /// Refiner schreibt nur Titel/Typ/Datum — ID + rawSpoken bleiben.
    func applyRefinement(_ refined: CaptureSuggestion) {
        if let idx = committed.firstIndex(where: { $0.id == refined.id }) {
            var kept = refined
            let raw = committed[idx].rawSpoken
            kept.rawSpoken = raw.isEmpty ? kept.rawSpoken : raw
            committed[idx] = kept
            refinedIDs.insert(refined.id)
            return
        }
        if live?.id == refined.id {
            var kept = refined
            let raw = live?.rawSpoken ?? ""
            kept.rawSpoken = raw.isEmpty ? kept.rawSpoken : raw
            live = kept
            refinedIDs.insert(refined.id)
        }
    }

    // MARK: Private

    private func commitComplete(_ segments: [String]) {
        // Schon committe Segmente nicht neu binden — nur fehlende Prefixes nachziehen.
        while committed.count < segments.count {
            let raw = segments[committed.count]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty,
                  let draft = CaptureClassifier.classifySegment(raw) else { break }

            // Live-Karte promoten (gleiche ID), damit die Preview nicht flackert.
            if let live, Self.sameGrowingUtterance(live.rawSpoken, raw) {
                let promoted = CaptureSuggestion(id: live.id,
                                                 type: draft.type,
                                                 title: draft.title,
                                                 date: draft.date,
                                                 durationHours: draft.durationHours,
                                                 whenLabel: draft.whenLabel,
                                                 rawSpoken: raw)
                committed.append(promoted)
                newlyCommittedIDs.append(promoted.id)
                self.live = nil
            } else {
                committed.append(draft)
                newlyCommittedIDs.append(draft.id)
            }
        }
    }

    private func updateLive(_ text: String?) {
        guard let text else {
            // Kein Live-Text, aber committed bleibt.
            return
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let draft = CaptureClassifier.classifySegment(trimmed) else { return }

        if let existing = live, Self.sameGrowingUtterance(existing.rawSpoken, trimmed) {
            // ID behalten — Live-Karte flackert nicht bei Partial-Updates.
            live = CaptureSuggestion(id: existing.id,
                                     type: draft.type,
                                     title: draft.title,
                                     date: draft.date,
                                     durationHours: draft.durationHours,
                                     whenLabel: draft.whenLabel,
                                     rawSpoken: trimmed)
        } else if let existing = live,
                  committed.contains(where: { $0.id == existing.id }) {
            // Vorheriges Live wurde committed — neues Live-Segment.
            live = draft
        } else if live == nil {
            live = draft
        } else if let existing = live,
                  !Self.sameGrowingUtterance(existing.rawSpoken, trimmed),
                  trimmed.count >= existing.rawSpoken.count {
            // Inhaltlicher Schnitt: altes Live sollte schon in complete stecken.
            // Falls nicht (Edge), neues Live mit neuer ID.
            live = draft
        } else if let existing = live {
            // Kürzerer Glitch / Recognizer-Reset: Live-Karte behalten.
            if trimmed.count < existing.rawSpoken.count / 2 {
                return
            }
            live = CaptureSuggestion(id: existing.id,
                                     type: draft.type,
                                     title: draft.title,
                                     date: draft.date,
                                     durationHours: draft.durationHours,
                                     whenLabel: draft.whenLabel,
                                     rawSpoken: trimmed)
        }
    }

    private static func sameGrowingUtterance(_ previous: String, _ next: String) -> Bool {
        let a = normalize(previous)
        let b = normalize(next)
        if a.isEmpty || b.isEmpty { return false }
        if a == b { return true }
        // Wachsend: neuer Text beginnt mit dem alten (oder umgekehrt bei Korrektur).
        if b.hasPrefix(a) || a.hasPrefix(b) { return true }
        if b.contains(a) || a.contains(b) { return true }
        return false
    }

    private static func normalize(_ s: String) -> String {
        s.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
    }
}
