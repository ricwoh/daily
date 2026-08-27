import Foundation
import NaturalLanguage

// MARK: - Sprachwerkzeuge von Apple (kein KI-Modell nötig)
//
// Beides gibt es seit iOS 12 bzw. noch länger, auf jedem Gerät, offline und
// ohne Apple Intelligence. Das ist die "Schlauigkeit ohne KI", die eine
// handgepflegte Wortliste nie erreicht:
//
//   NSDataDetector  versteht Datums- und Zeitangaben in normalem Deutsch
//                   ("am Freitag um 13 Uhr", "nächsten Dienstag")
//   NLTagger        sagt für jedes Wort, ob es Verb, Substantiv usw. ist
//
// Wichtig: beides ergänzt die Regeln in CaptureClassifier, es ersetzt sie
// nicht. Wo ein Werkzeug nichts findet, greifen weiter die Regeln.

enum LanguageTools {

    // MARK: Datum

    private static let dateDetector: NSDataDetector? = {
        try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
    }()

    /// Erstes erkanntes Datum im Text. Relative Angaben ("morgen", "am
    /// Freitag") löst der Detektor gegen die aktuelle Zeit auf.
    static func firstDate(in text: String) -> Date? {
        guard let detector = dateDetector else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return detector.firstMatch(in: text, options: [], range: range)?.date
    }

    // MARK: Wortarten

    /// Hilfs- und Modalverben. Sie stehen in Aussagesätzen ("Das Buch WAR
    /// gut") und sind deshalb gerade kein Zeichen für eine Aufgabe.
    private static let finiteMarkers: Set<String> = [
        "ist", "war", "sind", "waren", "bin", "bist", "seid",
        "hat", "hatte", "habe", "haben", "hast", "hatten",
        "wird", "wurde", "werden", "wurden", "worden",
        "kann", "konnte", "können", "will", "wollte", "wollen",
        "muss", "musste", "müssen", "soll", "sollte", "sollen",
        "darf", "durfte", "dürfen", "mag", "mochte", "mögen",
        "gefallen", "gewesen", "gemacht", "gesagt",
    ]

    private static func tagger(for text: String) -> NLTagger {
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = text
        // Sprache festnageln — bei kurzen Fetzen rät die Automatik oft falsch.
        tagger.setLanguage(.german, range: text.startIndex..<text.endIndex)
        return tagger
    }

    /// Verben in Grundform, wie sie in "Milch kaufen" oder "Mutter anrufen"
    /// stehen. Partizipien und Hilfsverben bleiben draußen.
    static func actionVerbs(in text: String) -> Set<String> {
        guard !text.isEmpty else { return [] }
        var result: Set<String> = []
        let tagger = tagger(for: text)

        tagger.enumerateTags(in: text.startIndex..<text.endIndex,
                             unit: .word,
                             scheme: .lexicalClass,
                             options: [.omitPunctuation, .omitWhitespace]) { tag, range in
            guard tag == .verb else { return true }
            let word = String(text[range]).lowercased()
            let looksInfinitive = word.hasSuffix("en") || word.hasSuffix("eln") || word.hasSuffix("ern")
            if looksInfinitive && !finiteMarkers.contains(word) {
                result.insert(word)
            }
            return true
        }
        return result
    }

    /// Enthält der Text ein gebeugtes Hilfs- oder Modalverb? Dann ist es eher
    /// eine Aussage ("Das Buch war gut") als eine Aufgabe ("Buch lesen").
    static func hasFiniteVerb(in text: String) -> Bool {
        let words = text.lowercased()
            .split(whereSeparator: { !($0.isLetter) })
            .map(String.init)
        return words.contains(where: finiteMarkers.contains)
    }
}
