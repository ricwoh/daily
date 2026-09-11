import Foundation
import SwiftUI

// MARK: - Models

struct PlanEvent: Identifiable, Codable {
    var id = UUID()
    var time: String
    var end: String
    var title: String
    var meta: String
    var cat: Category
    var now: Bool = false
}

struct TaskItem: Identifiable, Codable {
    var id = UUID()
    var title: String
    var meta: String
    var done: Bool = false
    var important: Bool = false
}

struct Note: Identifiable, Codable {
    var id = UUID()
    var title: String
    var body: String
    var date: String
    var useCount: Int = 1
    var archived: Bool = false
    var lastViewed: Date = Date()
    var tags: [String] = []

    static func extractTags(title: String, body: String) -> [String] {
        let text = title + " " + body
        let words = text.split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "#") })
        var result: [String] = []
        for w in words where w.hasPrefix("#") && w.count > 1 {
            let tag = String(w.dropFirst()).lowercased()
            if !result.contains(tag) { result.append(tag) }
        }
        return result
    }
}

struct WeatherDay: Identifiable, Codable {
    var id = UUID()
    var label: String
    var temp: Int
    var desc: String
    var symbol: String
    var outfit: String
    var rainy: Bool = false
}

struct CalEvent: Identifiable, Codable {
    var id = UUID()
    var day: Int
    var startMinutes: Int
    var durationMinutes: Int
    var title: String
    var cat: Category

    var startHour: Int { startMinutes / 60 }
    var startMinute: Int { startMinutes % 60 }
    var startLabel: String { String(format: "%02d:%02d", startHour, startMinute) }
    var endMinutes: Int { startMinutes + durationMinutes }
    var endLabel: String { String(format: "%02d:%02d", endMinutes / 60, endMinutes % 60) }
}

struct RoutineRow: Identifiable, Codable {
    var id = UUID()
    var title: String
    var meta: String
    var cat: Category
    var on: Bool
}

struct PlanGap: Identifiable, Equatable {
    var id = UUID()
    var day: Int
    var startMinutes: Int
    var lengthMinutes: Int
}

enum PlanBandKind {
    case gap(PlanGap)
    case event(CalEvent)
}

struct PlanBandItem: Identifiable {
    let id: String
    let kind: PlanBandKind
    let timeLabel: String
    let isNow: Bool
    let dot: Color

    init(kind: PlanBandKind, timeLabel: String, isNow: Bool, dot: Color) {
        switch kind {
        case .gap(let gap):
            self.id = "gap-\(gap.day)-\(gap.startMinutes)-\(gap.lengthMinutes)"
        case .event(let ev):
            self.id = "ev-\(ev.id.uuidString)"
        }
        self.kind = kind
        self.timeLabel = timeLabel
        self.isNow = isNow
        self.dot = dot
    }
}
