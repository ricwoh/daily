import SwiftUI

// MARK: - Commit-Store / Context Boxes
//
// Hot-Path: ein provisorischer Entwurf nur für den noch nicht committeten
// Schwanz. Blockiert nie auf dem Modell.
// AI-Path: BoxDelta (genau eine Op pro 8-Wort-Fenster) → applyBoxDelta.
// Einmal committet bleiben die Boxen sticky: späteres ingest und save
// bauen sie nicht über partitionGrowing / classifyAll wieder zusammen.
//
// Jede Box = Draft mit stabiler ID + Rohtext. UI liest fertige Karten NUR
// hier — nie aus SFSpeech `bestTranscription` (ephemer nach Pause).
//
// Pause/Silence committet NICHTS und löscht NICHTS.
// `discard` entfernt nur Smalltalk, nie eine echte Notiz/To-Do/Termin-Box.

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

    /// BoxDelta ist der Schreiber. Heuristik darf nur noch den Live-Schwanz malen.
    private(set) var deltaRoutingEnabled = false
    /// Boxen, die eine BoxDelta-Op festgeschrieben hat.
    private(set) var aiBoundIDs: Set<UUID> = []
    /// Wörter des Session-Texts, die eine angewandte Delta schon verbraucht hat.
    private(set) var consumedWordCount = 0
    /// Explizites Verwerfen der Session (nur Smalltalk). save() legt nichts neu an.
    private(set) var aiDiscardedSession = false
    /// Voller Session-Text, an dem die Wortfenster hängen. Nicht die Karten-Wahrheit.
    private(set) var sessionText = ""
    /// Bruchstück-Fenster, bevor die erste echte Box da ist. Keine eigene Karte.
    private var heldFragmentRaw = ""

    /// Save darf classifyAll nicht mehr drüberlegen, sobald eine Delta
    /// Wörter verbraucht hat — auch wenn sie nur Smalltalk verworfen hat.
    var mustKeepStickyBoxes: Bool {
        deltaRoutingEnabled && (consumedWordCount > 0 || aiDiscardedSession || !aiBoundIDs.isEmpty)
    }

    func enableDeltaRouting() {
        deltaRoutingEnabled = true
    }

    /// Nächstes 8-Wort-Fenster, das noch keine Delta bekommen hat.
    func peekClosedWindow() -> (text: String, wordCount: Int)? {
        guard deltaRoutingEnabled else { return nil }
        guard let next = BoxDeltaWindow.nextClosed(in: sessionText, consumed: consumedWordCount) else {
            return nil
        }
        return (next.text, next.wordCount)
    }

    /// 8-Wort-Fenster, oder — wenn schon etwas committed ist — der kürzere Rest,
    /// damit „bis 17:00“ noch ein Delta bekommt. Der Hot-Path wartet darauf nicht.
    func peekDeltaWindow() -> (text: String, wordCount: Int)? {
        if let closed = peekClosedWindow() { return closed }
        guard deltaRoutingEnabled, consumedWordCount > 0,
              let tail = BoxDeltaWindow.pendingTail(in: sessionText, consumed: consumedWordCount) else {
            return nil
        }
        return (tail.text, tail.wordCount)
    }

    // MARK: Ingest

    /// Wachsendes Session-Transkript → Boxes via BoxRouter.
    /// Leerer Recognizer-Glitch → no-op (Karten bleiben).
    /// Klarer Smalltalk allein → keine neuen Boxes (echte Cards nicht wipen).
    @discardableResult
    func ingest(_ fullText: String) -> [UUID] {
        newlyCommittedIDs = []
        let trimmed = fullText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        if deltaRoutingEnabled {
            ingestUnconsumedTail(trimmed)
            return []
        }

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

    /// Einzelne Box verwerfen — nur wenn sie selbst Smalltalk ist.
    /// Eine echte Notiz, ein To-Do oder ein Termin bleibt, auch als Geschwister.
    func discard(id: UUID) {
        if let box = committed.first(where: { $0.id == id }), !Self.isChitchatBox(box) {
            return
        }
        committed = committed.filter { $0.id != id }
        if live?.id == id { live = nil }
        refinedIDs.remove(id)
        unsureRouteIDs.remove(id)
        aiBoundIDs.remove(id)
        newlyCommittedIDs.removeAll { $0 == id }
    }

    /// Explizit leeren (User hat Textfeld geleert / Sheet zu).
    func reset() {
        committed = []
        live = nil
        refinedIDs.removeAll()
        newlyCommittedIDs = []
        unsureRouteIDs.removeAll()
        aiBoundIDs.removeAll()
        consumedWordCount = 0
        deltaRoutingEnabled = false
        aiDiscardedSession = false
        sessionText = ""
        heldFragmentRaw = ""
    }

    /// Live-Box als fertig übernehmen (Speichern / Session-Ende).
    /// Nicht bei Pause aufrufen — das wäre Silence-Commit.
    func finalizeLiveForSave() {
        absorbHeldFragment()
        guard let live else { return }
        if deltaRoutingEnabled, BoxRouter.isClearlyIrrelevant(live.rawSpoken) {
            self.live = nil
            return
        }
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
        // Alte Merge-Hilfe. BoxDelta-Boxen nicht zusammenziehen.
        if aiBoundIDs.contains(sourceID) || aiBoundIDs.contains(targetID) { return }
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

    /// Eine BoxDelta anwenden. `open` hängt an, ersetzt nie die Liste.
    /// Veraltetes Fenster (Transkript inzwischen anders) → no-op, kein Wipe.
    /// `extend`/`retarget` ohne gültige id öffnet neu, statt an die letzte Box zu kleben.
    /// Leerer oder Kind-Titel („Termin“) schreibt eine bestehende Karte nicht um.
    /// `discard` entfernt höchstens eine Smalltalk-Box, nie einen echten Termin.
    @discardableResult
    func applyBoxDelta(_ delta: BoxDelta) -> Bool {
        deltaRoutingEnabled = true
        let window = delta.window.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !window.isEmpty, windowIsPendingPrefix(window) else { return false }

        let before = committed
        switch delta.op {
        case .open:
            commitOpen(window: window, kind: delta.kind, title: delta.title)
        case .extend, .retarget:
            guard let targetId = delta.targetId,
                  committed.contains(where: { $0.id == targetId }) else {
                commitOpen(window: window, kind: delta.kind, title: delta.title)
                restoreCommittedBoxes(before, allowingRemovalOf: nil)
                return true
            }
            commitExtend(window: window, targetId: targetId, kind: delta.kind, title: delta.title)
        case .discard:
            commitDiscard(window: window, targetId: delta.targetId)
        }
        let removable = delta.op == .discard ? delta.targetId : nil
        restoreCommittedBoxes(before, allowingRemovalOf: removable)
        return true
    }

    /// Voller Session-Rewrite. Darf sticky BoxDelta-Boxen nicht wieder zusammenziehen.
    func applyAIRoute(_ routed: [CaptureSuggestion]) {
        if mustKeepStickyBoxes { return }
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

    // MARK: Private — BoxDelta

    private func ingestUnconsumedTail(_ trimmed: String) {
        sessionText = trimmed
        let count = BoxDeltaWindow.words(in: trimmed).count
        if count < consumedWordCount {
            consumedWordCount = count
        }
        // Keine committeten Boxen und der ganze Text ist Smalltalk → nichts zeigen.
        // Echte sticky Boxen bleiben, auch wenn ein späteres Partial kurz irrelevant wirkt.
        if aiBoundIDs.isEmpty && committed.isEmpty {
            let cleaned = BoxRouter.stripFiller(trimmed)
            if cleaned.isEmpty || BoxRouter.isClearlyIrrelevant(cleaned) {
                live = nil
                return
            }
        }
        refreshProvisionalTail()
    }

    private func windowIsPendingPrefix(_ window: String) -> Bool {
        let want = BoxDeltaWindow.words(in: window)
        guard !want.isEmpty else { return false }
        let pending = unconsumedWords()
        guard pending.count >= want.count else { return false }
        guard Array(pending.prefix(want.count)) == want else { return false }
        // Kurzer Rest gilt nur, solange exakt diese Wörter noch ausstehen.
        // Wächst der Schwanz während des Modell-Calls, nicht committen.
        if want.count < BoxDeltaWindow.closedWordCount, pending.count != want.count {
            return false
        }
        return true
    }

    private func unconsumedWords() -> [String] {
        let all = BoxDeltaWindow.words(in: sessionText)
        let start = min(max(consumedWordCount, 0), all.count)
        return Array(all[start...])
    }

    private func unconsumedText() -> String {
        unconsumedWords().joined(separator: " ")
    }

    private func consume(_ window: String) {
        consumedWordCount += BoxDeltaWindow.words(in: window).count
    }

    private func commitOpen(window: String, kind: BoxDeltaKind, title: String) {
        // Bruchstück zitiert das Fenster nur. Keine neue Karte, keine Titel-Änderung.
        // Schon committete Boxen bleiben; der Text hängt an der letzten.
        if BoxDelta.isWindowFragmentTitle(title, window: window) {
            if let last = committed.last {
                commitExtend(window: window, targetId: last.id, kind: BoxDeltaKind.none, title: "")
                return
            }
            heldFragmentRaw = joinRaw(heldFragmentRaw, window)
            consume(window)
            live = nil
            refreshProvisionalTail()
            return
        }

        let spoken = joinRaw(heldFragmentRaw, window)
        heldFragmentRaw = ""

        let kept = committed
        let id: UUID
        if let live, !kept.contains(where: { $0.id == live.id }) {
            id = live.id
        } else {
            id = UUID()
        }
        let box = makeBox(id: id, window: spoken, kind: kind, title: title, existing: nil)
        // Anhängen. Eine spätere open ersetzt keine schon committete Box,
        // auch nicht wenn ihr Titel nur „Termin“ ist.
        committed = kept + [box]
        aiBoundIDs.insert(box.id)
        aiDiscardedSession = false
        live = nil
        consume(window)
        refreshProvisionalTail()
    }

    private func commitExtend(window: String,
                              targetId: UUID,
                              kind: BoxDeltaKind,
                              title: String) {
        guard let idx = committed.firstIndex(where: { $0.id == targetId }) else {
            commitOpen(window: window, kind: kind, title: title)
            return
        }
        let updated = makeBox(id: targetId,
                              window: window,
                              kind: kind,
                              title: title,
                              existing: committed[idx])
        var next = committed
        next[idx] = updated
        committed = next
        aiBoundIDs.insert(targetId)
        aiDiscardedSession = false
        live = nil
        consume(window)
        refreshProvisionalTail()
    }

    /// Lead-in ohne echte Box nicht verwerfen, wenn gespeichert wird.
    private func absorbHeldFragment() {
        let held = heldFragmentRaw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !held.isEmpty else { return }
        heldFragmentRaw = ""
        if let last = committed.last, let idx = committed.firstIndex(where: { $0.id == last.id }) {
            committed[idx] = makeBox(id: last.id, window: held, kind: BoxDeltaKind.none, title: "", existing: last)
            aiBoundIDs.insert(last.id)
            return
        }
        guard !BoxRouter.isClearlyIrrelevant(held) else { return }
        let draft = CaptureClassifier.classifySegment(held)
        let candidate = draft?.title ?? held
        let title = BoxDelta.isWindowFragmentTitle(candidate, window: held) ? held : candidate
        let kind = draft.map { boxKind($0.type) } ?? .note
        let box = makeBox(id: UUID(), window: held, kind: kind, title: title, existing: nil)
        committed.append(box)
        aiBoundIDs.insert(box.id)
    }

    private func boxKind(_ type: CaptureType) -> BoxDeltaKind {
        switch type {
        case .todo: return .todo
        case .event: return .event
        case .note: return .note
        }
    }

    private func commitDiscard(window: String, targetId: UUID?) {
        let kept = committed
        consume(window)
        live = nil
        // Nur die genannte Box, und nur wenn sie selbst Smalltalk ist.
        // Ein discard auf einen echten Termin lässt ihn stehen.
        if let targetId,
           let box = kept.first(where: { $0.id == targetId }),
           Self.isChitchatBox(box) {
            committed = kept.filter { $0.id != targetId }
            aiBoundIDs.remove(targetId)
            refinedIDs.remove(targetId)
            unsureRouteIDs.remove(targetId)
        } else {
            committed = kept
        }
        refreshProvisionalTail()
        let tail = unconsumedText()
        if committed.isEmpty && (tail.isEmpty || BoxRouter.isClearlyIrrelevant(tail)) {
            aiDiscardedSession = true
        }
    }

    /// Sicherheitsnetz: open/extend/retarget dürfen keine Id verlieren.
    /// discard darf nur die eine Smalltalk-Box entfernen.
    private func restoreCommittedBoxes(_ before: [CaptureSuggestion], allowingRemovalOf target: UUID?) {
        let now = Set(committed.map(\.id))
        let missing = before.filter { box in
            guard !now.contains(box.id) else { return false }
            if let target, box.id == target, Self.isChitchatBox(box) { return false }
            return true
        }
        guard !missing.isEmpty else { return }
        committed = missing + committed
    }

    private func refreshProvisionalTail() {
        let tail = unconsumedText().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tail.isEmpty else {
            live = nil
            return
        }
        let cleaned = BoxRouter.stripFiller(tail)
        if cleaned.isEmpty || BoxRouter.isClearlyIrrelevant(cleaned) {
            live = nil
            return
        }
        guard let draft = CaptureClassifier.classifySegment(tail) else {
            live = nil
            return
        }
        if let existing = live, !committed.contains(where: { $0.id == existing.id }) {
            live = CaptureSuggestion(id: existing.id,
                                     type: draft.type,
                                     title: draft.title,
                                     date: draft.date,
                                     durationHours: draft.durationHours,
                                     whenLabel: draft.whenLabel,
                                     rawSpoken: tail)
        } else {
            live = CaptureSuggestion(id: draft.id,
                                     type: draft.type,
                                     title: draft.title,
                                     date: draft.date,
                                     durationHours: draft.durationHours,
                                     whenLabel: draft.whenLabel,
                                     rawSpoken: tail)
        }
    }

    private func makeBox(id: UUID,
                         window: String,
                         kind: BoxDeltaKind,
                         title: String,
                         existing: CaptureSuggestion?) -> CaptureSuggestion {
        let combined: String
        if let existing {
            combined = joinRaw(existing.rawSpoken, window)
        } else {
            combined = window
        }
        let draft = CaptureClassifier.classifySegment(combined)
        let type = kind.captureType ?? existing?.type ?? draft?.type ?? .note
        let resolvedTitle = resolvedBoxTitle(modelTitle: title, window: window, existing: existing, draft: draft)
        // Eine Folge-Uhrzeit („bis 17:00“) darf den Start der bestehenden Box nicht überschreiben.
        let date: Date?
        let whenLabel: String
        if type == .event {
            if let existing, existing.date != nil {
                date = existing.date
                whenLabel = existing.whenLabel
            } else {
                date = draft?.date ?? existing?.date
                whenLabel = draft?.whenLabel ?? existing?.whenLabel ?? "flexibel"
            }
        } else if type == .todo {
            date = nil
            whenLabel = draft?.whenLabel ?? existing?.whenLabel ?? "flexibel"
        } else {
            date = nil
            whenLabel = "flexibel"
        }
        return CaptureSuggestion(id: id,
                                 type: type,
                                 title: resolvedTitle,
                                 date: date,
                                 durationHours: draft?.durationHours ?? existing?.durationHours ?? 1,
                                 whenLabel: whenLabel,
                                 rawSpoken: combined)
    }

    /// Titel aus dem Fenster. „Termin“ / „To-Do“ / „Notiz“ allein ist kein Titel
    /// und ersetzt bei extend die schon gesprochene Überschrift nicht.
    private func resolvedBoxTitle(modelTitle: String,
                                  window: String,
                                  existing: CaptureSuggestion?,
                                  draft: CaptureSuggestion?) -> String {
        let spoken = window.trimmingCharacters(in: .whitespacesAndNewlines)
        if let usable = BoxDelta.usableTitle(modelTitle),
           existing == nil || !Self.sameWords(usable, spoken) {
            return usable
        }
        if let existing, let kept = BoxDelta.usableTitle(existing.title) {
            return kept
        }
        if let spokenTitle = BoxDelta.usableTitle(spoken) {
            return spokenTitle
        }
        if let draft, let draftTitle = BoxDelta.usableTitle(draft.title) {
            return draftTitle
        }
        return spoken
    }

    private static func sameWords(_ a: String, _ b: String) -> Bool {
        let left = normalize(a)
        let right = normalize(b)
        return !left.isEmpty && left == right
    }

    private func joinRaw(_ existing: String, _ window: String) -> String {
        let base = existing.trimmingCharacters(in: .whitespacesAndNewlines)
        let add = window.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty { return add }
        if add.isEmpty { return base }
        let baseNorm = Self.normalize(base)
        let addNorm = Self.normalize(add)
        if baseNorm == addNorm || baseNorm.contains(addNorm) { return base }
        return base + " " + add
    }

    /// Nur der Rohtext zählt. Ein kurzer Titel darf eine echte Notiz/To-Do/Termin-Box nicht löschbar machen.
    private static func isChitchatBox(_ box: CaptureSuggestion) -> Bool {
        BoxRouter.isClearlyIrrelevant(box.rawSpoken)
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
