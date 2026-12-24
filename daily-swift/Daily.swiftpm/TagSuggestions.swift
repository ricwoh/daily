import SwiftUI

// MARK: - Tag-Vorschläge über der Tastatur

extension View {
    /// Zeigt vorhandene Tags zum Antippen, sobald in einem der Felder ein # getippt wird.
    func tagSuggestions(for fields: Binding<String>..., enabled: Bool = true) -> some View {
        modifier(TagSuggestions(fields: fields, enabled: enabled))
    }
}

private struct TagSuggestions: ViewModifier {
    @EnvironmentObject var store: Store
    let fields: [Binding<String>]
    let enabled: Bool
    @State private var active: (field: Int, completion: TagCompletion)?

    private var tags: [String] {
        guard enabled, let active else { return [] }
        return active.completion.matches(in: store.allTags)
    }

    func body(content: Content) -> some View {
        content
            // Als Leiste am unteren Rand statt als Formularzeile: das Formular
            // verschiebt sich nicht, und die Tastatur bleibt offen.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !tags.isEmpty { bar }
            }
            .onChange(of: fields.map(\.wrappedValue)) { old, new in
                guard let i = new.indices.first(where: { old[$0] != new[$0] }) else { return }
                active = TagCompletion(old: old[i], new: new[i]).map { (i, $0) }
            }
    }

    private var bar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tags, id: \.self) { tag in
                    FilterChip(title: "#\(tag)", selected: true) { insert(tag) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .background(.bar)
    }

    private func insert(_ tag: String) {
        guard let active else { return }
        let field = fields[active.field]
        field.wrappedValue = active.completion.inserting(tag, into: field.wrappedValue)
    }
}
