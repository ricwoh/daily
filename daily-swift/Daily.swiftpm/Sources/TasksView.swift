import SwiftUI
import UIKit

// MARK: - Aufgaben

func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
    UIImpactFeedbackGenerator(style: style).impactOccurred()
}

struct TasksView: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false
    @State private var selectedTask: TaskItem? = nil
    @State private var showUndo = false
    @State private var undoTask: Task<Void, Never>? = nil

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Color.bg.ignoresSafeArea()
                List {
                    ForEach(store.sortedTasks) { t in
                        TaskRow(task: t)
                            .listRowBackground(Color.bgElev)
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

                if showUndo {
                    HStack(spacing: 16) {
                        Text("Aufgabe gelöscht")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white)
                        Spacer()
                        Button("Rückgängig") {
                            undoTask?.cancel()
                            store.undoDeleteTask()
                            withAnimation { showUndo = false }
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.accent)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .background(Color.bgElev2)
                    .cornerRadius(12)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 14)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationTitle("Aufgaben")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showAdd) { AddTaskSheet() }
            .sheet(item: $selectedTask) { task in TaskEditorSheet(task: task) }
            .onDisappear { undoTask?.cancel() }
        }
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
}

struct TaskRow: View {
    let task: TaskItem
    @EnvironmentObject var store: Store

    var body: some View {
        HStack(spacing: 12) {
            Button {
                haptic(.light)
                store.toggleTask(task)
            } label: {
                ZStack {
                    Circle()
                        .stroke(task.done ? Color.accent : Color.text3, lineWidth: 1.5)
                        .frame(width: 22, height: 22)
                    if task.done {
                        Circle().fill(Color.accent).frame(width: 22, height: 22)
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.bg)
                    }
                }
            }
            .buttonStyle(.plain)

            if task.important {
                Image(systemName: "exclamationmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.accent)
                    .frame(width: 10)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(task.title)
                    .font(.system(size: 15.5, weight: .medium))
                    .foregroundColor(task.done ? .text2 : .white)
                    .strikethrough(task.done)
                Text(task.meta).font(.system(size: 12.5)).foregroundColor(.text2)
            }
            Spacer()
        }
        .padding(.vertical, 2)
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
            Form {
                Section("Aufgabe") {
                    TextField("Titel", text: $title)
                }
                Section("Wann") {
                    Picker("Wann", selection: $when) {
                        ForEach(whens, id: \.self) { Text($0) }
                    }.pickerStyle(.segmented)
                }
                Section {
                    Toggle("Wichtig", isOn: $important)
                }
            }
            .navigationTitle("Neue Aufgabe")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { store.addTask(title, important: important, when: when); dismiss() }
                        .disabled(title.isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct TaskEditorSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var draft: TaskItem
    let whens = ["heute", "diese-woche", "nächste-woche", "flexibel"]

    init(task: TaskItem) { _draft = State(initialValue: task) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Aufgabe") {
                    TextField("Titel", text: $draft.title)
                }
                Section("Wann") {
                    Picker("Wann", selection: $draft.meta) {
                        ForEach(whens, id: \.self) { Text($0) }
                    }.pickerStyle(.segmented)
                }
                Section {
                    Toggle("Wichtig",  isOn: $draft.important)
                    Toggle("Erledigt", isOn: $draft.done)
                }
            }
            .navigationTitle("Aufgabe bearbeiten")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { store.updateTask(draft); dismiss() }
                        .disabled(draft.title.isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
