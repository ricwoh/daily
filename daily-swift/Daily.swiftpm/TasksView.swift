import SwiftUI
import UIKit

// MARK: - Aufgaben (Nocturne · Filter + einplanen)

func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
    UIImpactFeedbackGenerator(style: style).impactOccurred()
}

struct TasksView: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false
    @State private var selectedTask: TaskItem? = nil
    @State private var filter: TaskFilter = .alle
    @State private var showUndo = false
    @State private var undoTask: Task<Void, Never>? = nil
    @State private var toast: String? = nil

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Color.bg.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 0) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(TaskFilter.allCases) { f in
                                NocturneChip(title: f.label, selected: filter == f) {
                                    filter = f
                                }
                            }
                        }
                        .padding(.horizontal, Nocturne.padX)
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 10)

                    List {
                        ForEach(store.filteredTasks(filter: filter)) { t in
                            TaskRow(task: t) {
                                if store.planTask(t) {
                                    flashToast("„\(t.title)“ eingeplant")
                                } else {
                                    flashToast("Keine Lücke frei")
                                }
                            }
                            .listRowBackground(Color.bgElev)
                            .listRowSeparatorTint(Color.white.opacity(0.08))
                            .contentShape(Rectangle())
                            .onTapGesture { selectedTask = t }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    haptic(.rigid)
                                    deleteWithUndo(t)
                                } label: {
                                    Label("Löschen", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading) {
                                Button {
                                    haptic(.medium)
                                    store.toggleImportant(t)
                                } label: {
                                    Label("Wichtig", systemImage: "exclamationmark")
                                }.tint(.accent)
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .listStyle(.plain)
                }

                if showUndo {
                    undoBanner
                } else if let toast {
                    Text(toast)
                        .font(.system(size: 13))
                        .foregroundColor(.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.bgElev2)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(Color.edgeMuted, lineWidth: 1)
                        )
                        .padding(.horizontal, 16)
                        .padding(.bottom, 14)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationTitle("Aufgaben")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NocturneIconButton(systemName: "plus") { showAdd = true }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Text("Nach links wischen löscht · Tap öffnet den Editor · „einplanen“ setzt die Aufgabe in die nächste Lücke")
                    .font(.system(size: 11.5))
                    .foregroundColor(.text2)
                    .padding(.horizontal, Nocturne.padX)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.bg.opacity(0.92))
            }
            .sheet(isPresented: $showAdd) { AddTaskSheet() }
            .sheet(item: $selectedTask) { task in TaskEditorSheet(task: task) }
            .onDisappear { undoTask?.cancel() }
        }
    }

    private var undoBanner: some View {
        HStack(spacing: 16) {
            Text("Aufgabe gelöscht")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.textPrimary)
            Spacer()
            Button("Rückgängig") {
                undoTask?.cancel()
                store.undoDeleteTask()
                withAnimation { showUndo = false }
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.accentLight)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(Color.bgElev2)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.edgeMuted, lineWidth: 1)
        )
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func deleteWithUndo(_ task: TaskItem) {
        withAnimation {
            store.deleteTaskUndoable(task)
            showUndo = true
        }
        undoTask?.cancel()
        undoTask = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled {
                await MainActor.run {
                    withAnimation { showUndo = false }
                    store.clearUndo()
                }
            }
        }
    }

    private func flashToast(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            await MainActor.run {
                withAnimation { if toast == text { toast = nil } }
            }
        }
    }
}

struct TaskRow: View {
    let task: TaskItem
    var onPlan: (() -> Void)? = nil
    @EnvironmentObject var store: Store

    var body: some View {
        HStack(spacing: 11) {
            Button {
                haptic(.light)
                store.toggleTask(task)
            } label: {
                NocturneCheck(done: task.done)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: task.important ? "exclamationmark.circle.fill" : "circle.dashed")
                        .font(.system(size: 12))
                        .foregroundColor(task.important ? .accent : .hairline)
                    Text(task.title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(task.done ? .text3 : .textPrimary)
                        .strikethrough(task.done)
                }
                Text(task.meta)
                    .font(.system(size: 11.5))
                    .foregroundColor(.text3)
            }
            Spacer(minLength: 4)
            if !task.done, let onPlan {
                Button("einplanen", action: onPlan)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.accentLight)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color.accent.opacity(0.5), lineWidth: 1)
                    )
                    .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }
}

struct AddTaskSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var title = ""
    @State private var when = "heute"
    @State private var important = false
    let whens = ["heute", "diese-woche", "nächste-woche", "flexibel"]

    var body: some View {
        NavigationStack {
            ZStack {
                Color.bg.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 16) {
                    TextField("Aufgabe", text: $title)
                        .padding(12)
                        .background(Color.bgElev)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .nocturneHairline(10)

                    Text("WANN")
                        .font(.system(size: 11, weight: .medium))
                        .tracking(1.2)
                        .foregroundColor(.text3)
                    FlowWhenPicker(whens: whens, selection: $when)

                    Toggle(isOn: $important) {
                        Text("Wichtig").font(.system(size: 14))
                    }
                    .tint(.accent)
                    .padding(12)
                    .background(Color.bgElev)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .nocturneHairline(10)

                    NocturneOutlineButton(title: "Sichern") {
                        store.addTask(title, important: important, when: when)
                        dismiss()
                    }
                    .disabled(title.isEmpty)
                    .opacity(title.isEmpty ? 0.45 : 1)

                    Spacer()
                }
                .padding(18)
            }
            .navigationTitle("Neue Aufgabe")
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

struct FlowWhenPicker: View {
    let whens: [String]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 6) {
            ForEach(whens, id: \.self) { w in
                NocturneChip(title: w, selected: selection == w) {
                    selection = w
                }
            }
        }
    }
}

struct TaskEditorSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var draft: TaskItem
    @State private var when: String
    let whens = ["heute", "diese-woche", "nächste-woche", "flexibel"]

    init(task: TaskItem) {
        _draft = State(initialValue: task)
        let match = ["heute", "diese-woche", "nächste-woche", "flexibel"]
            .first { task.meta.lowercased().contains($0) } ?? "flexibel"
        _when = State(initialValue: match)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.bg.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 16) {
                    TextField("Aufgabe", text: $draft.title)
                        .padding(12)
                        .background(Color.bgElev)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .nocturneHairline(10)

                    Text("WANN")
                        .font(.system(size: 11, weight: .medium))
                        .tracking(1.2)
                        .foregroundColor(.text3)
                    FlowWhenPicker(whens: whens, selection: $when)

                    Toggle(isOn: $draft.important) {
                        Text("Wichtig").font(.system(size: 14))
                    }
                    .tint(.accent)
                    .padding(12)
                    .background(Color.bgElev)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .nocturneHairline(10)

                    Toggle(isOn: $draft.done) {
                        Text("Erledigt").font(.system(size: 14))
                    }
                    .tint(.accent)
                    .padding(12)
                    .background(Color.bgElev)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .nocturneHairline(10)

                    HStack(spacing: 9) {
                        NocturneOutlineButton(title: "Sichern") {
                            draft.meta = when
                            store.updateTask(draft)
                            dismiss()
                        }
                        .disabled(draft.title.isEmpty)
                        .opacity(draft.title.isEmpty ? 0.45 : 1)

                        Button("Löschen") {
                            store.deleteTask(draft)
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
            .navigationTitle("Aufgabe")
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
