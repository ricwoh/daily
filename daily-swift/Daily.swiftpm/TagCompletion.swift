import Foundation

// MARK: - Tag-Vervollständigung (reine Textlogik)

/// Der #Tag, an dem gerade geschrieben wird. Wortgrenzen wie in
/// `Note.extractTags`, damit nur vorgeschlagen wird, was auch als Tag zählt.
struct TagCompletion: Equatable {
    /// Was zwischen # und Schreibstelle steht, klein geschrieben.
    let query: String
    /// Das ganze Wort samt #, als Zeichenpositionen im Text.
    let range: Range<Int>

    /// Leitet die Schreibstelle aus der Änderung ab, denn TextEditor und
    /// TextField verraten die Cursorposition nicht ohne Weiteres.
    init?(old: String, new: String) {
        let before = Array(old), after = Array(new)
        let shared = min(before.count, after.count)
        var prefix = 0
        while prefix < shared, before[prefix] == after[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < shared - prefix,
              before[before.count - 1 - suffix] == after[after.count - 1 - suffix] { suffix += 1 }
        let caret = after.count - suffix

        var start = caret
        while start > 0, Self.isWordCharacter(after[start - 1]) { start -= 1 }
        guard start < caret, after[start] == "#" else { return nil }
        var end = caret
        while end < after.count, Self.isWordCharacter(after[end]) { end += 1 }

        query = String(after[(start + 1)..<caret]).lowercased()
        range = start..<end
    }

    /// Passende vorhandene Tags; nur # liefert alle, ein fertiger Tag sich selbst nicht.
    func matches(in tags: [String]) -> [String] {
        tags.filter { $0.hasPrefix(query) && $0 != query }
    }

    /// Ersetzt das angefangene Wort durch den Tag, mit Leerzeichen zum Weiterschreiben.
    func inserting(_ tag: String, into text: String) -> String {
        let chars = Array(text)
        guard range.upperBound <= chars.count else { return text }
        let rest = String(chars[range.upperBound...])
        let space = rest.first?.isWhitespace == true ? "" : " "
        return String(chars[..<range.lowerBound]) + "#" + tag + space + rest
    }

    private static func isWordCharacter(_ c: Character) -> Bool {
        c.isLetter || c.isNumber || c == "#"
    }
}
