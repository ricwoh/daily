import SwiftUI

// MARK: - Commit-Store / Context Boxes
//
// Hot-Path: Splitter → schwacher BoxRouter → sticky provisional Boxes
// AI-Path:  SmartCapture.routeSession (open/extend/split) → applyAIRoute
//
// Jede Box = Draft mit stabiler ID + Rohtext. UI liest fertige Karten NUR
// hier — nie aus SFSpeech `bestTranscription` (ephemer nach Pause).
//
// Pause/Silence committet NICHTS und löscht NICHTS.
// AI darf Typ/Titel/Anzahl async nachziehen; sticky IDs, kein Wipe-Flicker.

@MainActor
final class CaptureCommitStore: ObservableObject {

    /// Abgeschlossene Boxes — sticky, wachsen nur, nie Wipe durch Recognizer.
    @Published private(set) var committed: [CaptureSuggestion] = []
    /// Noch wachsende Schluss-Box (Inhalt noch nicht geschlossen).
    @Published private(set) var live: CaptureSuggestion?

    /// Fertige + optionales Live für die Preview-Karten.
    /// Retarget: Live kann dieselbe ID wie eine committed Box haben — nicht doppelt.
    var displayCards: [CaptureSuggestion] {
        guard let live else { return committed }
        if committed.contains(where: { $0.id == live.id }) {
            return committed
        }
        return committed + [live]
    }

    /// IDs, die der Refiner schon einmal angefasst hat (Anzeige/Footnote).
    private(set) var refinedIDs: Set<UUID> = []

    /// Neu committe / erweiterte IDs seit dem letzten `ingest` — Caller startet Refiner.
    private(set) var newlyCommittedIDs: [UUID] = []

    /// Boxes, bei denen Hot-Path unsicher war (AI-Routing-Kandidat).
    private(set) var unsureRouteIDs: Set<UUID> = []

    // MARK: Ingest

    /// Wachsendes Session-Transkript → Boxes via BoxRouter.
    /// Leerer Recognizer-Glitch → no-op (Karten bleiben).
    /// Klarer Smalltalk allein → keine neuen Boxes (echte Cards nicht wipen).
    @discardableResult
    func ingest(_ fullText: String) -> [UUID] {
        newlyCommittedIDs = []
        let trimmed = fullText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let cleaned = BoxRouter.stripFiller(trimmed)
        // Gesamtes Session-Transkript = nur Grüße/Füllsel → keine Boxes zeigen.
        // (Echte Absichten wären noch in cleaned enthalten — kein STT-Wipe.)
        if cleaned.isEmpty || BoxRouter.isClearlyIrrelevant(cleaned) {
            if !committed.isEmpty || live != nil {
                committed = []
                live = nil
                newlyCommittedIDs = []
                unsureRouteIDs.removeAll()
                // refinedIDs bewusst behalten? Nein — Session hat nichts mehr.
                refinedIDs.removeAll()
            }
            return []
        }

        let parts = CaptureClassifier.partitionGrowing(cleaned)
        reconcileComplete(parts.complete)
        updateLive(parts.live)
        return newlyCommittedIDs
    }

    /// Einzelne Box verwerfen (AI: discard) — Geschwister bleiben.
    func discard(id: UUID) {
        committed.removeAll { $0.id == id }
        if live?.id == id { live = nil }
        refinedIDs.remove(id)
        unsureRouteIDs.remove(id)
        newlyCommittedIDs.removeAll { $0 == id }
    }

    /// Explizit leeren (User hat Textfeld geleert / Sheet zu).
    func reset() {
        committed = []
        live = nil
        refinedIDs.removeAll()
        newlyCommittedIDs = []
        unsureRouteIDs.removeAll()
    }

    /// Live-Box als fertig übernehmen (Speichern / Session-Ende).
    /// Nicht bei Pause aufrufen — das wäre Silence-Commit.
    func finalizeLiveForSave() {
        guard let live else { return }
        if !committed.contains(where: { $0.id == live.id }) {
            committed.append(live)
            newlyCommittedIDs = [live.id]
        } else if let idx = committed.firstIndex(where: { $0.id == live.id }) {
            // Live war Retarget auf bestehende Box — Inhalt schon committed.
            committed[idx] = live
        }
        self.live = nil
    }

    /// Refiner schreibt nur Titel/Typ/Datum — ID + rawSpoken bleiben.
    /// Nie Geschwister löschen oder mergen.
    func applyRefinement(_ refined: CaptureSuggestion) {
        if let idx = committed.firstIndex(where: { $0.id == refined.id }) {
            var kept = refined
            let raw = committed[idx].rawSpoken
            kept.rawSpoken = raw.isEmpty ? kept.rawSpoken : raw
            committed[idx] = kept
            refinedIDs.insert(refined.id)
            unsureRouteIDs.remove(refined.id)
            return
        }
        if live?.id == refined.id {
            var kept = refined
            let raw = live?.rawSpoken ?? ""
            kept.rawSpoken = raw.isEmpty ? kept.rawSpoken : raw
            live = kept
            refinedIDs.insert(refined.id)
            unsureRouteIDs.remove(refined.id)
        }
    }

    /// AI-Routing: Inhalt einer Box an eine andere anhängen (vorsichtig, kein Wipe).
    /// Nur aufrufen wenn AI Retarget vorschlägt — Geschwister bleiben sonst unberührt.
    func applyRetarget(from sourceID: UUID, into targetID: UUID) {
        guard sourceID != targetID,
              let sourceIdx = committed.firstIndex(where: { $0.id == sourceID }),
              let targetIdx = committed.firstIndex(where: { $0.id == targetID }) else { return }
        let source = committed[sourceIdx]
        var target = committed[targetIdx]
        let combined = (target.rawSpoken + " " + source.rawSpoken)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let draft = CaptureClassifier.classifySegment(combined) {
            target = CaptureSuggestion(id: target.id,
                                       type: target.type, // Typ der Ziel-Box behalten
                                       title: draft.title,
                                       date: draft.date ?? target.date,
                                       durationHours: draft.durationHours,
                                       whenLabel: draft.whenLabel,
                                       rawSpoken: combined)
        } else {
            target.rawSpoken = combined
            target.title = draftTitle(combined)
        }
        committed[targetIdx] = target
        committed.remove(at: sourceIdx)
        refinedIDs.insert(target.id)
        unsureRouteIDs.remove(sourceID)
        unsureRouteIDs.remove(targetID)
    }

    /// Primärer AI-BoxRouter: Session neu zuordnen (open/extend/split/discard).
    /// Sticky IDs aus `routed` (bereits aligned). Ersetzt provisional Cards
    /// ohne Wipe-Flicker — gleiche IDs bleiben, neue Absichten kommen dazu.
    /// Leeres Array = AI verwirft alles Irrelevante (Smalltalk) — bewusst.
    func applyAIRoute(_ routed: [CaptureSuggestion]) {
        let previousIDs = Set(displayCards.map(\.id))
        committed = routed
        live = nil
        newlyCommittedIDs = routed.map(\.id).filter { !previousIDs.contains($0) }
        for box in routed {
            refinedIDs.insert(box.id)
            unsureRouteIDs.remove(box.id)
        }
        // Weggelassene IDs (discard / umverteilt) — kein Sticky-Zwang.
        refinedIDs = refinedIDs.intersection(Set(routed.map(\.id)))
        unsureRouteIDs = unsureRouteIDs.intersection(Set(routed.map(\.id)))
    }

    // MARK: Private — Box-Reconcile

    /// Complete-Segmente über BoxRouter auf committed mappen (open/extend/retarget).
    private func reconcileComplete(_ segments: [String]) {
        guard !segments.isEmpty else { return }

        let built = BoxRouter.buildBoxes(from: segments, existing: committed)
        // Neue oder erweiterte Boxes übernehmen; IDs sticky.
        for box in built {
            if let idx = committed.firstIndex(where: { $0.id == box.id }) {
                let prev = committed[idx]
                if normalize(prev.rawSpoken) != normalize(box.rawSpoken)
                    || prev.type != box.type
                    || prev.title != box.title {
                    committed[idx] = box
                    if !newlyCommittedIDs.contains(box.id) {
                        newlyCommittedIDs.append(box.id)
                    }
                }
            } else {
                committed.append(box)
                newlyCommittedIDs.append(box.id)
            }
        }
        // Keine Boxes löschen, nur weil Recognizer kurz weniger Segmente liefert.
        // (Over-count wird beim nächsten vollen Ingest/Save über classifyAll korrigiert.)
    }

    private func updateLive(_ text: String?) {
        guard let text else { return }
        let trimmed = BoxRouter.stripFiller(text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !trimmed.isEmpty else { return }

        // Retarget: Live-Chunk gehört zu einer früheren committed Box?
        let route = BoxRouter.route(chunk: trimmed, boxes: committed)
        switch route {
        case .extend(let id):
            if let idx = committed.firstIndex(where: { $0.id == id }) {
                let extended = appendLive(trimmed, onto: committed[idx])
                committed[idx] = extended
                // Gleiche ID → displayCards dedupliziert; weiteres Wachstum updated committed.
                live = extended
                return
            }
        case .unsureOpenNew, .openNew:
            break
        }

        guard let draft = CaptureClassifier.classifySegment(trimmed) else { return }

        if case .unsureOpenNew = route {
            unsureRouteIDs.insert(draft.id)
        }

        if let existing = live, Self.sameGrowingUtterance(existing.rawSpoken, trimmed) {
            live = CaptureSuggestion(id: existing.id,
                                     type: draft.type,
                                     title: draft.title,
                                     date: draft.date,
                                     durationHours: draft.durationHours,
                                     whenLabel: draft.whenLabel,
                                     rawSpoken: trimmed)
        } else if live == nil {
            live = draft
        } else if let existing = live,
                  committed.contains(where: { $0.id == existing.id }) {
            // Vorheriges Live wurde in committed retargetet — neues Live nur wenn Text neu.
            if !Self.sameGrowingUtterance(existing.rawSpoken, trimmed) {
                live = draft
            }
        } else if let existing = live,
                  !Self.sameGrowingUtterance(existing.rawSpoken, trimmed),
                  trimmed.count >= existing.rawSpoken.count {
            live = draft
        } else if let existing = live {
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

    private func appendLive(_ segment: String, onto box: CaptureSuggestion) -> CaptureSuggestion {
        let already = normalize(box.rawSpoken)
        let add = normalize(segment)
        let combined: String
        if already.contains(add) || box.rawSpoken == segment {
            combined = box.rawSpoken
        } else if add.hasPrefix(already) || segment.hasPrefix(box.rawSpoken) {
            combined = segment
        } else {
            combined = (box.rawSpoken + " " + segment)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let draft = CaptureClassifier.classifySegment(combined) ?? box
        return CaptureSuggestion(id: box.id,
                                 type: box.type, // Fortsetzung erbt Box-Typ
                                 title: draft.title,
                                 date: draft.date ?? box.date,
                                 durationHours: draft.durationHours,
                                 whenLabel: draft.whenLabel,
                                 rawSpoken: combined)
    }

    private static func sameGrowingUtterance(_ previous: String, _ next: String) -> Bool {
        let a = normalize(previous)
        let b = normalize(next)
        if a.isEmpty || b.isEmpty { return false }
        if a == b { return true }
        if b.hasPrefix(a) || a.hasPrefix(b) { return true }
        return false
    }

    private static func normalize(_ s: String) -> String {
        s.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
    }

    private func normalize(_ s: String) -> String { Self.normalize(s) }

    private func draftTitle(_ raw: String) -> String {
        CaptureClassifier.classifySegment(raw)?.title ?? raw
    }
}
