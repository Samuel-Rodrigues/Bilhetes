import AppKit
import Foundation
import Testing
@testable import Bilhetes

@Suite struct NoteDocumentTests {
    let sample = NoteDocument(paragraphs: [
        NoteParagraph(.text, runs: [TextRun("Mercado "), TextRun("hoje", bold: true), TextRun(" cedo", italic: true)]),
        NoteParagraph(.bullet, text: "pão"),
        NoteParagraph(.todo, runs: [TextRun("leite", bold: true, italic: true)]),
        NoteParagraph(.done, text: "café"),
        NoteParagraph(.todo),
    ])

    @Test func plainTextJoinsParagraphsWithoutMarkers() {
        #expect(sample.plainText == "Mercado hoje cedo\npão\nleite\ncafé\n")
        #expect(NoteDocument(plainText: "a\n\nb").paragraphs.count == 3)
        #expect(NoteDocument(plainText: "").paragraphs == [NoteParagraph()])
    }

    @Test func trailingKindIsTheKindOfAnEmptyLastParagraph() {
        #expect(sample.trailingKind == .todo)
        #expect(NoteDocument(paragraphs: [NoteParagraph(.todo, text: "x")]).trailingKind == .text)
    }

    @Test func jsonRoundTripsAndOmitsDefaults() throws {
        let data = try JSONEncoder().encode(sample)
        #expect(try JSONDecoder().decode(NoteDocument.self, from: data) == sample)
        let json = String(decoding: data, as: UTF8.self)
        #expect(!json.contains("\"bold\":false"))
        #expect(!json.contains("\"kind\":\"text\""))
    }

    @Test func recordWithoutDocumentUsesItsText() throws {
        let json = """
        {"id": "6F1C2A4E-6D0B-4B8C-9C55-1E5E2B1A0003", "createdAt": "2026-12-05T10:00:00Z",
         "text": "um\\ndois", "frame": {"x": 0, "y": 0, "width": 1, "height": 1}}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let record = try decoder.decode(NoteRecord.self, from: Data(json.utf8))
        #expect(record.document == NoteDocument(plainText: "um\ndois"))
    }

    @Test func recordWritesTheTextNextToTheDocument() throws {
        let folder = try TemporaryDirectory()
        var record = sampleRecord()
        record.document = sample
        try folder.persistence.save([record])
        let json = try String(contentsOf: folder.persistence.fileURL, encoding: .utf8)
        #expect(json.contains("\"text\" : \"Mercado hoje cedo\\npão\\nleite\\ncafé\\n\""))
        #expect(folder.persistence.load() == [record])
    }

    // MARK: Converter

    @Test func converterRoundTrips() {
        let text = DocumentConverter.attributedString(from: sample)
        #expect(text.string == sample.plainText)
        #expect(DocumentConverter.document(from: text, trailingKind: sample.trailingKind) == sample)
    }

    @Test func converterMarksDoneItemsAndIndentsLists() {
        let text = DocumentConverter.attributedString(from: sample)
        let done = (text.string as NSString).range(of: "café")
        #expect(text.attribute(.strikethroughStyle, at: done.location, effectiveRange: nil) != nil)
        let bullet = (text.string as NSString).range(of: "pão")
        let style = text.attribute(.paragraphStyle, at: bullet.location, effectiveRange: nil) as? NSParagraphStyle
        #expect(style?.headIndent == TextStyle.listIndent)
    }

    @Test func boldItalicFontKeepsBothTraits() {
        let traits = TextStyle.traits(of: TextStyle.font(bold: true, italic: true))
        #expect(traits.bold && traits.italic)
        #expect(TextStyle.traits(of: TextStyle.baseFont) == (false, false))
    }

    @Test func paragraphSpansSplitOnNewlines() {
        let spans = TextStyle.paragraphs(in: "ab\n\ncd\n" as NSString)
        #expect(spans.map(\.content) == [NSRange(location: 0, length: 2), NSRange(location: 3, length: 0),
                                         NSRange(location: 4, length: 2), NSRange(location: 7, length: 0)])
        #expect(spans.last?.kindIndex == nil)
        #expect(spans.first?.kindIndex == 2)
    }

    @Test func sanitizedPasteKeepsOnlyBoldItalicAndNewlines() {
        let source = NSMutableAttributedString(string: "A\r\nB\u{2029}C\u{FFFC}", attributes: [
            .font: NSFont(name: "Courier", size: 30)!,
            .foregroundColor: NSColor.red,
            .backgroundColor: NSColor.yellow,
        ])
        source.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: 30), range: NSRange(location: 3, length: 1))
        let clean = TextStyle.sanitizedPaste(source, kind: .bullet)
        #expect(clean.string == "A\nB\nC")
        #expect(clean.attribute(.backgroundColor, at: 0, effectiveRange: nil) == nil)
        #expect((clean.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize == TextStyle.fontSize)
        #expect(TextStyle.traits(of: clean.attribute(.font, at: 2, effectiveRange: nil) as? NSFont).bold)
        #expect(TextStyle.kind(in: clean, at: 0) == .bullet)
    }

    // MARK: List rules

    @Test func togglingAListOnAndOff() {
        #expect(ListEditing.toggled([.text, .bullet], to: .bullet) == [.bullet, .bullet])
        #expect(ListEditing.toggled([.bullet, .bullet], to: .bullet) == [.text, .text])
        #expect(ListEditing.toggled([.done, .text], to: .todo) == [.done, .todo])
        #expect(ListEditing.toggled([.done, .todo], to: .todo) == [.text, .text])
        #expect(ListEditing.toggled([.bullet], to: .todo) == [.todo])
    }

    @Test func togglingChecked() {
        #expect(ListEditing.toggledChecked([.todo, .done, .text]) == [.done, .done, .text])
        #expect(ListEditing.toggledChecked([.done, .done]) == [.todo, .todo])
        #expect(ParagraphKind.done.continued == .todo)
        #expect(ParagraphKind.bullet.continued == .bullet)
    }
}
