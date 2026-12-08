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
        let placeholder = placeholderRect == nil ? 0 : lineHeight
        return ceil(layoutManager.usedRect(for: textContainer).height + placeholder + 2 * textContainerInset.height)
    }

    // MARK: Placeholder

    static let placeholderText = "Escreva algo…"

    /// Where "Escreva algo…" goes: on the line below the title while the note has only a
    /// title (one line, no Return yet), so a short note looks like a page, not a label.
    /// Not in read-only previews (Trash).
    var placeholderRect: CGRect? {
        guard isEditable, let layoutManager, let textContainer else { return nil }
        let text = string
        guard !text.contains("\n"), !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        layoutManager.ensureLayout(for: textContainer)
        let used = layoutManager.usedRect(for: textContainer)
        let origin = textContainerOrigin
        let x = origin.x + textContainer.lineFragmentPadding
        return CGRect(x: x, y: origin.y + used.maxY, width: max(0, bounds.width - x - origin.x), height: lineHeight)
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
        let style = TextStyle.style(from: typingAttributes)
        // In an empty note the trailing paragraph is the first one: the title.
        let title = (string as NSString).length == 0
        typingAttributes = TextStyle.attributes(kind: trailingKind, style: style, title: title)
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
        // The placeholder appears and goes as the title line gains or loses a Return.
        needsDisplay = true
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

    @objc func toggleUnderline(_ sender: Any?) {
        toggleFlag(\.underline)
    }

    /// Menu items and the format popover pass a `TextColor` raw value (none: automatic).
    @objc func chooseTextColor(_ sender: Any?) {
        let color = ((sender as? NSMenuItem)?.representedObject as? String).flatMap(TextColor.init(rawValue:))
        apply(color: color)
    }

    /// Menu items and the format popover pass a `TextFont` raw value (none: system).
    @objc func chooseTextFont(_ sender: Any?) {
        let font = ((sender as? NSMenuItem)?.representedObject as? String).flatMap(TextFont.init(rawValue:))
        apply(font: font)
    }

    func apply(color: TextColor?) {
        changeStyle { $0.color = color }
    }

    func apply(font: TextFont?) {
        changeStyle { $0.font = font }
    }

    func apply(size: TextSize?) {
        changeStyle { $0.size = size }
    }

    /// Menu items pass a `TextSize` raw value (none: normal).
    @objc func chooseTextSize(_ sender: Any?) {
        apply(size: ((sender as? NSMenuItem)?.representedObject as? String).flatMap(TextSize.init(rawValue:)))
    }

    /// ⌘+ / ⌘−: one size up or down from the selection's size.
    @objc func makeTextBigger(_ sender: Any?) {
        stepSize(by: 1)
    }

    @objc func makeTextSmaller(_ sender: Any?) {
        stepSize(by: -1)
    }

    private func stepSize(by step: Int) {
        let steps = TextSize.steps
        let current = steps.firstIndex { $0 == currentStyle.size } ?? 1
        apply(size: steps[min(max(current + step, 0), steps.count - 1)])
    }

    /// Paragraph kind where the text is selected.
    var currentKind: ParagraphKind {
        selectedSpans().first.map(kind(of:)) ?? trailingKind
    }

    /// The formatting where the text is selected (or what will be typed next).
    var currentStyle: RunStyle {
        let selection = selectedRange()
        if selection.length > 0, let textStorage {
            return TextStyle.style(in: textStorage, at: selection.location)
        }
        return TextStyle.style(from: typingAttributes)
    }

    private func toggleTrait(bold isBoldTrait: Bool) {
        toggleFlag(isBoldTrait ? \.bold : \.italic)
    }

    /// Bold, italic or underline: on for the whole selection unless all of it already has it.
    private func toggleFlag(_ flag: WritableKeyPath<RunStyle, Bool>) {
        guard let textStorage else { return }
        let range = selectedRange()
        var allHave = range.length > 0
        if range.length > 0 {
            textStorage.enumerateAttributes(in: range) { attributes, _, stop in
                if !TextStyle.style(from: attributes)[keyPath: flag] {
                    allHave = false
                    stop.pointee = true
                }
            }
        } else {
            allHave = TextStyle.style(from: typingAttributes)[keyPath: flag]
        }
        changeStyle { $0[keyPath: flag] = !allHave }
    }

    /// Changes the formatting of the selection as one undoable step; with nothing selected,
    /// of what is typed next.
    private func changeStyle(_ change: (inout RunStyle) -> Void) {
        guard let textStorage else { return }
        let range = selectedRange()
        guard range.length > 0 else {
            var style = TextStyle.style(from: typingAttributes)
            change(&style)
            let kind = (typingAttributes[.paragraphKind] as? String).flatMap(ParagraphKind.init(rawValue:)) ?? .text
            let title = range.location < TextStyle.firstParagraphEnd(in: string as NSString)
                || (string as NSString).length == 0
            typingAttributes = TextStyle.attributes(kind: kind, style: style, title: title)
            return
        }
        guard shouldChangeText(in: range, replacementString: nil) else { return }
        textStorage.beginEditing()
        TextStyle.restyle(textStorage, range: range, change: change)
        textStorage.endEditing()
        didChangeText()
    }

    override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleBold(_:)):
            menuItem.state = currentStyle.bold ? .on : .off
            return true
        case #selector(toggleItalic(_:)):
            menuItem.state = currentStyle.italic ? .on : .off
            return true
        case #selector(toggleUnderline(_:)):
            menuItem.state = currentStyle.underline ? .on : .off
            return true
        case #selector(chooseTextColor(_:)):
            menuItem.state = (menuItem.representedObject as? String) == currentStyle.color?.rawValue ? .on : .off
            return true
        case #selector(chooseTextFont(_:)):
            menuItem.state = (menuItem.representedObject as? String) == currentStyle.font?.rawValue ? .on : .off
            return true
        case #selector(chooseTextSize(_:)):
            menuItem.state = (menuItem.representedObject as? String) == currentStyle.size?.rawValue ? .on : .off
            return true
        case #selector(makeTextBigger(_:)):
            return currentStyle.size != TextSize.steps.last ?? nil
        case #selector(makeTextSmaller(_:)):
            return currentStyle.size != TextSize.steps.first ?? nil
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
        if let rect = placeholderRect, rect.intersects(dirtyRect) {
            NSAttributedString(string: Self.placeholderText, attributes: [
                .font: TextStyle.baseFont,
                .foregroundColor: NSColor.placeholderTextColor,
            ]).draw(in: rect)
        }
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
