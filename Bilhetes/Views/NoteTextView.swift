import AppKit
import SwiftUI

/// Hosts the `NoteEditorTextView`. The document is loaded when the view is made and again
/// only when `revision` changes (a version from another Mac); local typing is just reported.
struct NoteTextView: NSViewRepresentable {
    let document: NoteDocument
    let revision: Int
    let onChange: (NoteDocument) -> Void
    /// The text's height changed (typing, a new width, a version from another Mac).
    var onContentHeightChange: (CGFloat) -> Void = { _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator(onChange: onChange)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        let textView = NoteEditorTextView.make()
        textView.frame = CGRect(origin: .zero, size: scrollView.contentSize)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.onContentHeightChange = onContentHeightChange
        textView.load(document)
        textView.delegate = context.coordinator
        context.coordinator.loadedRevision = revision
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.onChange = onChange
        (scrollView.documentView as? NoteEditorTextView)?.onContentHeightChange = onContentHeightChange
        guard revision != context.coordinator.loadedRevision,
              let textView = scrollView.documentView as? NoteEditorTextView else { return }
        context.coordinator.loadedRevision = revision
        let selection = textView.selectedRange()
        textView.load(document)
        let length = (textView.string as NSString).length
        textView.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var onChange: (NoteDocument) -> Void
        var loadedRevision = 0

        init(onChange: @escaping (NoteDocument) -> Void) {
            self.onChange = onChange
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NoteEditorTextView else { return }
            onChange(textView.document)
        }
    }
}
