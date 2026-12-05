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

/// A piece of text with the same formatting.
nonisolated struct TextRun: Codable, Equatable, Sendable {
    var text: String
    var isBold: Bool
    var isItalic: Bool

    init(_ text: String, bold: Bool = false, italic: Bool = false) {
        self.text = text
        isBold = bold
        isItalic = italic
    }

    private enum CodingKeys: String, CodingKey { case text, bold, italic }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        isBold = try container.decodeIfPresent(Bool.self, forKey: .bold) ?? false
        isItalic = try container.decodeIfPresent(Bool.self, forKey: .italic) ?? false
    }

    /// Omits `false` flags to keep `notes.json` small and readable.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .text)
        if isBold { try container.encode(true, forKey: .bold) }
        if isItalic { try container.encode(true, forKey: .italic) }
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
