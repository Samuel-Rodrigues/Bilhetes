import SwiftUI

/// What the note's controls ask the window controller to do.
struct NoteActions {
    var documentChanged: (NoteDocument) -> Void
    var setColor: (NoteColor) -> Void
    var newNote: () -> Void
    var collapse: () -> Void
    var delete: () -> Void
    /// Dragging the card's top strip moves the whole group.
    var groupDrag = GroupDragActions()
    /// The text's height changed: the card is resized to fit it.
    var contentHeightChanged: (CGFloat) -> Void = { _ in }
    /// Every group (for the card's group menu).
    var groups: () -> [String] = { [] }
    /// The group this Mac shows (`nil` = Todos): the card hides its group name when it repeats it.
    var visibleGroup: () -> String? = { nil }
    /// Moves the note to a group (`nil`: none).
    var moveToGroup: (String?) -> Void = { _ in }
    /// Asks a new group's name and moves the note there.
    var moveToNewGroup: () -> Void = {}
    /// The "Aa" panel: the formatting where the text is selected, and applying a change
    /// (returns `true` when the panel should close).
    var formatState: () -> FormatState = { FormatState() }
    var format: (FormatCommand) -> Bool = { _ in false }
}

/// Content of a note window: the header strip (drag area and controls) and the text.
struct NoteView: View {
    static let headerHeight: CGFloat = 32

    let note: NoteModel
    let actions: NoteActions

    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 0) {
            NoteHeaderView(note: note, actions: actions, isHovering: isHovering)
                .frame(height: Self.headerHeight)
            NoteTextView(
                document: note.document,
                revision: note.remoteRevision,
                onChange: actions.documentChanged,
                onContentHeightChange: actions.contentHeightChanged
            )
        }
        .background(Color(nsColor: note.color.background))
        .ignoresSafeArea()
        .onHover { isHovering = $0 }
    }
}
