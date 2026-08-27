import SwiftUI

// MARK: - Theme (Farben aus dem Mockup)

extension Color {
    static let bg         = Color(red: 0,     green: 0,     blue: 0)        // #000000
    static let bgElev     = Color(red: 0.110, green: 0.110, blue: 0.118)    // #1c1c1e
    static let bgElev2    = Color(red: 0.173, green: 0.173, blue: 0.180)    // #2c2c2e
    static let accent     = Color(red: 1.0,   green: 0.624, blue: 0.039)    // #ff9f0a
    static let accentSoft = Color(red: 1.0,   green: 0.624, blue: 0.039).opacity(0.16)
    static let redA       = Color(red: 1.0,   green: 0.271, blue: 0.227)    // #ff453a
    static let text2      = Color(red: 0.922, green: 0.922, blue: 0.961).opacity(0.60)
    static let text3      = Color(red: 0.922, green: 0.922, blue: 0.961).opacity(0.30)

    static let dotFocus  = Color(red: 1.0,   green: 0.624, blue: 0.039)
    static let dotSport  = Color(red: 0.188, green: 0.820, blue: 0.345)
    static let dotChill  = Color(red: 0.392, green: 0.824, blue: 1.0)
    static let dotSchool = Color(red: 0.749, green: 0.353, blue: 0.949)
    static let dotTodo   = Color(red: 1.0,   green: 0.271, blue: 0.227)
    static let dotMeal   = Color(red: 1.0,   green: 0.839, blue: 0.039)
}

enum Category: String, CaseIterable, Identifiable, Codable {
    case focus, sport, chill, school, todo, meal
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .focus:  return .dotFocus
        case .sport:  return .dotSport
        case .chill:  return .dotChill
        case .school: return .dotSchool
        case .todo:   return .dotTodo
        case .meal:   return .dotMeal
        }
    }
    var label: String {
        switch self {
        case .focus:  return "Fokus"
        case .sport:  return "Sport"
        case .chill:  return "Chill"
        case .school: return "Schule"
        case .todo:   return "To-Do"
        case .meal:   return "Essen"
        }
    }
}
