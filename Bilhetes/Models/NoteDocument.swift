import Foundation

/// How a paragraph is shown: plain text, a bulleted item, or a checklist item.
nonisolated enum ParagraphKind: String, Codable, Sendable, CaseIterable {
    case text
    case bullet
    case todo
    case done

    var isList: Bool { self != .text }
    var isChecklist: Bool { self == .todo || self == .done }

    /// Kind of the item that follows this one after Return: a new checklist item starts unchecked.
    var continued: ParagraphKind { self == .done ? .todo : self }
}

/// Text color picked by the user; `nil` in a run is the automatic color (black).
nonisolated enum TextColor: String, Codable, CaseIterable, Sendable {
    case red, orange, green, blue, purple, gray

    var title: String {
        switch self {
        case .red: "Vermelho"
        case .orange: "Laranja"
        case .green: "Verde"
        case .blue: "Azul"
        case .purple: "Roxo"
        case .gray: "Cinza"
        }
    }
}

/// Typeface picked by the user; `nil` in a run is the system font (SF Pro).
nonisolated enum TextFont: String, Codable, CaseIterable, Sendable {
    case serif, rounded, mono, handwriting

    var title: String {
        switch self {
        case .serif: "Serifada"
        case .rounded: "Arredondada"
        case .mono: "Monoespaçada"
        case .handwriting: "Manuscrita"
        }
    }
}

/// Text size picked by the user, relative to the note's text (or title); `nil` is normal.
nonisolated enum TextSize: String, Codable, CaseIterable, Sendable {
    case small, large, huge

    var title: String {
        switch self {
        case .small: "Pequeno"
        case .large: "Grande"
        case .huge: "Enorme"
        }
    }

    /// Sizes from smallest to largest, `nil` (normal) in its place.
    static let steps: [TextSize?] = [.small, nil, .large, .huge]

    var scale: Double {
        switch self {
        case .small: 0.85
        case .large: 1.3
        case .huge: 1.7
        }
    }
}

/// Formatting of a run of text (bold, italic, underline, color, font, size).
nonisolated struct RunStyle: Equatable, Sendable {
    var bold = false
    var italic = false
    var underline = false
    var color: TextColor?
    var font: TextFont?
    var size: TextSize?
}

/// A piece of text with the same formatting.
nonisolated struct TextRun: Codable, Equatable, Sendable {
    var text: String
    var isBold: Bool
    var isItalic: Bool
    var isUnderlined: Bool
    var color: TextColor?
    var font: TextFont?
    var size: TextSize?

    init(
        _ text: String,
        bold: Bool = false,
        italic: Bool = false,
        underline: Bool = false,
        color: TextColor? = nil,
        font: TextFont? = nil,
        size: TextSize? = nil
    ) {
        self.text = text
        isBold = bold
        isItalic = italic
        isUnderlined = underline
        self.color = color
        self.font = font
        self.size = size
    }

    init(_ text: String, style: RunStyle) {
        self.init(
            text,
            bold: style.bold,
            italic: style.italic,
            underline: style.underline,
            color: style.color,
            font: style.font,
            size: style.size
        )
    }

    var style: RunStyle {
        RunStyle(bold: isBold, italic: isItalic, underline: isUnderlined, color: color, font: font, size: size)
    }

    private enum CodingKeys: String, CodingKey { case text, bold, italic, underline, color, font, size }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        isBold = try container.decodeIfPresent(Bool.self, forKey: .bold) ?? false
        isItalic = try container.decodeIfPresent(Bool.self, forKey: .italic) ?? false
        isUnderlined = try container.decodeIfPresent(Bool.self, forKey: .underline) ?? false
        // A color or font this version does not know reads as the default.
        color = (try? container.decodeIfPresent(TextColor.self, forKey: .color)) ?? nil
        font = (try? container.decodeIfPresent(TextFont.self, forKey: .font)) ?? nil
        size = (try? container.decodeIfPresent(TextSize.self, forKey: .size)) ?? nil
    }

    /// Omits defaults to keep `notes.json` small and readable.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .text)
        if isBold { try container.encode(true, forKey: .bold) }
        if isItalic { try container.encode(true, forKey: .italic) }
        if isUnderlined { try container.encode(true, forKey: .underline) }
        try container.encodeIfPresent(color, forKey: .color)
        try container.encodeIfPresent(font, forKey: .font)
        try container.encodeIfPresent(size, forKey: .size)
    }
}

nonisolated struct NoteParagraph: Codable, Equatable, Sendable {
    var kind: ParagraphKind
    var runs: [TextRun]

    init(_ kind: ParagraphKind = .text, runs: [TextRun] = []) {
        self.kind = kind
        self.runs = runs.filter { !$0.text.isEmpty }
    }

    init(_ kind: ParagraphKind = .text, text: String) {
        self.init(kind, runs: [TextRun(text)])
    }

    var text: String { runs.map(\.text).joined() }

    private enum CodingKeys: String, CodingKey { case kind, runs }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = (try? container.decodeIfPresent(ParagraphKind.self, forKey: .kind)) ?? .text
        let runs = try container.decodeIfPresent([TextRun].self, forKey: .runs) ?? []
        self.init(kind, runs: runs)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if kind != .text { try container.encode(kind, forKey: .kind) }
        if !runs.isEmpty { try container.encode(runs, forKey: .runs) }
    }
}

/// Formatted content of a note: a list of paragraphs (always at least one).
nonisolated struct NoteDocument: Codable, Equatable, Sendable {
    private(set) var paragraphs: [NoteParagraph]

    init(paragraphs: [NoteParagraph]) {
        self.paragraphs = paragraphs.isEmpty ? [NoteParagraph()] : paragraphs
    }

    init(plainText: String) {
        self.init(paragraphs: plainText.components(separatedBy: "\n").map { NoteParagraph(text: $0) })
    }

    /// Paragraph texts joined by newlines, without list markers.
    var plainText: String {
        paragraphs.map(\.text).joined(separator: "\n")
    }

    /// Kind of the last paragraph when it is empty (it has no character to carry it in the editor).
    var trailingKind: ParagraphKind {
        guard let last = paragraphs.last, last.text.isEmpty else { return .text }
        return last.kind
    }

    private enum CodingKeys: String, CodingKey { case paragraphs }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(paragraphs: try container.decodeIfPresent([NoteParagraph].self, forKey: .paragraphs) ?? [])
    }
}
