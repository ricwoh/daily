import SwiftUI

// MARK: - Briefing-Karte auf "Heute"
//
// Zeigt sofort die Regel-Fassung. Kann das Gerät Apple Intelligence, wird sie
// kurz darauf leise durch die umformulierte Fassung ersetzt — ohne Badge,
// wie in docs/agents/PROJECT.md festgelegt.

struct BriefingCard: View {
    @EnvironmentObject var store: Store

    var body: some View {
        // Einmal pro Minute neu rechnen, damit "Jetzt" und "Als Nächstes"
        // nachziehen. Ein neues Briefing entsteht nur, wenn sich der
        // Fingerabdruck ändert.
        TimelineView(.everyMinute) { context in
            BriefingContent(facts: BriefingFacts.collect(
                events: store.calendarEvents,
                tasks: store.tasks,
                flexTodos: store.flexTodos,
                notes: store.notes,
                now: context.date))
        }
    }
}

private struct BriefingContent: View {
    let facts: BriefingFacts
    @State private var briefing: Briefing?

    var body: some View {
        let shown = briefing ?? BriefingComposer.rules(facts)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "sun.horizon.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.accent)
                Text(shown.headline)
                    .font(.system(size: 16, weight: .semibold))
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(shown.lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 14))
                        .foregroundColor(.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgElev)
        .cornerRadius(14)
        .animation(.easeInOut(duration: 0.25), value: shown)
        .task(id: facts.fingerprint) { await refresh() }
    }

    private func refresh() async {
        let fingerprint = facts.fingerprint
        if let cached = BriefingCache.load(matching: fingerprint) {
            briefing = cached
            return
        }
        // Die Regel-Fassung kostet nichts und wird nicht gespeichert —
        // so versucht es ein fähiges Gerät beim nächsten Mal erneut.
        briefing = BriefingComposer.rules(facts)

        guard let smart = await SmartBriefing.compose(facts),
              !Task.isCancelled, smart.fingerprint == fingerprint else { return }
        briefing = smart
        BriefingCache.save(smart)
    }
}
