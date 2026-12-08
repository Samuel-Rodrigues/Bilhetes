import AppKit
import Carbon.HIToolbox

/// Note editor: TextKit 1 text view that draws bullets and checkboxes in the left
/// margin of list paragraphs and implements the list and formatting commands.
///
/// Paragraph kinds live in the `.paragraphKind` attribute (see `TextStyle`). The empty
/// final paragraph has no character, so its kind is kept in `trailingKind`.
final class NoteEditorTextView: NSTextView {
    /// Kind of the empty final paragraph (meaningful only while that paragraph is empty).
    var trailingKind: ParagraphKind = .text {
        didSet {
            if trailingKind != oldValue { needsDisplay = true }
        }
    }

    /// Kind to give an empty final paragraph left by the edit in progress.
    private var pendingTrailingKind: ParagraphKind?

    static func make() -> NoteEditorTextView {
        let textView = NoteEditorTextView(usingTextLayoutManager: false)
        textView.isRichText = true
        textView.importsGraphics = false
        textView.usesFontPanel = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.allowsDocumentBackgroundColorChange = false
        textView.insertionPointColor = .labelColor
        textView.textContainerInset = NSSize(width: 10, height: 2)
        // Links (found by `TextStyle.addLinks`): link color, underlined, a pointing hand;
        // one click opens them.
        textView.linkTextAttributes = [
            .foregroundColor: NSColor.linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand,
        ]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.typingAttributes = TextStyle.attributes(kind: .text, bold: false, italic: false)
        textView.textStorage?.delegate = textView
        return textView
    }

    // MARK: Content

    /// Height of the text (insets included), reported when it changes: the card follows it.
    var onContentHeightChange: ((CGFloat) -> Void)?
    private var reportedContentHeight: CGFloat = -1

    var contentHeight: CGFloat {
        guard let layoutManager, let textContainer else { return 0 }
        layoutManager.ensureLayout(for: textContainer)
        return ceil(layoutManager.usedRect(for: textContainer).height + 2 * textContainerInset.height)
    }

    func reportContentHeight() {
        let height = contentHeight
        guard abs(height - reportedContentHeight) > 0.5 else { return }
        reportedContentHeight = height
        onContentHeightChange?(height)
    }

    /// A new width rewraps the text, so the height may change too.
    override func setFrameSize(_ newSize: NSSize) {
        let widthChanged = abs(newSize.width - frame.width) > 0.5
        super.setFrameSize(newSize)
        if widthChanged {
            reportContentHeight()
        }
    }

    func load(_ document: NoteDocument) {
        trailingKind = document.trailingKind
        textStorage?.setAttributedString(DocumentConverter.attributedString(from: document))
        undoManager?.removeAllActions(withTarget: textStorage as Any)
        setSelectedRange(NSRange(location: 0, length: 0))
        updateTypingAttributesForTrailingParagraph()
        needsDisplay = true
        reportContentHeight()
    }

    var document: NoteDocument {
        guard let textStorage else { return NoteDocument(plainText: "") }
        return DocumentConverter.document(from: textStorage, trailingKind: trailingKind)
    }

    // MARK: Paragraph helpers

    private var paragraphSpans: [TextStyle.ParagraphSpan] {
        TextStyle.paragraphs(in: string as NSString)
    }

    private func kind(of span: TextStyle.ParagraphSpan) -> ParagraphKind {
        guard let textStorage, let index = span.kindIndex else { return trailingKind }
        return TextStyle.kind(in: textStorage, at: index)
    }

    private func span(containing location: Int) -> TextStyle.ParagraphSpan? {
        paragraphSpans.first { location >= $0.full.location && location <= NSMaxRange($0.content) }
    }

    /// Paragraphs touched by the selection (or holding the insertion point).
    private func selectedSpans() -> [TextStyle.ParagraphSpan] {
        let selection = selectedRange()
        return paragraphSpans.filter { span in
            let lower = span.full.location
            let upper = NSMaxRange(span.content)
            if selection.length == 0 {
                return selection.location >= lower && selection.location <= upper
            }
            return selection.location <= upper && NSMaxRange(selection) > lower
        }
    }

    private var finalParagraphIsEmpty: Bool {
        string.isEmpty || string.hasSuffix("\n")
    }

    /// Sets paragraph kinds as one undoable change. Empty final paragraphs go to `trailingKind`.
    private func setKinds(_ changes: [(span: TextStyle.ParagraphSpan, kind: ParagraphKind)]) {
        guard let textStorage else { return }
        let stored = changes.filter { $0.span.full.length > 0 && kind(of: $0.span) != $0.kind }
        let trailing = changes.first { $0.span.full.length == 0 }?.kind
        guard !stored.isEmpty || (trailing != nil && trailing != trailingKind) else { return }

        if !stored.isEmpty {
            let union = stored.map(\.span.full).reduce(stored[0].span.full) { NSUnionRange($0, $1) }
            guard shouldChangeText(in: union, replacementString: nil) else { return }
            textStorage.beginEditing()
            for change in stored {
                TextStyle.apply(kind: change.kind, to: textStorage, range: change.span.full)
            }
            textStorage.endEditing()
        }
        if let trailing {
            trailingKind = trailing
        }
        didChangeText()
        needsDisplay = true
    }

    private func updateTypingAttributesForTrailingParagraph() {
        let selection = selectedRange()
        guard selection.length == 0, selection.location == (string as NSString).length, finalParagraphIsEmpty else { return }
        let (bold, italic) = TextStyle.traits(of: typingAttributes[.font] as? NSFont)
        // In an empty note the trailing paragraph is the first one: the title.
        let title = (string as NSString).length == 0
        typingAttributes = TextStyle.attributes(kind: trailingKind, bold: bold, italic: italic, title: title)
    }

    // MARK: Editing hooks

    override func shouldChangeText(in affectedCharRange: NSRange, replacementString: String?) -> Bool {
        guard super.shouldChangeText(in: affectedCharRange, replacementString: replacementString) else { return false }
        // An edit that reaches the end may leave an empty final paragraph: it keeps the
        // kind of the paragraph where the edit started.
        if replacementString != nil, NSMaxRange(affectedCharRange) == (string as NSString).length,
           let span = span(containing: affectedCharRange.location) {
            pendingTrailingKind = kind(of: span)
        }
        return true
    }

    override func didChangeText() {
        if let pending = pendingTrailingKind {
            pendingTrailingKind = nil
            if finalParagraphIsEmpty {
                trailingKind = pending
            }
        }
        updateTypingAttributesForTrailingParagraph()
        super.didChangeText()
        reportContentHeight()
    }

    override func setSelectedRanges(
        _ ranges: [NSValue],
        affinity: NSSelectionAffinity,
        stillSelecting stillSelectingFlag: Bool
    ) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        updateTypingAttributesForTrailingParagraph()
    }

    /// Return in a list continues it; Return on an empty item leaves the list.
    override func insertNewline(_ sender: Any?) {
        let selection = selectedRange()
        guard let span = span(containing: selection.location) else {
            super.insertNewline(sender)
            return
        }
        let kind = kind(of: span)
        if kind.isList, selection.length == 0, span.content.length == 0 {
            setKinds([(span, .text)])
            return
        }

        breakUndoCoalescing()
        undoManager?.beginUndoGrouping()
        super.insertNewline(sender)
        // The new line break took its attributes from the character before it, which may
        // belong to the paragraph above: set both halves explicitly.
        let caret = selectedRange().location
        let spans = paragraphSpans
        var changes: [(span: TextStyle.ParagraphSpan, kind: ParagraphKind)] = []
        if let above = spans.first(where: { NSMaxRange($0.full) == caret }) {
            changes.append((above, kind))
        }
        if let below = spans.first(where: { $0.full.location == caret }) {
            changes.append((below, kind.continued))
        }
        setKinds(changes)
        undoManager?.endUndoGrouping()
    }

    /// Backspace at the start of a list item removes the bullet or checkbox first.
    override func deleteBackward(_ sender: Any?) {
        let selection = selectedRange()
        if selection.length == 0, let span = span(containing: selection.location),
           selection.location == span.full.location, kind(of: span).isList {
            setKinds([(span, .text)])
            return
        }
        super.deleteBackward(sender)
    }

    /// Paste and drop: plain text plus bold and italic, in the kind of the paragraph it lands in.
    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        guard let textStorage else { return false }
        let source: NSAttributedString
        if let rich = pboard.readObjects(forClasses: [NSAttributedString.self])?.first as? NSAttributedString {
            source = rich
        } else if let plain = pboard.string(forType: .string) {
            source = NSAttributedString(string: plain)
        } else {
            return false
        }
        let range = rangeForUserTextChange
        guard range.location != NSNotFound else { return false }
        let kind = span(containing: range.location).map(kind(of:))?.continued ?? .text
        let clean = TextStyle.sanitizedPaste(source, kind: kind)
        guard shouldChangeText(in: range, replacementString: clean.string) else { return false }
        textStorage.replaceCharacters(in: range, with: clean)
        didChangeText()
        setSelectedRange(NSRange(location: range.location + clean.length, length: 0))
        return true
    }

    // MARK: Commands

    @objc func toggleBold(_ sender: Any?) {
        toggleTrait(bold: true)
    }

    @objc func toggleItalic(_ sender: Any?) {
        toggleTrait(bold: false)
    }

    @objc func toggleBulletList(_ sender: Any?) {
        toggleList(.bullet)
    }

    @objc func toggleChecklist(_ sender: Any?) {
        toggleList(.todo)
    }

    @objc func toggleChecked(_ sender: Any?) {
        let spans = selectedSpans()
        let kinds = ListEditing.toggledChecked(spans.map(kind(of:)))
        setKinds(Array(zip(spans, kinds)).map { (span: $0.0, kind: $0.1) })
    }

    private func toggleList(_ target: ParagraphKind) {
        let spans = selectedSpans()
        let kinds = ListEditing.toggled(spans.map(kind(of:)), to: target)
        setKinds(Array(zip(spans, kinds)).map { (span: $0.0, kind: $0.1) })
        updateTypingAttributesForTrailingParagraph()
    }

    private func toggleTrait(bold isBoldTrait: Bool) {
        guard let textStorage else { return }
        let range = selectedRange()
        func flipped(_ font: NSFont?, to value: Bool) -> NSFont {
            let (bold, italic) = TextStyle.traits(of: font)
            let title = TextStyle.isTitleFont(font)
            return isBoldTrait
                ? TextStyle.font(bold: value, italic: italic, title: title)
                : TextStyle.font(bold: bold, italic: value, title: title)
        }
        func has(_ font: NSFont?) -> Bool {
            let traits = TextStyle.traits(of: font)
            return isBoldTrait ? traits.bold : traits.italic
        }

        if range.length == 0 {
            let font = typingAttributes[.font] as? NSFont
            typingAttributes[.font] = flipped(font, to: !has(font))
            return
        }

        var allHave = true
        textStorage.enumerateAttribute(.font, in: range) { value, _, stop in
            if !has(value as? NSFont) {
                allHave = false
                stop.pointee = true
            }
        }
        guard shouldChangeText(in: range, replacementString: nil) else { return }
        textStorage.beginEditing()
        textStorage.enumerateAttribute(.font, in: range) { value, runRange, _ in
            textStorage.addAttribute(.font, value: flipped(value as? NSFont, to: !allHave), range: runRange)
        }
        textStorage.endEditing()
        didChangeText()
    }

    override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleBold(_:)), #selector(toggleItalic(_:)):
            let selection = selectedRange()
            let font: NSFont? = if selection.length > 0, let textStorage {
                textStorage.attribute(.font, at: selection.location, effectiveRange: nil) as? NSFont
            } else {
                typingAttributes[.font] as? NSFont
            }
            let traits = TextStyle.traits(of: font)
            let isOn = menuItem.action == #selector(toggleBold(_:)) ? traits.bold : traits.italic
            menuItem.state = isOn ? .on : .off
            return true
        case #selector(toggleBulletList(_:)):
            menuItem.state = selectedSpans().first.map(kind(of:)) == .bullet ? .on : .off
            return true
        case #selector(toggleChecklist(_:)):
            menuItem.state = selectedSpans().first.map(kind(of:))?.isChecklist == true ? .on : .off
            return true
        case #selector(toggleChecked(_:)):
            return selectedSpans().contains { kind(of: $0).isChecklist }
        default:
            return super.validateMenuItem(menuItem)
        }
    }

    /// ⇧⌘7 by physical key, since the character of Shift-7 depends on the keyboard layout.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if modifiers == [.command, .shift], event.keyCode == UInt16(kVK_ANSI_7), window?.firstResponder === self {
            toggleBulletList(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    // MARK: Markers and checkbox clicks

    private var lineHeight: CGFloat {
        layoutManager?.defaultLineHeight(for: TextStyle.baseFont) ?? TextStyle.fontSize * 1.2
    }

    /// First-line rect of each list paragraph (view coordinates), plus the empty final line.
    private func markerLines() -> [(rect: CGRect, kind: ParagraphKind, span: TextStyle.ParagraphSpan)] {
        guard let layoutManager, let textContainer else { return [] }
        layoutManager.ensureLayout(for: textContainer)
        let origin = textContainerOrigin
        var lines: [(rect: CGRect, kind: ParagraphKind, span: TextStyle.ParagraphSpan)] = []
        for span in paragraphSpans {
            let kind = kind(of: span)
            guard kind.isList else { continue }
            let rect: CGRect
            if span.full.length > 0 {
                let glyph = layoutManager.glyphIndexForCharacter(at: span.full.location)
                rect = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            } else if layoutManager.extraLineFragmentTextContainer != nil {
                rect = layoutManager.extraLineFragmentRect
            } else {
                continue
            }
            lines.append((rect.offsetBy(dx: origin.x, dy: origin.y), kind, span))
        }
        return lines
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let height = lineHeight
        for line in markerLines() where line.rect.intersects(dirtyRect) {
            TextStyle.drawMarker(line.kind, lineRect: line.rect, lineHeight: height)
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let height = lineHeight
        let hit = markerLines().first { line in
            line.kind.isChecklist
                && point.x >= line.rect.minX && point.x < line.rect.minX + TextStyle.listIndent
                && point.y >= line.rect.minY && point.y < line.rect.minY + max(height, line.rect.height)
        }
        if let hit {
            setKinds([(hit.span, hit.kind == .done ? .todo : .done)])
            return
        }
        super.mouseDown(with: event)
    }
}

extension NoteEditorTextView: NSTextStorageDelegate {
    /// Keeps every edited paragraph uniform for its kind, whatever was typed, pasted or dropped.
    func textStorage(
        _ textStorage: NSTextStorage,
        didProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        guard editedMask.contains(.editedCharacters) else { return }
        TextStyle.normalize(textStorage, around: editedRange)
    }
}
