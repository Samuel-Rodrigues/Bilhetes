import AppKit

extension NSAttributedString.Key {
    /// `ParagraphKind` raw value, on every character of a paragraph (newline included).
    nonisolated static let paragraphKind = NSAttributedString.Key("BilhetesParagraphKind")
    /// `RunStyle.attributeValue` of the character: the formatting the user set. Font, color
    /// and underline are drawn from it.
    nonisolated static let runStyle = NSAttributedString.Key("BilhetesRunStyle")
}

extension RunStyle {
    /// Compact text form kept in the `.runStyle` attribute, e.g. "bu|blue|serif".
    nonisolated var attributeValue: String {
        let flags = (bold ? "b" : "") + (italic ? "i" : "") + (underline ? "u" : "")
        return [flags, color?.rawValue ?? "", font?.rawValue ?? "", size?.rawValue ?? ""].joined(separator: "|")
    }

    nonisolated init(attributeValue: String) {
        let parts = attributeValue.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        let flags = parts.first ?? ""
        self.init(
            bold: flags.contains("b"),
            italic: flags.contains("i"),
            underline: flags.contains("u"),
            color: parts.count > 1 ? TextColor(rawValue: parts[1]) : nil,
            font: parts.count > 2 ? TextFont(rawValue: parts[2]) : nil,
            size: parts.count > 3 ? TextSize(rawValue: parts[3]) : nil
        )
    }
}

extension TextColor {
    /// Readable on the pastel note backgrounds.
    nonisolated var color: NSColor {
        switch self {
        case .red: NSColor(srgbRed: 0.84, green: 0.16, blue: 0.16, alpha: 1)
        case .orange: NSColor(srgbRed: 0.85, green: 0.42, blue: 0.0, alpha: 1)
        case .green: NSColor(srgbRed: 0.13, green: 0.55, blue: 0.22, alpha: 1)
        case .blue: NSColor(srgbRed: 0.0, green: 0.42, blue: 0.86, alpha: 1)
        case .purple: NSColor(srgbRed: 0.52, green: 0.24, blue: 0.78, alpha: 1)
        case .gray: NSColor(srgbRed: 0.45, green: 0.45, blue: 0.47, alpha: 1)
        }
    }
}

/// Fonts, attributes and marker drawing for note text. The formatting kept is the run style
/// (bold, italic, underline, color, font) and the paragraph kind; everything else is
/// rebuilt from these.
///
/// The first paragraph, when it is plain text, shows as the note's title (larger and bold,
/// as in Notes). That is only how it looks: the document stores it like any paragraph. In
/// the title, "bold" set by the user is drawn heavier than the title's own weight, so the
/// two stay apart (see `traits(of:)`).
nonisolated enum TextStyle {
    static let fontSize: CGFloat = 14
    static let titleFontSize: CGFloat = 19
    /// Room on the left of list items for the bullet or checkbox.
    static let listIndent: CGFloat = 22

    static var baseFont: NSFont { .systemFont(ofSize: fontSize) }

    static func font(bold: Bool, italic: Bool, title: Bool = false, family: TextFont? = nil, size textSize: TextSize? = nil) -> NSFont {
        let size = ((title ? titleFontSize : fontSize) * (textSize?.scale ?? 1)).rounded()
        let weight: NSFont.Weight = title ? (bold ? .heavy : .bold) : (bold ? .bold : .regular)
        let system = NSFont.systemFont(ofSize: size, weight: weight)
        var font: NSFont
        switch family {
        case nil:
            font = system
        case .serif, .rounded, .mono:
            let design: NSFontDescriptor.SystemDesign = family == .serif ? .serif : (family == .rounded ? .rounded : .monospaced)
            font = system.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: size) } ?? system
        case .handwriting:
            // The Stickies font; it has no italic.
            font = NSFont(name: bold || title ? "Noteworthy-Bold" : "Noteworthy-Light", size: size) ?? system
        }
        guard italic else { return font }
        let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.italic))
        return NSFont(descriptor: descriptor, size: size) ?? font
    }

    /// Fonts of the title have exactly the title size (large fonts pasted from elsewhere do
    /// not count: their bold is read from the bold trait).
    static func isTitleFont(_ font: NSFont?) -> Bool {
        abs((font?.pointSize ?? 0) - titleFontSize) < 0.01
    }

    /// Bold and italic as the user set them. In the title every font has the bold trait, so
    /// there "bold" means heavier than the title's own weight.
    static func traits(of font: NSFont?) -> (bold: Bool, italic: Bool) {
        guard let font else { return (false, false) }
        let traits = font.fontDescriptor.symbolicTraits
        guard isTitleFont(font) else { return (traits.contains(.bold), traits.contains(.italic)) }
        let weight = (font.fontDescriptor.object(forKey: .traits) as? [NSFontDescriptor.TraitKey: Any])?[.weight] as? CGFloat ?? 0
        return (weight > 0.48, traits.contains(.italic))
    }

    static func paragraphStyle(for kind: ParagraphKind, title: Bool = false) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacing = title ? 6 : 2
        if kind.isList {
            style.firstLineHeadIndent = listIndent
            style.headIndent = listIndent
        }
        return style
    }

    static func attributes(kind: ParagraphKind, bold: Bool, italic: Bool, title: Bool = false) -> [NSAttributedString.Key: Any] {
        attributes(kind: kind, style: RunStyle(bold: bold, italic: italic), title: title)
    }

    /// `title`: the first paragraph, shown as the note's title (only for plain text).
    static func attributes(kind: ParagraphKind, style: RunStyle, title: Bool = false) -> [NSAttributedString.Key: Any] {
        let title = title && kind == .text
        let textColor: NSColor = kind == .done ? .secondaryLabelColor : (style.color?.color ?? .labelColor)
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font(bold: style.bold, italic: style.italic, title: title, family: style.font, size: style.size),
            .paragraphStyle: paragraphStyle(for: kind, title: title),
            .foregroundColor: textColor,
            .paragraphKind: kind.rawValue,
            .runStyle: style.attributeValue,
        ]
        if style.underline {
            attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        if kind == .done {
            attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            attributes[.strikethroughColor] = NSColor.secondaryLabelColor
        }
        return attributes
    }

    /// The formatting the user set, from the `.runStyle` attribute (or, for text without it,
    /// such as text from outside, bold and italic read from its font).
    static func style(from attributes: [NSAttributedString.Key: Any]) -> RunStyle {
        if let value = attributes[.runStyle] as? String {
            return RunStyle(attributeValue: value)
        }
        let (bold, italic) = traits(of: attributes[.font] as? NSFont)
        return RunStyle(bold: bold, italic: italic)
    }

    static func style(in text: NSAttributedString, at index: Int) -> RunStyle {
        guard index >= 0, index < text.length else { return RunStyle() }
        return style(from: text.attributes(at: index, effectiveRange: nil))
    }

    /// Changes the formatting of every run in `range` with `change`, and redraws it.
    static func restyle(_ text: NSMutableAttributedString, range: NSRange, change: (inout RunStyle) -> Void) {
        guard range.length > 0 else { return }
        let titleEnd = firstParagraphEnd(in: text.string as NSString)
        text.enumerateAttributes(in: range) { attributes, runRange, _ in
            var style = style(from: attributes)
            change(&style)
            let kind = (attributes[.paragraphKind] as? String).flatMap(ParagraphKind.init(rawValue:)) ?? .text
            text.setAttributes(Self.attributes(kind: kind, style: style, title: runRange.location < titleEnd), range: runRange)
        }
        for span in paragraphs(in: text.string as NSString)
        where span.full.location <= NSMaxRange(range) && NSMaxRange(span.full) >= range.location {
            addLinks(in: text, range: span.content)
        }
    }

    /// Location right after the first paragraph's newline (the title's characters are before).
    static func firstParagraphEnd(in string: NSString) -> Int {
        let newline = string.range(of: "\n")
        return newline.location == NSNotFound ? string.length : NSMaxRange(newline)
    }

    static func kind(in text: NSAttributedString, at index: Int) -> ParagraphKind {
        guard index >= 0, index < text.length,
              let raw = text.attribute(.paragraphKind, at: index, effectiveRange: nil) as? String else { return .text }
        return ParagraphKind(rawValue: raw) ?? .text
    }

    /// Rebuilds the attributes of the paragraph in `range` for `kind`, keeping only each run's
    /// style (the paragraph at the start of the text is the title).
    static func apply(kind: ParagraphKind, to text: NSMutableAttributedString, range: NSRange) {
        guard range.length > 0 else { return }
        let title = range.location == 0
        text.enumerateAttributes(in: range) { attributes, runRange, _ in
            text.setAttributes(Self.attributes(kind: kind, style: style(from: attributes), title: title), range: runRange)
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
    /// the character in `kindIndex`), dropping fonts, colors and anything else from outside;
    /// then marks the links in those paragraphs again.
    static func normalize(_ text: NSMutableAttributedString, around range: NSRange) {
        for span in paragraphs(in: text.string as NSString) {
            guard span.full.location <= NSMaxRange(range), NSMaxRange(span.full) >= range.location,
                  let index = span.kindIndex else { continue }
            apply(kind: kind(in: text, at: index), to: text, range: span.full)
            addLinks(in: text, range: span.content)
        }
    }

    // MARK: Links

    /// Finds web addresses and e-mails. Only how the text looks: links are not kept in the
    /// document, they are found again whenever the text is shown or edited.
    private static let linkDetector = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue
    )

    /// Marks the links found in `range` with `.link` (the text view draws and opens them).
    static func addLinks(in text: NSMutableAttributedString, range: NSRange) {
        guard range.length > 0, let detector = linkDetector else { return }
        text.removeAttribute(.link, range: range)
        detector.enumerateMatches(in: text.string, options: [], range: range) { match, _, _ in
            guard let match, let url = match.url else { return }
            text.addAttribute(.link, value: url, range: match.range)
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
