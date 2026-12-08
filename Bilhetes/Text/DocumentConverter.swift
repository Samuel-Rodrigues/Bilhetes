import AppKit

/// `NoteDocument` ⇄ the attributed text inside the editor.
nonisolated enum DocumentConverter {
    static func attributedString(from document: NoteDocument) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let paragraphs = document.paragraphs
        for (index, paragraph) in paragraphs.enumerated() {
            let title = index == 0
            for run in paragraph.runs {
                let attributes = TextStyle.attributes(kind: paragraph.kind, bold: run.isBold, italic: run.isItalic, title: title)
                result.append(NSAttributedString(string: run.text, attributes: attributes))
            }
            if index < paragraphs.count - 1 {
                let attributes = TextStyle.attributes(kind: paragraph.kind, bold: false, italic: false, title: title)
                result.append(NSAttributedString(string: "\n", attributes: attributes))
            }
        }
        TextStyle.addLinks(in: result, range: NSRange(location: 0, length: result.length))
        return result
    }

    /// `trailingKind` is the kind of an empty final paragraph, which has no character of its own.
    static func document(from text: NSAttributedString, trailingKind: ParagraphKind) -> NoteDocument {
        let paragraphs = TextStyle.paragraphs(in: text.string as NSString).map { span in
            let kind = span.kindIndex.map { TextStyle.kind(in: text, at: $0) } ?? trailingKind
            return NoteParagraph(kind, runs: runs(in: text, range: span.content))
        }
        return NoteDocument(paragraphs: paragraphs)
    }

    private static func runs(in text: NSAttributedString, range: NSRange) -> [TextRun] {
        var runs: [TextRun] = []
        guard range.length > 0 else { return runs }
        let string = text.string as NSString
        text.enumerateAttribute(.font, in: range) { value, runRange, _ in
            let (bold, italic) = TextStyle.traits(of: value as? NSFont)
            let piece = string.substring(with: runRange)
            if let last = runs.last, last.isBold == bold, last.isItalic == italic {
                runs[runs.count - 1].text += piece
            } else {
                runs.append(TextRun(piece, bold: bold, italic: italic))
            }
        }
        return runs
    }
}

/// Rules for list commands, kept free of the text view so they can be tested.
nonisolated enum ListEditing {
    /// ⇧⌘7 / ⇧⌘L on the selected paragraphs: if all of them already are that kind of list,
    /// they become text; otherwise they all become that list (checked items stay checked).
    static func toggled(_ kinds: [ParagraphKind], to target: ParagraphKind) -> [ParagraphKind] {
        let belongs: (ParagraphKind) -> Bool = target.isChecklist ? { $0.isChecklist } : { $0 == target }
        if !kinds.isEmpty, kinds.allSatisfy(belongs) {
            return kinds.map { _ in .text }
        }
        return kinds.map { belongs($0) ? $0 : target }
    }

    /// ⇧⌘U: checks the checklist items, or unchecks them if all are checked. Other kinds stay.
    static func toggledChecked(_ kinds: [ParagraphKind]) -> [ParagraphKind] {
        let items = kinds.filter(\.isChecklist)
        let newKind: ParagraphKind = items.allSatisfy { $0 == .done } ? .todo : .done
        return kinds.map { $0.isChecklist ? newKind : $0 }
    }
}
