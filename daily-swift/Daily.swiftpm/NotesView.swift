import SwiftUI

// MARK: - Notizen (Karten-Raster)

struct NotesView: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false
    @State private var selectedNote: Note? = nil
    @State private var selectedTag: String? = nil

    private let cols = [GridItem(.adaptive(minimum: 220), spacing: 16)]
    private let archiveTag = "__archive__"

    private var visibleNotes: [Note] {
        if selectedTag == archiveTag {
            return store.notes
                .filter { $0.archived }
                .sorted { $0.lastViewed > $1.lastViewed }
        }
        if let selectedTag {
            return store.notes
                .filter { !$0.archived && $0.tags.contains(selectedTag) }
                .sorted { $0.lastViewed > $1.lastViewed }
        }
        return store.notes
            .filter { !$0.archived }
            .sorted { $0.lastViewed > $1.lastViewed }
    }

    private var sectionTitle: String {
        if selectedTag == archiveTag { return "Archiv" }
        if let selectedTag { return "#\(selectedTag)" }
        return "Zuletzt angesehen"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        tagFilterBar

                        Text(sectionTitle.uppercased())
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(.text2)
                            .padding(.horizontal, 20)

                        LazyVGrid(columns: cols, spacing: 16) {
                            ForEach(visibleNotes) { n in
                                NoteCard(note: n)
                                    .onTapGesture {
                                        store.markViewed(n)
                                        selectedNote = n
                                    }
                                    .contextMenu {
                                        Button {
                                            store.toggleArchive(n)
                                        } label: {
                                            Label(n.archived ? "Aus Archiv" : "Archivieren",
                                                  systemImage: n.archived ? "tray.and.arrow.up" : "archivebox")
                                        }
                                        Button(role: .destructive) { store.deleteNote(n) } label: {
                                            Label("Löschen", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                    }
                    .padding(.top, 12)
                }
            }
            .navigationTitle("Notizen")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "square.and.pencil") }
                }
            }
            .sheet(isPresented: $showAdd) { AddNoteSheet() }
            .sheet(item: $selectedNote) { note in NoteEditorSheet(note: note) }
        }
    }

    private var tagFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(title: "Alle", selected: selectedTag == nil) {
                    selectedTag = nil
                }
                ForEach(store.allTags, id: \.self) { tag in
                    FilterChip(title: "#\(tag)", selected: selectedTag == tag) {
                        selectedTag = tag
                    }
                }
                FilterChip(title: "Archiv", selected: selectedTag == archiveTag) {
                    selectedTag = archiveTag
                }
            }
            .padding(.horizontal, 20)
        }
    }
}

struct FilterChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(selected ? .accent : .text2)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? Color.accentSoft : Color.bgElev)
                .cornerRadius(16)
        }
        .buttonStyle(.plain)
    }
}

struct TagPill: View {
    let tag: String

    var body: some View {
        Text("#\(tag)")
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundColor(.accent)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.accentSoft)
            .cornerRadius(6)
    }
}

struct NoteCard: View {
    let note: Note
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(note.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                Spacer()
                if note.useCount > 8 {
                    Text("häufig").font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.accent)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.accentSoft).cornerRadius(6)
                }
            }
            Text(note.body).font(.system(size: 13)).foregroundColor(.text2).lineLimit(4)
            if !note.tags.isEmpty {
                HStack(spacing: 5) {
                    ForEach(Array(note.tags.prefix(3)), id: \.self) { tag in
                        TagPill(tag: tag)
                    }
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
            Text(note.date).font(.system(size: 11.5)).foregroundColor(.text3)
        }
        .padding(14)
        .frame(height: 150, alignment: .topLeading)
        .frame(maxWidth: .infinity)
        .background(Color.bgElev).cornerRadius(14)
        .contentShape(Rectangle())
    }
}

struct AddNoteSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var title = ""
    @State private var body_ = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Titel", text: $title)
                ZStack(alignment: .topLeading) {
                    if body_.isEmpty {
                        Text("Notiz…").foregroundColor(.text3).padding(.top, 8)
                    }
                    TextEditor(text: $body_).frame(minHeight: 160)
                }
            }
            .tagSuggestions(for: $title, $body_)
            .navigationTitle("Neue Notiz")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { store.addNote(title, body: body_); dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct NoteEditorSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var draft: Note

    init(note: Note) { _draft = State(initialValue: note) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Titel", text: $draft.title)
                ZStack(alignment: .topLeading) {
                    if draft.body.isEmpty {
                        Text("Notiz…").foregroundColor(.text3).padding(.top, 8)
                    }
                    TextEditor(text: $draft.body).frame(minHeight: 200)
                }
            }
            .tagSuggestions(for: $draft.title, $draft.body)
            .navigationTitle("Notiz bearbeiten")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { store.updateNote(draft); dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
