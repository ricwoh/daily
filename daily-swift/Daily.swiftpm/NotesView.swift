import SwiftUI

// MARK: - Notizen (Karten-Raster · Nocturne)

struct NotesView: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false
    @State private var selectedNote: Note? = nil
    @State private var selectedTag: String? = nil

    private let cols = [GridItem(.flexible(), spacing: 11), GridItem(.flexible(), spacing: 11)]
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

    var body: some View {
        NavigationStack {
            ZStack {
                Color.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        tagFilterBar

                        LazyVGrid(columns: cols, spacing: 11) {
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
                        .padding(.horizontal, Nocturne.padX)
                        .padding(.bottom, 20)
                    }
                    .padding(.top, 8)
                }
            }
            .navigationTitle("Notizen")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NocturneIconButton(systemName: "square.and.pencil") { showAdd = true }
                }
            }
            .sheet(isPresented: $showAdd) { AddNoteSheet() }
            .sheet(item: $selectedNote) { note in NoteEditorSheet(note: note) }
        }
    }

    private var tagFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                NocturneChip(title: "Alle", selected: selectedTag == nil) {
                    selectedTag = nil
                }
                ForEach(store.allTags, id: \.self) { tag in
                    NocturneChip(title: "#\(tag)", selected: selectedTag == tag) {
                        selectedTag = tag
                    }
                }
                NocturneChip(title: "Archiv", selected: selectedTag == archiveTag) {
                    selectedTag = archiveTag
                }
            }
            .padding(.horizontal, Nocturne.padX)
        }
    }
}

struct TagPill: View {
    let tag: String

    var body: some View {
        Text("#\(tag)")
            .font(.system(size: 9.5, weight: .medium))
            .foregroundColor(.accentLight)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color.accentSoft)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

struct NoteCard: View {
    let note: Note
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 6) {
                Text(note.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.textPrimary)
                    .lineLimit(2)
                Spacer(minLength: 0)
                if note.useCount > 8 {
                    Text("häufig")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.accentLight)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.accentSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
            }
            Text(note.body)
                .font(.system(size: 11.5))
                .foregroundColor(.text2)
                .lineLimit(4)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            if !note.tags.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(note.tags.prefix(3)), id: \.self) { tag in
                        TagPill(tag: tag)
                    }
                }
            }
            Text(note.date)
                .font(.system(size: 10.5))
                .foregroundColor(.text2)
        }
        .padding(12)
        .frame(minHeight: 126, alignment: .topLeading)
        .frame(maxWidth: .infinity)
        .background(Color.bgElev)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .nocturneHairline(12)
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
            ZStack {
                Color.bg.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 11) {
                    TextField("Titel", text: $title)
                        .padding(12)
                        .background(Color.bgElev)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .nocturneHairline(10)

                    TextEditor(text: $body_)
                        .scrollContentBackground(.hidden)
                        .padding(11)
                        .frame(minHeight: 150)
                        .background(Color.bgElev)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .nocturneHairline(10)
                        .overlay(alignment: .topLeading) {
                            if body_.isEmpty {
                                Text("Notiz… #tags werden erkannt")
                                    .foregroundColor(.text3)
                                    .padding(19)
                                    .allowsHitTesting(false)
                            }
                        }

                    NocturneOutlineButton(title: "Sichern") {
                        store.addNote(title, body: body_)
                        dismiss()
                    }
                    Spacer()
                }
                .padding(18)
            }
            .navigationTitle("Neue Notiz")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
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
            ZStack {
                Color.bg.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 11) {
                    TextField("Titel", text: $draft.title)
                        .padding(12)
                        .background(Color.bgElev)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .nocturneHairline(10)

                    TextEditor(text: $draft.body)
                        .scrollContentBackground(.hidden)
                        .padding(11)
                        .frame(minHeight: 180)
                        .background(Color.bgElev)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .nocturneHairline(10)

                    HStack(spacing: 9) {
                        NocturneOutlineButton(title: "Sichern") {
                            store.updateNote(draft)
                            dismiss()
                        }
                        Button(draft.archived ? "Aus Archiv" : "Archivieren") {
                            store.toggleArchive(draft)
                            dismiss()
                        }
                        .font(.system(size: 14))
                        .foregroundColor(.text2)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 13)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.white.opacity(0.16), lineWidth: 1)
                        )
                    }
                    Spacer()
                }
                .padding(18)
            }
            .navigationTitle("Notiz")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
