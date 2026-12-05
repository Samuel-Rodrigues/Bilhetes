import SwiftUI

/// List of deleted notes with a read-only preview of the selected one.
struct TrashView: View {
    let store: NoteStore
    let restore: (NoteModel) -> Void
    let deleteForever: (NoteModel) -> Void
    let emptyTrash: () -> Void

    @State private var selection: UUID?

    private var selected: NoteModel? {
        store.trash.first { $0.id == selection }
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.trash.isEmpty {
                ContentUnavailableView(
                    "A Lixeira está vazia",
                    systemImage: "trash",
                    description: Text("Notas apagadas ficam aqui até você apagá-las permanentemente.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HSplitView {
                    List(store.trash, selection: $selection) { note in
                        TrashRow(note: note)
                            .tag(note.id)
                    }
                    .frame(minWidth: 200, idealWidth: 250, maxWidth: 360)
                    .onDeleteCommand {
                        if let selected { deleteForever(selected) }
                    }

                    Group {
                        if let selected {
                            TrashPreview(note: selected)
                        } else {
                            Text("Selecione uma nota")
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .frame(minWidth: 260, maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            Divider()
            HStack {
                Button("Esvaziar Lixeira…", action: emptyTrash)
                    .disabled(store.trash.isEmpty)
                Spacer()
                Button("Apagar Permanentemente…") {
                    if let selected { deleteForever(selected) }
                }
                .disabled(selected == nil)
                Button("Recuperar") {
                    if let selected { restore(selected) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selected == nil)
            }
            .padding(12)
        }
        .onAppear(perform: keepSelectionValid)
        .onChange(of: store.trash.map(\.id)) { keepSelectionValid() }
    }

    /// After a restore or a permanent delete, select the next note in the list.
    private func keepSelectionValid() {
        if selection == nil || !store.trash.contains(where: { $0.id == selection }) {
            selection = store.trash.first?.id
        }
    }
}

private struct TrashRow: View {
    let note: NoteModel

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(Color(nsColor: note.color.background))
                .overlay(Circle().strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(note.title)
                    .lineLimit(1)
                if let deletedAt = note.deletedAt {
                    Text("Apagada \(deletedAt.formatted(.relative(presentation: .named)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

private struct TrashPreview: View {
    let note: NoteModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let deletedAt = note.deletedAt {
                Text("Apagada em \(deletedAt.formatted(date: .long, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
            NotePreviewText(note: note)
                .background(Color(nsColor: note.color.background))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor)))
                .padding([.horizontal, .bottom], 12)
        }
    }
}

/// Read-only editor showing a note's formatted content, reloaded when the note changes.
private struct NotePreviewText: NSViewRepresentable {
    let note: NoteModel

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        let textView = NoteEditorTextView.make()
        textView.isEditable = false
        textView.isSelectable = true
        textView.textContainerInset = NSSize(width: 8, height: 10)
        textView.frame = CGRect(origin: .zero, size: scrollView.contentSize)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard context.coordinator.noteID != note.id,
              let textView = scrollView.documentView as? NoteEditorTextView else { return }
        context.coordinator.noteID = note.id
        textView.load(note.document)
    }

    final class Coordinator {
        var noteID: UUID?
    }
}
