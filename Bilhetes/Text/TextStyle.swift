import AppKit

extension NSAttributedString.Key {
    /// `ParagraphKind` raw value, on every character of a paragraph (newline included).
    nonisolated static let paragraphKind = NSAttributedString.Key("BilhetesParagraphKind")
}

/// Fonts, attributes and marker drawing for note text. The only formatting kept is
/// bold, italic and the paragraph kind; everything else is rebuilt from these.
nonisolated enum TextStyle {
    static let fontSize: CGFloat = 14
    /// Room on the left of list items for the bullet or checkbox.
    static let listIndent: CGFloat = 22

    static var baseFont: NSFont { .systemFont(ofSize: fontSize) }

    static func font(bold: Bool, italic: Bool) -> NSFont {
        var traits: NSFontDescriptor.SymbolicTraits = []
        if bold { traits.insert(.bold) }
        if italic { traits.insert(.italic) }
        let base = baseFont
        guard !traits.isEmpty else { return base }
        return NSFont(descriptor: base.fontDescriptor.withSymbolicTraits(traits), size: fontSize) ?? base
    }

    static func traits(of font: NSFont?) -> (bold: Bool, italic: Bool) {
        guard let traits = font?.fontDescriptor.symbolicTraits else { return (false, false) }
        return (traits.contains(.bold), traits.contains(.italic))
    }

    static func paragraphStyle(for kind: ParagraphKind) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacing = 2
        if kind.isList {
            style.firstLineHeadIndent = listIndent
            style.headIndent = listIndent
        }
        return style
    }

    static func attributes(kind: ParagraphKind, bold: Bool, italic: Bool) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font(bold: bold, italic: italic),
            .paragraphStyle: paragraphStyle(for: kind),
            .foregroundColor: kind == .done ? NSColor.secondaryLabelColor : NSColor.labelColor,
            .paragraphKind: kind.rawValue,
        ]
        if kind == .done {
            attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            attributes[.strikethroughColor] = NSColor.secondaryLabelColor
        }
        return attributes
    }

    static func kind(in text: NSAttributedString, at index: Int) -> ParagraphKind {
        guard index >= 0, index < text.length,
              let raw = text.attribute(.paragraphKind, at: index, effectiveRange: nil) as? String else { return .text }
        return ParagraphKind(rawValue: raw) ?? .text
    }

    /// Rebuilds the attributes of `range` for `kind`, keeping only bold and italic.
    static func apply(kind: ParagraphKind, to text: NSMutableAttributedString, range: NSRange) {
        guard range.length > 0 else { return }
        text.enumerateAttribute(.font, in: range) { value, runRange, _ in
            let (bold, italic) = traits(of: value as? NSFont)
            text.setAttributes(attributes(kind: kind, bold: bold, italic: italic), range: runRange)
        }
    }

    // MARK: Paragraphs

    /// A paragraph in the text: `content` without the newline, `full` with it.
    struct ParagraphSpan: Equatable {
        var content: NSRange
        var full: NSRange
        var isLast: Bool

        /// Index of the character that carries the paragraph kind (the newline, or the
        /// last character of the final paragraph); `nil` for an empty final paragraph.
        var kindIndex: Int? { full.length > 0 ? NSMaxRange(full) - 1 : nil }
    }

    /// Paragraphs split on "\n" only (pasted text is cleaned to "\n" line breaks).
    /// Text ending in "\n" has an empty final paragraph.
    static func paragraphs(in string: NSString) -> [ParagraphSpan] {
        var spans: [ParagraphSpan] = []
        var location = 0
        let length = string.length
        while true {
            let search = NSRange(location: location, length: length - location)
            let newline = string.range(of: "\n", options: .literal, range: search)
            if newline.location == NSNotFound {
                let content = NSRange(location: location, length: length - location)
                spans.append(ParagraphSpan(content: content, full: content, isLast: true))
                return spans
            }
            let content = NSRange(location: location, length: newline.location - location)
            spans.append(ParagraphSpan(
                content: content,
                full: NSRange(location: location, length: content.length + 1),
                isLast: false
            ))
            location = newline.location + 1
        }
    }

    /// Gives every paragraph touching `range` uniform attributes for its kind (read from
    /// the character in `kindIndex`), dropping fonts, colors and anything else from outside.
    static func normalize(_ text: NSMutableAttributedString, around range: NSRange) {
        for span in paragraphs(in: text.string as NSString) {
            guard span.full.location <= NSMaxRange(range), NSMaxRange(span.full) >= range.location,
                  let index = span.kindIndex else { continue }
            apply(kind: kind(in: text, at: index), to: text, range: span.full)
        }
    }

    /// Text from the pasteboard turned into note text of `kind`: "\n" line breaks, no
    /// attachments, only bold and italic kept.
    static func sanitizedPaste(_ source: NSAttributedString, kind: ParagraphKind) -> NSAttributedString {
        let result = NSMutableAttributedString()
        source.enumerateAttribute(.font, in: NSRange(location: 0, length: source.length)) { value, range, _ in
            var piece = (source.string as NSString).substring(with: range)
            for separator in ["\r\n", "\r", "\u{2028}", "\u{2029}", "\u{000B}", "\u{000C}"] {
                piece = piece.replacingOccurrences(of: separator, with: "\n")
            }
            piece = piece.replacingOccurrences(of: "\u{FFFC}", with: "") // attachments
            guard !piece.isEmpty else { return }
            let (bold, italic) = traits(of: value as? NSFont)
            result.append(NSAttributedString(string: piece, attributes: attributes(kind: kind, bold: bold, italic: italic)))
        }
        return result
    }

    // MARK: Markers

    /// Draws the bullet or checkbox of a list item whose first line is `lineRect`
    /// (view coordinates, flipped).
    static func drawMarker(_ kind: ParagraphKind, lineRect: CGRect, lineHeight: CGFloat) {
        let centerY = lineRect.minY + lineHeight / 2
        switch kind {
        case .text:
            return
        case .bullet:
            let size: CGFloat = 5
            let dot = CGRect(x: lineRect.minX + 9, y: centerY - size / 2, width: size, height: size)
            NSColor.labelColor.setFill()
            NSBezierPath(ovalIn: dot).fill()
        case .todo, .done:
            let box = checkboxRect(lineRect: lineRect, lineHeight: lineHeight)
            let path = NSBezierPath(roundedRect: box, xRadius: 3.5, yRadius: 3.5)
            if kind == .done {
                NSColor.controlAccentColor.setFill()
                path.fill()
                let check = NSBezierPath()
                check.move(to: CGPoint(x: box.minX + 3.2, y: box.midY + 0.2))
                check.line(to: CGPoint(x: box.minX + 5.6, y: box.maxY - 3.4))
                check.line(to: CGPoint(x: box.maxX - 3, y: box.minY + 3.4))
                check.lineWidth = 1.8
                check.lineCapStyle = .round
                check.lineJoinStyle = .round
                NSColor.white.setStroke()
                check.stroke()
            } else {
                path.lineWidth = 1.2
                NSColor.secondaryLabelColor.setStroke()
                path.stroke()
            }
        }
    }

    static func checkboxRect(lineRect: CGRect, lineHeight: CGFloat) -> CGRect {
        let size: CGFloat = 13
        return CGRect(x: lineRect.minX + 4, y: lineRect.minY + (lineHeight - size) / 2, width: size, height: size)
            .insetBy(dx: 0.5, dy: 0.5)
    }
}
