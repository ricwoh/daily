import Foundation

// MARK: - Persistenz (JSON im Documents-Ordner der App)
//
// Die Datei liegt im privaten Bereich der App auf dem Gerät, NICHT im
// Projektordner. Ein Pull in Working Copy überschreibt also nur den Code,
// niemals die Daten — und die Daten landen umgekehrt nie auf GitHub.

/// Alles, was die App sich merkt. Das Wetter fehlt bewusst: es sind
/// Platzhalterdaten, die später von einer Wetter-API kommen sollen.
struct DailyData: Codable {
    var schemaVersion: Int = 1
    var events: [PlanEvent] = []
    var flexTodos: [TaskItem] = []
    var tasks: [TaskItem] = []
    var notes: [Note] = []
    var calendarEvents: [CalEvent] = []
}

enum DailyStorage {
    static let fileName = "daily-data.json"

    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent(fileName)
    }

    /// Liest die gespeicherten Daten. `nil` heißt: noch nie gespeichert
    /// (erster Start) — dann startet der Store mit Beispieldaten.
    static func load() -> DailyData? {
        guard let raw = try? Data(contentsOf: fileURL) else { return nil }
        do {
            return try JSONDecoder().decode(DailyData.self, from: raw)
        } catch {
            // Kaputte Datei nicht wegwerfen, sondern beiseitelegen —
            // vielleicht lässt sich später noch was daraus retten.
            let stamp = Int(Date().timeIntervalSince1970)
            let backup = fileURL.deletingLastPathComponent()
                .appendingPathComponent("daily-data-defekt-\(stamp).json")
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            print("Daily: Datei unlesbar, beiseitegelegt als \(backup.lastPathComponent) – \(error)")
            return nil
        }
    }

    static func save(_ data: DailyData) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            // .atomic: erst komplett schreiben, dann umbenennen. Stürzt die App
            // mittendrin ab, bleibt die alte Datei heil statt halb überschrieben.
            try encoder.encode(data).write(to: fileURL, options: .atomic)
        } catch {
            print("Daily: Speichern fehlgeschlagen – \(error)")
        }
    }
}
