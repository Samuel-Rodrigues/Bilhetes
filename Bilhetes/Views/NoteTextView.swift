import AppKit
import SwiftUI

/// Hosts the `NoteEditorTextView`. The document is loaded once when the view is made;
/// after that the editor owns it and reports every change.
struct NoteTextView: NSViewRepresentable {
    let initialDocument: NoteDocument
    let onChange: (NoteDocument) -> Void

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
        textView.load(initialDocument)
        textView.delegate = context.coordinator
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.onChange = onChange
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var onChange: (NoteDocument) -> Void

        init(onChange: @escaping (NoteDocument) -> Void) {
            self.onChange = onChange
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NoteEditorTextView else { return }
            onChange(textView.document)
        }
    }
}
