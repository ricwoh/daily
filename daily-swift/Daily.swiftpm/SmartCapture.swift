import Foundation

// MARK: - Apple Intelligence = BoxDelta
//
// On-device: nichts ins Netz, kein Schlüssel. Braucht iOS 26 + AI-fähiges Gerät.
//
// Vertrag: offene Boxen (id, Typ, Kurztitel) plus das neueste 8-Wort-Fenster.
// Genau eine Op: open, extend, retarget oder discard. Kein Umschreiben des Monologs.
// Hot-Path zeigt nur den provisorischen Schwanz; die Delta committet async ohne Wipe.
//
// Fallback wenn AI fehlt (#if / @available / abgeschaltet): schwache Regeln
// in CaptureClassifier + BoxRouter — Last Resort, keine wachsenden Cue-Listen.
// `proposeBoxDelta` liefert dann nil.

#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26.0, *)
@Generable
struct CapturedItem {
    @Guide(description: "Genau eines dieser Wörter: aufgabe, termin, notiz, verwerfen")
    var kind: String

    @Guide(description: "Kurzer Titel in der Sprache der Eingabe, ohne Einleitungen wie 'Notiz an mich'. Uhrzeiten und Tageszeiten aus dem Text behalten. Bei kind=verwerfen leer lassen.")
    var title: String

    @Guide(description: "Die Zeitangabe wörtlich aus dem Text, inklusive Uhrzeit — zum Beispiel 'morgen 13:30', 'Freitag 17:45', 'um 10 Uhr', 'halb 3'. Niemals die Uhrzeit weglassen, wenn sie im Text vorkommt. Leerer Text nur, wenn wirklich keine Zeit genannt wurde. Rechne kein Datum aus.")
    var when: String

    @Guide(description: "Dauer eines Termins in Minuten, 60 wenn nichts gesagt wurde, sonst 0")
    var durationMinutes: Int
}

@available(iOS 26.0, *)
@Generable
struct BoxDeltaGenerable {
    @Guide(description: "Genau eines: open, extend, retarget, discard. open hängt eine weitere Box an und ersetzt keine bestehende. discard nur für Smalltalk ohne Termininhalt; discard löscht keine schon offene Box.")
    var op: String

    @Guide(description: "Bei extend oder retarget die id einer offenen Box, exakt aus der Liste. Bei open oder discard immer leer. Keine neue id erfinden.")
    var targetId: String

    @Guide(description: "Genau eines: todo, event, note, none. Bei discard immer none. Das Kind-Wort ist kein Titel.")
    var kind: String

    @Guide(description: "Kurzer Titel der Sache: Person und Tätigkeit, oder die Aufgabe. Nicht ein Bruchstück aus der Mitte oder vom Ende des Fensters und nicht nur eine Uhrzeit. Niemals nur Termin, To-Do, Notiz, event, todo oder note. Bei discard leer.")
    var title: String
}

@available(iOS 26.0, *)
@Generable
struct CapturedItems {
    @Guide(description: "Ein Eintrag je eigenständiger Absicht in der Eingabe. Nie gleichzeitig Notiz und Aufgabe für denselben Satzteil.")
    var items: [CapturedItem]
}
#endif

enum SmartCapture {

    // Hot-Path: Mic/UI/Speichern warten nie. `routeSession` / `suggestions`
    // nur async; Heuristik-Fallback sofort sichtbar.

    /// `true`, wenn das Gerät das Modell wirklich benutzen kann.
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        return false
        #else
        return false
        #endif
    }

    /// Zerlegt und ordnet die Aufnahme ein. `nil` heißt: hier gibt es nichts
    /// zu holen — dann gelten die Regeln.
    static func suggestions(for text: String, now: Date = Date()) async -> [CaptureSuggestion]? {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), isAvailable else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let rules = CaptureClassifier.classifyAll(trimmed, now: now)

        do {
            let session = LanguageModelSession()
            let result = try await session.respond(to: prompt(for: trimmed, now: now),
                                                   generating: CapturedItems.self)
            let items = result.content.items.compactMap { convert($0, source: trimmed, now: now) }
            let merged = reconcile(ai: items, rules: rules, original: trimmed, now: now)
            return merged.isEmpty ? nil : merged
        } catch {
            // Modell überlastet, abgeschaltet, Anfrage abgelehnt — egal,
            // die Regeln fangen es auf.
            print("Daily: Apple-Intelligence-Auswertung fehlgeschlagen – \(error)")
            return nil
        }
        #else
        return nil
        #endif
    }

    /// Verfeinert genau ein Segment. Behält `preserving.id`, wipet keine Geschwister.
    /// Hot-Path: Aufrufer awaiten das nie für Mic/UI/Speichern.
    /// Wichtig: nie mehrere committed Drafts zu einem Eintrag zusammenziehen —
    /// Attribution „Von Apple Intelligence…“ gilt nur Titel/Typ/when dieses Segments.
    /// `nil` = unavailable; Aufrufer prüft `shouldDiscardSegment` separat bei Bedarf.
    static func refineSegment(_ raw: String,
                              preserving draft: CaptureSuggestion,
                              now: Date = Date()) async -> CaptureSuggestion? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), isAvailable else { return nil }

        let rules = [CaptureClassifier.classifySegment(trimmed, now: now) ?? draft]

        do {
            let session = LanguageModelSession()
            // Segment-Prompt: genau eine Absicht — Session-Split bleibt Regel-Sache.
            let result = try await session.respond(to: segmentPrompt(for: trimmed, now: now),
                                                   generating: CapturedItems.self)
            let rawItems = result.content.items
            // Explizit verwerfen → Aufrufer soll Box droppen (über discardSegment).
            if !rawItems.isEmpty, rawItems.allSatisfy({ isDiscardKind($0.kind) }) {
                // Sentinel: leerer Titel + rawSpoken Marker — siehe discardIfNeeded.
                return CaptureSuggestion(id: draft.id,
                                         type: draft.type,
                                         title: "",
                                         date: nil,
                                         durationHours: 1,
                                         whenLabel: "flexibel",
                                         rawSpoken: Self.discardMarker)
            }
            // Strikt ein Item: auch wenn das Modell mehrere liefert, nie Session-Merge.
            let items = rawItems.compactMap { convert($0, source: trimmed, now: now) }
            let one = Array(items.prefix(1))
            var merged = reconcile(ai: one, rules: rules, original: trimmed, now: now)
            // reconcile darf hier nie >1 aus Regeln kollabieren — rules.count == 1.
            merged = CaptureClassifier.exclusivePerSegment(merged)
            guard var first = merged.first else { return nil }
            first = CaptureSuggestion(id: draft.id,
                                      type: first.type,
                                      title: first.title,
                                      date: first.date ?? draft.date,
                                      durationHours: first.durationHours,
                                      whenLabel: first.whenLabel,
                                      rawSpoken: draft.rawSpoken.isEmpty ? trimmed : draft.rawSpoken)
            // Uhrzeiten aus Regel-Draft nachziehen, falls KI sie stripped.
            // Notiz mit Uhrzeit bleibt Notiz (kein hartes „Zeit ⇒ Termin“).
            if first.date == nil, let draftDate = draft.date {
                first.date = draftDate
                first.whenLabel = draft.whenLabel
                if first.type == .note, draft.type == .event { first.type = .event }
            }
            if CaptureClassifier.clockTime(in: trimmed) != nil,
               first.date == nil,
               let restored = CaptureClassifier.date(from: trimmed, now: now) {
                first.date = restored
                first.whenLabel = whenLabel(for: first.date, now: now)
                // Nur hochstufen wenn Draft schon Termin war — nicht bei Notiz.
                if first.type == .note, draft.type == .event { first.type = .event }
            }
            // Typ-Schutz: Regel-Termin/Notiz nicht durch KI zu einem To-Do kollabieren,
            // wenn der Segment-Rohtext klar Termin/Erzählung ist.
            if draft.type != .todo, first.type == .todo, rules.first?.type == draft.type {
                first.type = draft.type
                first.date = first.date ?? draft.date
                first.whenLabel = draft.whenLabel
            }
            return first
        } catch {
            print("Daily: Segment-Verfeinerung fehlgeschlagen – \(error)")
            return nil
        }
        #else
        return nil
        #endif
    }

    /// Eine Operation für das neueste Wortfenster. `nil` = Modell nicht da oder Fehler;
    /// der provisorische Schwanz bleibt, nichts wird gewischt.
    /// Schreibt den Monolog nicht um und liefert keine Liste von Karten.
    static func proposeBoxDelta(openBoxes: [CaptureSuggestion],
                                window: String,
                                now: Date = Date()) async -> BoxDelta? {
        let trimmed = window.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let cappedWords = Array(BoxDeltaWindow.words(in: trimmed).prefix(BoxDeltaWindow.maximumWords))
        guard !cappedWords.isEmpty else { return nil }
        let capped = cappedWords.joined(separator: " ")

        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), isAvailable else { return nil }
        do {
            let session = LanguageModelSession()
            let result = try await session.respond(
                to: boxDeltaPrompt(window: capped, openBoxes: openBoxes, now: now),
                generating: BoxDeltaGenerable.self
            )
            let raw = result.content
            return BoxDelta.fromModel(op: raw.op,
                                      targetId: raw.targetId,
                                      kind: raw.kind,
                                      title: raw.title,
                                      window: capped)
        } catch {
            print("Daily: BoxDelta fehlgeschlagen – \(error)")
            return nil
        }
        #else
        return nil
        #endif
    }

    /// Marker: refineSegment signalisiert Discard (nicht als Titel speichern).
    static let discardMarker = "__daily_discard__"

    static func isDiscardSuggestion(_ suggestion: CaptureSuggestion) -> Bool {
        suggestion.rawSpoken == discardMarker
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func isDiscardKind(_ kind: String) -> Bool {
        let k = kind.lowercased()
        return k.hasPrefix("verwerf") || k.hasPrefix("discard") || k.hasPrefix("ignor")
    }
    #endif

    /// Primärer Box-Router (Apple Intelligence): Session-Transkript → Boxes.
    /// Entscheidet open / extend / split / discard kontinuierlich. Sticky IDs aus
    /// `existing` wiederverwenden. `nil` = AI unavailable / Fehler → Heuristik lassen.
    /// Leeres Array = bewusst verwerfen (nur Smalltalk) — provisional Cards droppen.
    /// Nie Mic/Save blockieren — Aufrufer nur async.
    static func routeSession(_ transcript: String,
                             existing: [CaptureSuggestion] = [],
                             now: Date = Date()) async -> [CaptureSuggestion]? {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), isAvailable else { return nil }
        let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        do {
            let session = LanguageModelSession()
            let result = try await session.respond(
                to: routeSessionPrompt(for: trimmed, existing: existing, now: now),
                generating: CapturedItems.self
            )
            let rawItems = result.content.items
            let items = rawItems.compactMap { convert($0, source: trimmed, now: now) }
            // Alles verworfen oder leer geantwortet: nur droppen wenn klar irrelevant
            // oder Modell explizit verwerfen markiert — sonst provisional behalten.
            if items.isEmpty {
                let explicitDiscard = !rawItems.isEmpty
                    && rawItems.allSatisfy { isDiscardKind($0.kind) }
                if explicitDiscard || BoxRouter.isClearlyIrrelevant(trimmed) {
                    return []
                }
                return nil
            }
            // Wenn AI klar mehr Absichten sieht als die Heuristik: AI gewinnt
            // (z. B. zwei Termine in einer Mic-Session). Sonst mit Regeln mergen.
            let rules = CaptureClassifier.classifyAll(trimmed, now: now)
            let merged: [CaptureSuggestion]
            if items.count >= rules.count {
                merged = items
            } else if rules.count > items.count {
                merged = enrichRulesWithAI(rules: rules, ai: items, now: now)
            } else {
                merged = reconcile(ai: items, rules: rules, original: trimmed, now: now)
            }
            // AI hat Absichten behalten — leeres merge nur droppen wenn irrelevant.
            if merged.isEmpty {
                return BoxRouter.isClearlyIrrelevant(trimmed) ? [] : nil
            }
            return alignStickyIDs(ai: merged, existing: existing, transcript: trimmed)
        } catch {
            print("Daily: Session-Box-Routing fehlgeschlagen – \(error)")
            return nil
        }
        #else
        return nil
        #endif
    }

    /// Sticky Rematch: bestehende Box-IDs behalten wenn Inhalt weiterlebt.
    /// Extra AI-Boxes → neue IDs. Kein Sibling-Wipe nur wegen Reorder.
    static func alignStickyIDs(ai: [CaptureSuggestion],
                               existing: [CaptureSuggestion],
                               transcript: String) -> [CaptureSuggestion] {
        guard !ai.isEmpty else { return existing }
        var used = Set<UUID>()
        var aligned: [CaptureSuggestion] = []

        for (index, item) in ai.enumerated() {
            let raw = rawSpokenForAIItem(item, index: index, total: ai.count, transcript: transcript)
            if let match = bestStickyMatch(for: item, raw: raw, in: existing, excluding: used) {
                used.insert(match.id)
                aligned.append(CaptureSuggestion(
                    id: match.id,
                    type: item.type,
                    title: item.title,
                    date: item.date ?? match.date,
                    durationHours: item.durationHours,
                    whenLabel: item.whenLabel,
                    rawSpoken: raw.isEmpty ? match.rawSpoken : raw
                ))
            } else {
                aligned.append(CaptureSuggestion(
                    id: UUID(),
                    type: item.type,
                    title: item.title,
                    date: item.date,
                    durationHours: item.durationHours,
                    whenLabel: item.whenLabel,
                    rawSpoken: raw.isEmpty ? item.title : raw
                ))
            }
        }
        return aligned
    }

    private static func rawSpokenForAIItem(_ item: CaptureSuggestion,
                                           index: Int,
                                           total: Int,
                                           transcript: String) -> String {
        // Bei genau einer Box: gesamtes Transkript behalten.
        if total == 1 { return transcript }
        // Sonst Titel/when als Rohtext-Näherung — Commit-Store kann später
        // beim nächsten Ingest nachziehen; wichtig ist die Box-Trennung.
        let when = item.whenLabel
        if when != "flexibel", !item.title.lowercased().contains(where: { $0.isNumber }) {
            return "\(item.title) \(when)"
        }
        return item.title
    }

    private static func bestStickyMatch(for item: CaptureSuggestion,
                                        raw: String,
                                        in existing: [CaptureSuggestion],
                                        excluding used: Set<UUID>) -> CaptureSuggestion? {
        let candidates = existing.filter { !used.contains($0.id) }
        guard !candidates.isEmpty else { return nil }

        func score(_ box: CaptureSuggestion) -> Double {
            let a = tokenSet(raw + " " + item.title)
            let b = tokenSet(box.rawSpoken + " " + box.title)
            guard !a.isEmpty, !b.isEmpty else { return 0 }
            return Double(a.intersection(b).count) / Double(a.union(b).count)
        }

        let ranked = candidates.map { ($0, score($0)) }.sorted { $0.1 > $1.1 }
        guard let best = ranked.first else { return nil }
        // Schwache Überlappung nur akzeptieren wenn gleiche Position/einzige Box.
        if best.1 >= 0.2 { return best.0 }
        if candidates.count == 1, existing.count == 1 { return candidates[0] }
        return nil
    }

    private static func tokenSet(_ text: String) -> Set<String> {
        Set(text.lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .filter { $0.count >= 3 })
    }

    // MARK: Prompt

    /// Genau eine Op für ein kurzes Fenster. Offene Boxen nur als id/Typ/Kurztitel.
    private static func boxDeltaPrompt(window: String,
                                      openBoxes: [CaptureSuggestion],
                                      now: Date) -> String {
        let catalog: String
        if openBoxes.isEmpty {
            catalog = "(keine offenen Boxen)"
        } else {
            catalog = openBoxes.map { box in
                let kind: String
                switch box.type {
                case .todo: kind = "todo"
                case .event: kind = "event"
                case .note: kind = "note"
                }
                let title = String(box.title.prefix(80))
                let spoken = String(box.rawSpoken.prefix(80))
                return "- id=\(box.id.uuidString) kind=\(kind) title=\(title) spoken=\(spoken)"
            }.joined(separator: "\n")
        }

        return """
        Du bist der Box-Router einer Schnellerfassung (on-device).
        Jetzt ist \(DateFormatter.promptStamp.string(from: now)).

        Du bekommst die offenen Boxen und NUR das neue Wortfenster.
        Antworte mit genau EINER Operation. Schreibe das Gespräch nicht um
        und liefere keine Liste von Einträgen. Die offenen Boxen bleiben stehen.

        op:
        - open: neues Thema, andere Person oder anderer Tag/andere Uhrzeit. targetId leer.
          Hängt eine zusätzliche Box an. Ersetzt und löscht keine bestehende.
        - extend: das Fenster setzt dieselbe Box fort. targetId = id dieser Box.
          Dazu gehört: der Name oder Ort zur eben genannten Uhrzeit, und „bis <Uhrzeit>“ als Ende dieses Termins.
        - retarget: das Fenster gehört zu einer früheren Box, nicht automatisch zur letzten. targetId = id.
        - discard: nur Gruß, Smalltalk oder Füllgerede ohne Person, Uhrzeit oder Pflicht.
          kind=none, title leer, targetId leer.
          discard löscht keine schon offene Box. Ein committed Termin bleibt.

        kind: todo | event | note | none
        title: kurzer Titel aus Wörtern DIESES Fensters (Person, Ort, Tätigkeit).
          Pflicht bei open, extend und retarget. Leer nur bei discard.
          Verboten als ganzer Titel: Termin, To-Do, Notiz, event, todo, note.
        Zwei Termine (andere Person oder anderer Tag/Zeit) sind open, nie extend.
        „Schule aus“ oder eine andere Pflicht neben einem Dienst ist eine eigene Box (open).
          Sie löscht den Dienst nicht.
        „bis <Uhrzeit>“ nach einem Termin ist extend dieser id — keine neue Karte und nicht die einzige Karte.
        „noch was zum Termin …“ zur passenden früheren Box ist extend oder retarget.
        Uhrzeit allein macht keinen Termin. Eine echte Erzählung ist note, kein discard.
        Ein Fragment mit Uhrzeit oder Namen ist kein discard.
        Ein 8-Wort-Fenster ist nicht von allein eine Karte.
        open nur für eine neue Sache: andere Person, anderer Termin oder eine andere Pflicht.
        title nennt diese Sache. Nicht ein, zwei Wörter aus der Mitte oder vom Ende des Fensters.
        So ein Bruchstück ist extend der Box, zu der es gehört. Noch keine Box und nur Gerede: discard.
        Die Uhrzeit oder der Ort danach ist extend, keine neue Karte und kein neuer Titel.
        Zwei Pflichten im selben Monolog sind zwei Boxen. Die zweite ist open mit dem Namen der Pflicht.
        „19:00 Uhr“ allein hängt an dieser Box, es wird keine Karte „19:00 Uhr“.

        Beispiel:
        „Hallo was geht ab“ → discard.
        „um 11:00 Uhr morgen mit Saskia im Dienst“ → open, event, title „Dienst mit Saskia“.
        „Schule hab ich aus um 12:30“ → open, note oder event; die Saskia-Box bleibt.
        „mit Elias morgen um 14:00 im Dienst“ → open, event, title „Dienst mit Elias“.
        „bis 17:00 Uhr“ → extend der Elias-id.

        Offene Boxen:
        \(catalog)

        Neues Fenster:
        \(window)
        """
    }

    /// Context-Box-Router: open / extend / split für das gesamte Session-Transkript.
    /// Die Schnellerfassung schreibt Karten über `proposeBoxDelta`, nicht hierüber.
    private static func routeSessionPrompt(for text: String,
                                           existing: [CaptureSuggestion],
                                           now: Date) -> String {
        let catalog: String
        if existing.isEmpty {
            catalog = "(noch keine Boxes — entscheide die erste Aufteilung)"
        } else {
            catalog = existing.enumerated().map { idx, box in
                let kind: String
                switch box.type {
                case .todo: kind = "aufgabe"
                case .event: kind = "termin"
                case .note: kind = "notiz"
                }
                return "[\(idx)] kind=\(kind) text=\(box.rawSpoken)"
            }.joined(separator: "\n")
        }

        return """
        Du bist der Context-Box-Router für einen Tagesplaner (Apple Intelligence on-device).
        Jetzt ist \(DateFormatter.promptStamp.string(from: now)).

        Aufgabe: Zerlege das wachsende Transkript in Boxes (Drafts). Jede Box =
        später ein Termin, eine Aufgabe oder eine Notiz.
        Entscheide kontinuierlich: bestehende Absicht erweitern vs. neue Box öffnen.
        Bei klarem Themenwechsel → neue Box. Bei Rückbezug („noch was zum Termin…“)
        → zur passenden früheren Absicht dazulegen.

        Verwerfen (wichtig):
        - Smalltalk, Grüße, Füllgerede ohne Notiz/To-Do/Erinnerung → KEIN Eintrag.
          Entweder weglassen oder kind=verwerfen (title leer).
          Beispiele DROP: „Hallo hallo“, „Wie geht’s dir…“, „Liebe Grüße Rico“,
          reine Floskeln, unsinnige Fragmente ohne Handlung oder Merk-Inhalt.
        - Echte Notizen/Stories, Einkaufs-To-Dos, Kalender-Absichten → BEHALTEN.
        - Gemischte Session: nur die irrelevanten Teile weglassen, Rest als Boxes.

        Wichtig (Kalender):
        - Zwei Termine mit unterschiedlicher Person und/oder anderem Tag/Uhrzeit
          = ZWEI Boxes, auch wenn beide kind=termin und mit „und“ verbunden.
          Beispiel: „13:00 morgen mit Saskia … und am Freitag mit Tobi um 16:00“
          → termin Saskia (morgen 13:00) + termin Tobi (Freitag ~16:00).
        - „16:00 Uhr 16:40 Uhr“ hintereinander ohne neue Person = Stottern/Korrektur,
          EIN Termin (spätere oder erste Zeit), keine dritte Box erfinden.
        - Nie zwei Kalender-Absichten in einen Draft kollabieren.
        - Bias: lieber eine Box zu viel als Over-Merge — außer bei klarem Smalltalk.

        Weitere Regeln:
        - Uhrzeit allein ≠ Termin; „Notiz Samstag 12 Uhr“ bleibt notiz.
        - Einkauf/Imperativ → aufgabe. Vergangenheit → notiz.
        - kind: aufgabe | termin | notiz | verwerfen — pro Absicht genau eines.
        - title: worum es geht inkl. Name/Ort; ohne „äh“, „und dann“.
        - when: Zeit wörtlich inkl. Uhrzeit, sonst leer. Nicht selbst datieren.
        - durationMinutes: Termin default 60, sonst 0.

        Bestehende Boxes (nur Kontext — Inhalt neu zuordnen wenn nötig):
        \(catalog)

        Transkript:
        \(text)
        """
    }

    private static func prompt(for text: String, now: Date) -> String {
        """
        Du ordnest eine diktierte Notiz für einen Tagesplaner ein.
        Jetzt ist \(DateFormatter.promptStamp.string(from: now)).

        Zerlege den Text in einzelne Absichten. Jede Absicht ist etwas, das
        man tun, sich merken oder wahrnehmen kann. Für jede Absicht:
        - kind: "aufgabe" wenn etwas zu erledigen ist (To-Do/Checkbox),
                "termin" wenn eine Uhrzeit, ein Tag oder eine Dauer genannt wird,
                "notiz" wenn es nur festgehalten werden soll.
                Pro Satzteil genau EIN kind — nie Aufgabe und Notiz parallel.
        - title: worum es geht, mit allen wichtigen Angaben aus dem Text.
                 Namen, Sorten, Orte und Uhrzeiten gehören in den Titel bzw. after when.
                 Weglassen: Einleitungen wie "Notiz an mich", "ich muss noch".
        - when: die Zeitangabe wörtlich abschreiben, IMMER inklusive Uhrzeit,
                zum Beispiel "morgen 13:30", "Freitag um 17:45", "heute 10 Uhr".
                Uhrzeiten NIEMALS weglassen oder runden. Rechne selbst kein Datum aus.
                Leerer Text nur, wenn keine Zeit genannt wurde.
        - durationMinutes: bei einem Termin die genannte Dauer in Minuten,
                60 wenn keine genannt wurde. Sonst 0.

        Wichtig:
        - Smalltalk/Grüße/Füllgerede ohne Notiz/To-Do/Erinnerung → weglassen oder
          kind=verwerfen. DROP: „Hallo hallo“, „Wie geht’s dir“, „Liebe Grüße Rico“.
          Echte Stories/Notizen und handlungsfähige Absichten behalten.
        - Ein Satzteil ohne eigene Handlung ist kein eigener Eintrag.
          "das mache ich morgen früh" gehört zum Eintrag davor, nicht daneben.
        - Sorten, Namen und Mengen gehören zu dem Ding, das davor genannt wurde:
          "Eiscreme kaufen Vanille" ist ein Eintrag, nicht zwei.
        - Der Text stammt aus Spracherkennung und kann Fehler enthalten.
          Erfinde nichts dazu, lass Unverständliches lieber weg.
        - Enthält der Text nur eine Absicht, gib genau einen Eintrag zurück.
        - "check" allein ohne Checkbox-/Aufgaben-Kontext ist keine Aufgabe.
        - Wird etwas zur Aufgabe, lege KEINE zusätzliche Notiz dafür an.
        - KEINE harten Regeln: Uhrzeit allein ≠ Termin; „kaufen“ allein ≠ immer Aufgabe.
          „Notiz: Samstag 12 Uhr …“ bleibt notiz. „Morgen Bananen kaufen“ bleibt aufgabe.
        - Context-Boxes: bei Themenwechsel eher trennen; bei „noch was zum Termin…“
          zur früheren Absicht dazulegen, nicht immer die neueste.
        - Zwei Termine (andere Person und/oder anderer Tag/Zeit), auch nach „und“:
          immer zwei Einträge — nie zu einem Kalender-Draft kollabieren.
          „16:00 16:40“ ohne neue Person = Korrektur, ein Termin.
        - Imperativ/Einkauf → aufgabe; „mit [Name] … am [Wochentag]“ → termin;
          Vergangenheit („Gestern war ich…“) → notiz.

        Beispiel:
        Eingabe: "Am Freitag bin ich mit Jacek um 17:45 bouldern ich muss noch
        Eiscreme kaufen Vanille morgen schaue ich Fußball der geht ne Stunde"
        Ergebnis: drei Einträge —
        termin "Bouldern mit Jacek", when "Freitag 17:45", 60 Minuten;
        aufgabe "Eiscreme kaufen, Vanille", when leer;
        termin "Fußball schauen", when "morgen", 60 Minuten.

        Beispiel zwei Termine:
        Eingabe: "13:00 Uhr morgen mit Saskia Dienst und am Freitag mit Tobi um 16:00 Uhr 16:40 Uhr"
        Ergebnis: zwei Einträge —
        termin "Dienst mit Saskia", when "morgen 13:00", 60;
        termin "mit Tobi", when "Freitag 16:00" (oder 16:40), 60.

        Beispiel Uhrzeit behalten:
        Eingabe: "Arzttermin morgen um 10 Uhr"
        Ergebnis: ein Eintrag — termin "Arzttermin", when "morgen um 10 Uhr", 60.

        Text: \(text)
        """
    }

    /// Ein Segment = eine Absicht. Nie die ganze Mic-Session neu zerlegen.
    private static func segmentPrompt(for text: String, now: Date) -> String {
        """
        Du verfeinerst EINEN bereits getrennten Eintrag (Context-Box) für einen Tagesplaner.
        Jetzt ist \(DateFormatter.promptStamp.string(from: now)).

        Gib genau einen Eintrag zurück (items-Länge 1). Nicht weiter aufteilen.
        Andere Boxes der Session existieren separat — nicht mit diesem Text mergen.
        - kind: "aufgabe" | "termin" | "notiz" | "verwerfen"
          • Smalltalk/Grüße/Füllgerede ohne Merk- oder Handlungsinhalt → verwerfen
          • mit Person + Wochentag/Tag/Uhrzeit + Treffen-Kontext → termin
          • Vergangenheit / Erzählung / explizite Notiz-Ankündigung → notiz
            (auch wenn eine Uhrzeit vorkommt, z. B. „Notiz Samstag 12 Uhr“)
          • Einkauf / Imperativ / Infinitiv-Erledigung → aufgabe
            (auch mit „morgen“ / „in einer Woche“)
          • Uhrzeit allein ist KEIN Grund für termin
        - title: kurz, ohne Einleitungen („ich muss“, „und dann“, „äh“); bei verwerfen leer
        - when: Zeitangabe wörtlich inkl. Uhrzeit, sonst leer
        - durationMinutes: Termin 60 default, sonst 0

        Text: \(text)
        """
    }

    /// Async Merge-Vorschläge wenn Fortsetzung erkannt. Nie Mic/Save blockieren.
    /// Split/Open erledigt `routeSession` — hier nur vorsichtiges Zusammenlegen.
    static func suggestBoxRoutes(boxes: [CaptureSuggestion],
                                 now: Date = Date()) async -> [(from: UUID, into: UUID)]? {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), isAvailable else { return nil }
        guard boxes.count >= 2 else { return nil }

        let catalog = boxes.enumerated().map { idx, box in
            let kind: String
            switch box.type {
            case .todo: kind = "aufgabe"
            case .event: kind = "termin"
            case .note: kind = "notiz"
            }
            return "[\(idx)] id=\(box.id.uuidString) kind=\(kind) text=\(box.rawSpoken)"
        }.joined(separator: "\n")

        do {
            let session = LanguageModelSession()
            let prompt = """
            Du prüfst Context-Boxes einer Spracherfassung.
            Jetzt ist \(DateFormatter.promptStamp.string(from: now)).

            Schlage NUR vor, zwei Boxes zu mergen, wenn der spätere Text klar
            zum früheren Thema zurückkehrt (z. B. „noch was zum Termin…“).
            Bei Themenwechsel NICHT mergen — Bias: lieber getrennt lassen.
            Zwei Termine mit verschiedener Person oder verschiedenem Tag/Zeit
            NIEMALS mergen.
            Geschwister nicht kollabieren, die verschiedene Absichten sind.

            Antwort als CapturedItems mit genau 0 oder 1 Item:
            - title: "MERGE:<fromIndex>:<intoIndex>" wenn mergen, sonst leer lassen
            - kind: "notiz"
            - when: leer
            - durationMinutes: 0

            Boxes:
            \(catalog)
            """
            let result = try await session.respond(to: prompt, generating: CapturedItems.self)
            guard let first = result.content.items.first else { return [] }
            let title = first.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard title.uppercased().hasPrefix("MERGE:") else { return [] }
            let parts = title.split(separator: ":").map(String.init)
            guard parts.count >= 3,
                  let fromIdx = Int(parts[1]),
                  let intoIdx = Int(parts[2]),
                  fromIdx >= 0, intoIdx >= 0,
                  fromIdx < boxes.count, intoIdx < boxes.count,
                  fromIdx != intoIdx else { return [] }
            return [(boxes[fromIdx].id, boxes[intoIdx].id)]
        } catch {
            print("Daily: Box-Routing fehlgeschlagen – \(error)")
            return nil
        }
        #else
        return nil
        #endif
    }

    // MARK: Umwandlung

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func convert(_ item: CapturedItem, source: String, now: Date) -> CaptureSuggestion? {
        if isDiscardKind(item.kind) { return nil }

        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let whenRaw = item.when.trimmingCharacters(in: .whitespacesAndNewlines)
        // Erst Modell-when, dann Titel — Gesamtsource nur als letzte Reserve,
        // sonst erbt jedes Segment die Uhrzeit eines anderen.
        let date = validDate(
            parseDate(whenRaw)
                ?? CaptureClassifier.date(from: whenRaw, now: now)
                ?? CaptureClassifier.date(from: title, now: now)
                ?? dateByInjectingClock(whenRaw: whenRaw, title: title, source: title, now: now)
                ?? (whenRaw.isEmpty
                    ? dateByInjectingClock(whenRaw: whenRaw, title: title, source: source, now: now)
                    : nil),
            now: now
        )

        let type: CaptureType
        switch item.kind.lowercased() {
        case let k where k.hasPrefix("aufgabe"): type = .todo
        case let k where k.hasPrefix("termin"):  type = .event
        default:                                 type = .note
        }

        // Uhrzeit am eigenen Titel/when → nur schwaches Termin-Signal.
        // Explizite Notiz-kind vom Modell bleibt Notiz.
        let resolvedType: CaptureType
        if type == .note {
            resolvedType = .note
        } else if type != .event,
                  date != nil,
                  CaptureClassifier.clockTime(in: whenRaw + " " + title) != nil {
            resolvedType = .event
        } else {
            resolvedType = type
        }

        return CaptureSuggestion(type: resolvedType, title: title, date: date,
                                 durationHours: hours(from: item.durationMinutes),
                                 whenLabel: whenLabel(for: date, now: now))
    }
    #endif

    /// Wenn das Modell "morgen" ohne "10 Uhr" liefert, Uhrzeit aus Titel/Quelle nachziehen.
    private static func dateByInjectingClock(whenRaw: String, title: String, source: String,
                                             now: Date) -> Date? {
        let clock = CaptureClassifier.clockTime(in: whenRaw)
            ?? CaptureClassifier.clockTime(in: title)
            ?? CaptureClassifier.clockTime(in: source)
        guard let clock else {
            return nil
        }
        let dayPhrase = whenRaw.isEmpty ? title : whenRaw
        let phrase = "\(dayPhrase) \(clock.hour):\(String(format: "%02d", clock.minute))"
        return CaptureClassifier.date(from: phrase, now: now)
            ?? CaptureClassifier.date(from: "\(source)", now: now)
    }

    /// KI-Ergebnis mit Regel-Detektoren zusammenführen: Uhrzeiten retten,
    /// Notiz+To-Do für dieselbe Absicht vermeiden, nie leerer als Regeln.
    /// Multi-Split der Regeln darf die KI nicht auf einen Eintrag kollabieren.
    private static func reconcile(ai: [CaptureSuggestion],
                                  rules: [CaptureSuggestion],
                                  original: String,
                                  now: Date) -> [CaptureSuggestion] {
        // Regeln haben mehr Absichten → Regeln behalten (KI darf nicht 3→1).
        if rules.count > 1, ai.count < rules.count {
            return enrichRulesWithAI(rules: rules, ai: ai, now: now)
        }

        var merged: [CaptureSuggestion] = ai.isEmpty ? rules : ai

        // Fehlende Uhrzeiten aus Regel-Vorschlägen / Titel nachziehen.
        merged = merged.enumerated().map { index, item in
            var next = item
            // Default-Morgen (09:00) + Uhrzeit im Titel → nachziehen.
            let looksLikeDefaultMorning = hourMinute(next.date).map { $0 == (9, 0) } ?? false
            let needsClock = next.date == nil
                || (CaptureClassifier.clockTime(in: next.title) != nil && looksLikeDefaultMorning)

            guard needsClock else { return next }

            if let ruleMatch = bestRuleMatch(for: next, in: rules, index: index),
               let ruleDate = ruleMatch.date {
                next.date = ruleDate
                next.durationHours = max(next.durationHours, ruleMatch.durationHours)
                if next.type != .event, ruleMatch.type == .event {
                    next.type = .event
                }
                next.whenLabel = whenLabel(for: next.date, now: now)
                return next
            }

            // Nur aus dem eigenen Titel rekonstruieren — nicht die Uhrzeit
            // eines anderen Segments auf alle Einträge legen.
            if let own = CaptureClassifier.date(from: next.title, now: now),
               CaptureClassifier.clockTime(in: next.title) != nil {
                next.date = validDate(own, now: now)
                if next.type == .note { next.type = .event }
                next.whenLabel = whenLabel(for: next.date, now: now)
            } else if merged.count == 1,
                      let restored = CaptureClassifier.date(from: original, now: now),
                      CaptureClassifier.clockTime(in: original) != nil {
                next.date = validDate(restored, now: now)
                if next.type == .note { next.type = .event }
                next.whenLabel = whenLabel(for: next.date, now: now)
            }
            return next
        }

        merged = CaptureClassifier.exclusivePerSegment(merged)

        // Wenn KI alles verworfen hat, Regeln behalten.
        if merged.isEmpty { return rules }
        // Nach exclusive immer noch kürzer als Regeln → Regeln.
        if rules.count > 1, merged.count < rules.count {
            return enrichRulesWithAI(rules: rules, ai: ai, now: now)
        }
        return merged
    }

    /// Pro Regel-Segment optional Titel/when aus passendem KI-Item anreichern.
    private static func enrichRulesWithAI(rules: [CaptureSuggestion],
                                          ai: [CaptureSuggestion],
                                          now: Date) -> [CaptureSuggestion] {
        rules.enumerated().map { index, rule in
            guard let match = bestRuleMatch(for: rule, in: ai, index: index) else {
                return rule
            }
            var next = rule
            if !match.title.isEmpty, match.title.count >= 3 {
                next.title = match.title
            }
            if next.date == nil, let date = match.date {
                next.date = date
                next.whenLabel = whenLabel(for: date, now: now)
            }
            if next.type == .note, match.type == .event { next.type = .event }
            next.durationHours = max(next.durationHours, match.durationHours)
            return CaptureSuggestion(id: rule.id,
                                     type: next.type,
                                     title: next.title,
                                     date: next.date,
                                     durationHours: next.durationHours,
                                     whenLabel: next.whenLabel,
                                     rawSpoken: rule.rawSpoken)
        }
    }

    private static func bestRuleMatch(for item: CaptureSuggestion,
                                      in rules: [CaptureSuggestion],
                                      index: Int) -> CaptureSuggestion? {
        if index < rules.count,
           titlesLooselyMatch(rules[index].title, item.title) || rules.count == 1 {
            return rules[index]
        }
        return rules.first { titlesLooselyMatch($0.title, item.title) && $0.date != nil }
            ?? rules.first { titlesLooselyMatch($0.title, item.title) }
    }

    private static func hourMinute(_ date: Date?) -> (Int, Int)? {
        guard let date else { return nil }
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0, c.minute ?? 0)
    }

    private static func titlesLooselyMatch(_ a: String, _ b: String) -> Bool {
        let na = a.lowercased()
        let nb = b.lowercased()
        if na == nb { return true }
        if na.contains(nb) || nb.contains(na) { return true }
        return false
    }

    /// Das Modell verrechnet sich bei Wochentagen. Ein Termin, der vor heute
    /// liegt, war nie gemeint — dann lieber gar kein Datum, als eines, das
    /// den Eintrag im Kalender in der Vergangenheit vergräbt.
    private static func validDate(_ date: Date?, now: Date) -> Date? {
        guard let date else { return nil }
        let cal = Calendar.current
        return date < cal.startOfDay(for: now) ? nil : date
    }

    /// Die Dauer-Auswahl im Sheet geht in ganzen Stunden.
    private static func hours(from minutes: Int) -> Int {
        guard minutes > 0 else { return 1 }
        return min(4, max(1, Int((Double(minutes) / 60).rounded())))
    }

    private static func parseDate(_ raw: String) -> Date? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        for formatter in DateFormatter.promptDateFormats {
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    private static func whenLabel(for date: Date?, now: Date) -> String {
        guard let date else { return "flexibel" }
        let cal = Calendar.current
        let days = cal.dateComponents([.day],
                                      from: cal.startOfDay(for: now),
                                      to: cal.startOfDay(for: date)).day ?? 0
        switch days {
        case ..<1:   return "heute"
        case 1...6:  return "diese-woche"
        default:     return "nächste-woche"
        }
    }
}

private extension DateFormatter {
    static let promptStamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "EEEE, d. MMMM yyyy, HH:mm"
        return f
    }()

    /// Was das Modell realistischerweise zurückgibt.
    static let promptDateFormats: [DateFormatter] =
        ["yyyy-MM-dd HH:mm", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"].map { format in
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = format
            return f
        }
}
