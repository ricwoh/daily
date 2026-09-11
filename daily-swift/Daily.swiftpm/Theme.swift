import SwiftUI

// MARK: - Nocturne Theme (Claude Design · Daily.dc.html)

extension Color {
    /// #161826
    static let bg         = Color(red: 0.086, green: 0.094, blue: 0.149)
    /// #232532
    static let bgElev     = Color(red: 0.137, green: 0.145, blue: 0.196)
    /// #2b2d3c
    static let bgElev2    = Color(red: 0.169, green: 0.176, blue: 0.235)
    /// #9184d9 — Blurple-Akzent
    static let accent     = Color(red: 0.569, green: 0.518, blue: 0.851)
    static let accentSoft = Color(red: 0.569, green: 0.518, blue: 0.851).opacity(0.16)
    /// #d2cefd
    static let accentLight = Color(red: 0.824, green: 0.808, blue: 0.992)
    /// #b5abfc
    static let accentMid  = Color(red: 0.710, green: 0.671, blue: 0.988)
    /// #e9e9ed
    static let textPrimary = Color(red: 0.914, green: 0.914, blue: 0.929)
    /// #b2b6ca
    static let text2      = Color(red: 0.698, green: 0.714, blue: 0.792)
    /// #9397ab
    static let text3      = Color(red: 0.576, green: 0.592, blue: 0.671)
    /// #3f424d Hairline
    static let hairline   = Color(red: 0.247, green: 0.259, blue: 0.302)
    /// #595d6c
    static let edgeMuted  = Color(red: 0.349, green: 0.365, blue: 0.424)
    static let redA       = Color(red: 0.851, green: 0.467, blue: 0.467)

    // Kategorie-Punkte (OKLCH 0.74/0.09 aus dem Design)
    static let dotFocus  = Color(red: 0.569, green: 0.518, blue: 0.851) // Fokus = Akzent
    static let dotSport  = Color(red: 0.464, green: 0.740, blue: 0.593) // #76bd97
    static let dotChill  = Color(red: 0.427, green: 0.710, blue: 0.855) // #6db5da
    static let dotSchool = Color(red: 0.785, green: 0.594, blue: 0.793) // #c897ca
    static let dotTodo   = Color(red: 0.870, green: 0.586, blue: 0.538) // #de9589
    static let dotMeal   = Color(red: 0.772, green: 0.654, blue: 0.402) // #c5a767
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

// MARK: - Gemeinsame Nocturne-Bausteine

enum Nocturne {
    static let radiusCard: CGFloat = 14
    static let radiusRow: CGFloat = 10
    static let radiusChip: CGFloat = 8
    static let padX: CGFloat = 18
}

struct NocturneCard<Content: View>: View {
    var radius: CGFloat = Nocturne.radiusCard
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .background(Color.bgElev)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Color.hairline, lineWidth: 1)
            )
    }
}

struct NocturneOutlineButton: View {
    let title: String
    var prominent: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(prominent ? .accentLight : .text2)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(prominent ? Color.accent : Color.white.opacity(0.16), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

struct NocturneIconButton: View {
    let systemName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.accentLight)
                .frame(width: 38, height: 38)
                .overlay(
                    RoundedRectangle(cornerRadius: Nocturne.radiusChip, style: .continuous)
                        .stroke(Color.white.opacity(0.16), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

struct NocturneCheck: View {
    let done: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(done ? Color.accent : Color.edgeMuted, lineWidth: 1.5)
                .frame(width: 22, height: 22)
            if done {
                Circle().fill(Color.accent).frame(width: 22, height: 22)
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.bg)
            }
        }
    }
}

struct NocturneChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(selected ? .accentLight : .text2)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? Color.accentSoft : Color.bgElev)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(selected ? Color.accent : Color.hairline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

struct NocturneSectionLabel: View {
    let text: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text.uppercased())
                .font(.system(size: 11, weight: .medium))
                .tracking(1.4)
                .foregroundColor(.text3)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 11.5))
                    .foregroundColor(.text3)
            }
        }
    }
}

extension View {
    func nocturneHairline(_ radius: CGFloat = Nocturne.radiusCard) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(Color.hairline, lineWidth: 1)
        )
    }
}
