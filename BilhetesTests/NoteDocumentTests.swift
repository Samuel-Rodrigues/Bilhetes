import AppKit
import Foundation
import Testing
@testable import Bilhetes

/// Fonts are built here: on the main thread, as in the app (parallel suites on other
/// threads now and then got a default 12 pt font).
@MainActor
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

@MainActor
@Suite struct TitleStyleTests {
    let document = NoteDocument(paragraphs: [
        NoteParagraph(.text, runs: [TextRun("Mercado ", bold: false, italic: false), TextRun("hoje", bold: true, italic: true)]),
        NoteParagraph(.text, runs: [TextRun("leite", bold: false, italic: false)]),
        NoteParagraph(.bullet, runs: [TextRun("pão", bold: true, italic: false)]),
    ])

    @Test func firstParagraphShowsAsTitleAndTheRestAsBody() {
        let text = DocumentConverter.attributedString(from: document)
        let title = text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(title?.pointSize == TextStyle.titleFontSize)
        let body = text.attribute(.font, at: ("Mercado hoje\n" as NSString).length, effectiveRange: nil) as? NSFont
        #expect(body?.pointSize == TextStyle.fontSize)
    }

    @Test func titleIsOnlyHowItLooksTheDocumentStaysTheSame() {
        let text = DocumentConverter.attributedString(from: document)
        #expect(DocumentConverter.document(from: text, trailingKind: .text) == document)
    }

    @Test func boldAndItalicInTheTitleAreKept() {
        #expect(TextStyle.traits(of: TextStyle.font(bold: false, italic: false, title: true)) == (false, false))
        #expect(TextStyle.traits(of: TextStyle.font(bold: true, italic: false, title: true)) == (true, false))
        #expect(TextStyle.traits(of: TextStyle.font(bold: false, italic: true, title: true)) == (false, true))
        #expect(TextStyle.traits(of: TextStyle.font(bold: true, italic: true, title: true)) == (true, true))
    }

    @Test func aListOnTheFirstLineIsNotATitle() {
        let list = NoteDocument(paragraphs: [NoteParagraph(.todo, runs: [TextRun("comprar", bold: false, italic: false)])])
        let text = DocumentConverter.attributedString(from: list)
        #expect((text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize == TextStyle.fontSize)
    }

    @Test func movingTheFirstParagraphDownMakesItBody() {
        let text = NSMutableAttributedString(attributedString: DocumentConverter.attributedString(from: document))
        text.insert(NSAttributedString(string: "Novo\n"), at: 0)
        TextStyle.normalize(text, around: NSRange(location: 0, length: 5))
        #expect((text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize == TextStyle.titleFontSize)
        #expect((text.attribute(.font, at: 5, effectiveRange: nil) as? NSFont)?.pointSize == TextStyle.fontSize)
    }
}

@Suite struct NoteSearchTests {
    let notes = [
        NoteSearch.Candidate(id: UUID(), title: "Mercado", text: "Mercado\nleite\npão\ncafé", updatedAt: Date(timeIntervalSince1970: 100)),
        NoteSearch.Candidate(id: UUID(), title: "Reunião sexta", text: "Reunião sexta\nlevar relatório", updatedAt: Date(timeIntervalSince1970: 300)),
        NoteSearch.Candidate(id: UUID(), title: "Ideias", text: "Ideias\nbolinhas no canto", updatedAt: Date(timeIntervalSince1970: 200)),
    ]

    @Test func emptySearchListsEverythingMostRecentFirst() {
        #expect(NoteSearch.results(for: "  ", in: notes).map(\.title) == ["Reunião sexta", "Ideias", "Mercado"])
    }

    @Test func ignoresCaseAndAccents() {
        #expect(NoteSearch.results(for: "REUNIAO", in: notes).map(\.title) == ["Reunião sexta"])
        #expect(NoteSearch.results(for: "cafe", in: notes).map(\.title) == ["Mercado"])
    }

    @Test func everyWordMustMatchInAnyOrder() {
        #expect(NoteSearch.results(for: "pão leite", in: notes).map(\.title) == ["Mercado"])
        #expect(NoteSearch.results(for: "pão relatório", in: notes).isEmpty)
    }

    @Test func snippetShowsTheMatchingLineOfTheBody() {
        #expect(NoteSearch.results(for: "cafe", in: notes).first?.snippet == "café")
        #expect(NoteSearch.results(for: "mercado", in: notes).first?.snippet == "leite") // title match: first body line
        #expect(NoteSearch.snippet(of: "Só título", around: nil) == "")
    }

    @Test func longLinesAreShortenedAroundTheMatch() {
        let line = String(repeating: "a ", count: 80) + "alvo" + String(repeating: " b", count: 80)
        let snippet = NoteSearch.snippet(of: "Título\n" + line, around: "alvo")
        #expect(snippet.contains("alvo"))
        #expect(snippet.hasPrefix("…") && snippet.hasSuffix("…"))
        #expect(snippet.count <= NoteSearch.snippetLength + 2)
    }
}

@MainActor
@Suite struct LinkTests {
    @Test func webAddressesAndEmailsBecomeLinks() {
        let document = NoteDocument(paragraphs: [
            NoteParagraph(.text, text: "Links"),
            NoteParagraph(.text, text: "veja https://www.apple.com/br hoje"),
            NoteParagraph(.bullet, text: "escrever para ana@exemplo.com"),
        ])
        let text = DocumentConverter.attributedString(from: document)
        let string = text.string as NSString
        let web = string.range(of: "https://www.apple.com/br")
        let link = text.attribute(.link, at: web.location, effectiveRange: nil) as? URL
        #expect(link?.absoluteString == "https://www.apple.com/br")
        let email = string.range(of: "ana@exemplo.com")
        #expect((text.attribute(.link, at: email.location, effectiveRange: nil) as? URL)?.scheme == "mailto")
        #expect(text.attribute(.link, at: string.range(of: "veja").location, effectiveRange: nil) == nil)
    }

    @Test func linksAreNotKeptInTheDocument() {
        let document = NoteDocument(paragraphs: [
            NoteParagraph(.text, text: "Título"),
            NoteParagraph(.text, runs: [TextRun("site "), TextRun("www.exemplo.com.br", bold: true)]),
        ])
        let text = DocumentConverter.attributedString(from: document)
        #expect(DocumentConverter.document(from: text, trailingKind: .text) == document)
    }

    @Test func editingFindsLinksAgain() {
        let text = NSMutableAttributedString(attributedString: DocumentConverter.attributedString(from: NoteDocument(plainText: "Nota\nabc")))
        text.replaceCharacters(in: NSRange(location: 5, length: 3), with: "github.com")
        TextStyle.normalize(text, around: NSRange(location: 5, length: 10))
        #expect(text.attribute(.link, at: 6, effectiveRange: nil) != nil)
        text.replaceCharacters(in: NSRange(location: 5, length: 10), with: "sem link")
        TextStyle.normalize(text, around: NSRange(location: 5, length: 8))
        #expect(text.attribute(.link, at: 6, effectiveRange: nil) == nil)
    }
}

@MainActor
@Suite struct RichFormattingTests {
    let document = NoteDocument(paragraphs: [
        NoteParagraph(.text, runs: [TextRun("Título ", color: .red), TextRun("serifado", font: .serif)]),
        NoteParagraph(.text, runs: [
            TextRun("normal "),
            TextRun("sublinhado", underline: true),
            TextRun(" azul", bold: true, color: .blue),
            TextRun(" à mão", italic: true, font: .handwriting),
        ]),
        NoteParagraph(.todo, runs: [TextRun("tarefa", color: .green, font: .mono)]),
    ])

    @Test func everyFormattingSurvivesTheEditorAndBack() {
        let text = DocumentConverter.attributedString(from: document)
        #expect(DocumentConverter.document(from: text, trailingKind: .text) == document)
    }

    @Test func formattingIsDrawn() {
        let text = DocumentConverter.attributedString(from: document)
        let string = text.string as NSString
        let underline = string.range(of: "sublinhado").location
        #expect(text.attribute(.underlineStyle, at: underline, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        let blue = string.range(of: "azul").location
        #expect((text.attribute(.foregroundColor, at: blue, effectiveRange: nil) as? NSColor) == TextColor.blue.color)
        let serif = string.range(of: "serifado").location
        let serifFont = text.attribute(.font, at: serif, effectiveRange: nil) as? NSFont
        #expect(serifFont?.pointSize == TextStyle.titleFontSize) // still the title
        #expect(serifFont?.fontName != NSFont.systemFont(ofSize: TextStyle.titleFontSize, weight: .bold).fontName)
    }

    @Test func savedJSONKeepsOnlyWhatIsSet() throws {
        let data = try JSONEncoder().encode(TextRun("x", color: .purple, font: .rounded))
        let json = String(decoding: data, as: UTF8.self)
        #expect(json.contains("\"color\":\"purple\"") && json.contains("\"font\":\"rounded\""))
        #expect(!json.contains("bold") && !json.contains("underline"))
        let plain = String(decoding: try JSONEncoder().encode(TextRun("y")), as: UTF8.self)
        #expect(plain == "{\"text\":\"y\"}")
    }

    @Test func unknownColorsAndFontsFromNewerVersionsReadAsDefault() throws {
        let json = #"{"text":"z","color":"magenta","font":"gothic","bold":true}"#
        let run = try JSONDecoder().decode(TextRun.self, from: Data(json.utf8))
        #expect(run == TextRun("z", bold: true))
    }

    @Test func restyleChangesOnlyWhatWasAsked() {
        let text = NSMutableAttributedString(attributedString: DocumentConverter.attributedString(from: document))
        let range = (text.string as NSString).range(of: "normal sublinhado")
        TextStyle.restyle(text, range: range) { $0.color = .orange }
        let runs = DocumentConverter.document(from: text, trailingKind: .text).paragraphs[1].runs
        #expect(runs[0] == TextRun("normal ", color: .orange))
        #expect(runs[1] == TextRun("sublinhado", underline: true, color: .orange))
        #expect(runs[2] == TextRun(" azul", bold: true, color: .blue))
    }

    @Test func sizesAreSavedAndDrawnRelativeToTextOrTitle() throws {
        let sized = NoteDocument(paragraphs: [
            NoteParagraph(.text, runs: [TextRun("Grande título", size: .large)]),
            NoteParagraph(.text, runs: [TextRun("pequeno", size: .small), TextRun(" enorme", size: .huge)]),
        ])
        let text = DocumentConverter.attributedString(from: sized)
        #expect(DocumentConverter.document(from: text, trailingKind: .text) == sized)
        let size = { (index: Int) in (text.attribute(.font, at: index, effectiveRange: nil) as? NSFont)?.pointSize ?? 0 }
        let string = text.string as NSString
        #expect(size(0) == (TextStyle.titleFontSize * 1.3).rounded())
        #expect(size(string.range(of: "pequeno").location) == (TextStyle.fontSize * 0.85).rounded())
        #expect(size(string.range(of: "enorme").location) == (TextStyle.fontSize * 1.7).rounded())
        let json = String(decoding: try JSONEncoder().encode(TextRun("x", size: .large)), as: UTF8.self)
        #expect(json.contains("\"size\":\"large\""))
    }

    @Test func styleAttributeRoundTrips() {
        let style = RunStyle(bold: true, italic: false, underline: true, color: .gray, font: .mono, size: .huge)
        #expect(RunStyle(attributeValue: style.attributeValue) == style)
        #expect(RunStyle(attributeValue: RunStyle().attributeValue) == RunStyle())
    }
}
