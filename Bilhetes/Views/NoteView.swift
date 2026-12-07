import SwiftUI

/// What the note's controls ask the window controller to do.
struct NoteActions {
    var documentChanged: (NoteDocument) -> Void
    var togglePin: () -> Void
    var setColor: (NoteColor) -> Void
    var newNote: () -> Void
    var collapse: () -> Void
    var delete: () -> Void
}

/// Content of a note window: the header strip (drag area and controls) and the text.
struct NoteView: View {
    static let headerHeight: CGFloat = 28

    let note: NoteModel
    let actions: NoteActions

    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 0) {
            NoteHeaderView(note: note, actions: actions, isHovering: isHovering)
                .frame(height: Self.headerHeight)
            NoteTextView(document: note.document, revision: note.remoteRevision, onChange: actions.documentChanged)
        }
        .background(Color(nsColor: note.color.background))
        .ignoresSafeArea()
        .onHover { isHovering = $0 }
    }
}
