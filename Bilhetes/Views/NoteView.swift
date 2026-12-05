import SwiftUI

/// Content of a note window: a header strip (drag area for now; controls come in stage 2)
/// and the text.
struct NoteView: View {
    static let headerHeight: CGFloat = 28

    let note: NoteModel
    let onTextChange: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            WindowDragArea()
                .frame(height: Self.headerHeight)
            NoteTextView(initialText: note.text, onChange: onTextChange)
        }
        .background(Color(nsColor: note.color.background))
        .ignoresSafeArea()
    }
}
