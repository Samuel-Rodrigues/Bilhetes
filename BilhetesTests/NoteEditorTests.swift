import AppKit
import Testing
@testable import Bilhetes

/// Drives the real editor (no window needed) the way typing and menu commands do.
@MainActor
@Suite struct NoteEditorTests {
    private func editor(_ document: NoteDocument = NoteDocument(plainText: "")) -> NoteEditorTextView {
        let editor = NoteEditorTextView.make()
        editor.frame = CGRect(x: 0, y: 0, width: 240, height: 200)
        editor.load(document)
        return editor
    }

    private func type(_ text: String, in editor: NoteEditorTextView) {
        for character in text {
            if character == "\n" {
                editor.insertNewline(nil)
            } else {
                editor.insertText(String(character), replacementRange: editor.selectedRange())
            }
        }
    }

    private func kinds(_ editor: NoteEditorTextView) -> [ParagraphKind] {
        editor.document.paragraphs.map(\.kind)
    }

    private func moveToEnd(_ editor: NoteEditorTextView) {
        editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
    }

    @Test func returnContinuesAChecklistWithUncheckedItems() {
        let editor = editor(NoteDocument(paragraphs: [NoteParagraph(.done, text: "feito")]))
        moveToEnd(editor)
        type("\nnovo", in: editor)
        #expect(editor.document.paragraphs == [NoteParagraph(.done, text: "feito"), NoteParagraph(.todo, text: "novo")])
    }

    @Test func returnOnAnEmptyItemLeavesTheList() {
        let editor = editor()
        editor.toggleChecklist(nil)
        type("um\n", in: editor)
        #expect(kinds(editor) == [.todo, .todo])
        editor.insertNewline(nil)
        #expect(kinds(editor) == [.todo, .text])
        type("fim", in: editor)
        #expect(editor.document.paragraphs.last == NoteParagraph(.text, text: "fim"))
    }

    @Test func emptyChecklistItemAtTheEndIsKept() {
        let editor = editor()
        editor.toggleChecklist(nil)
        type("a\n", in: editor)
        #expect(editor.document.paragraphs == [NoteParagraph(.todo, text: "a"), NoteParagraph(.todo)])

        let reloaded = self.editor(editor.document)
        #expect(reloaded.document == editor.document)
    }

    @Test func returnInTheMiddleSplitsTheItem() {
        let editor = editor(NoteDocument(paragraphs: [NoteParagraph(.bullet, text: "abcd")]))
        editor.setSelectedRange(NSRange(location: 2, length: 0))
        editor.insertNewline(nil)
        #expect(editor.document.paragraphs == [NoteParagraph(.bullet, text: "ab"), NoteParagraph(.bullet, text: "cd")])
    }

    @Test func returnAtTheStartOfATextLineAfterAListStaysText() {
        let editor = editor(NoteDocument(paragraphs: [NoteParagraph(.todo, text: "item"), NoteParagraph(.text, text: "texto")]))
        editor.setSelectedRange(NSRange(location: 5, length: 0))
        editor.insertNewline(nil)
        #expect(kinds(editor) == [.todo, .text, .text])
    }

    @Test func typingAtTheStartOfATextLineAfterAListStaysText() {
        let editor = editor(NoteDocument(paragraphs: [NoteParagraph(.todo, text: "item"), NoteParagraph(.text, text: "texto")]))
        editor.setSelectedRange(NSRange(location: 5, length: 0))
        type("X", in: editor)
        #expect(editor.document.paragraphs == [NoteParagraph(.todo, text: "item"), NoteParagraph(.text, text: "Xtexto")])
    }

    @Test func backspaceAtTheStartOfAnItemRemovesTheMarkerFirst() {
        let editor = editor(NoteDocument(paragraphs: [NoteParagraph(.text, text: "a"), NoteParagraph(.bullet, text: "b")]))
        editor.setSelectedRange(NSRange(location: 2, length: 0))
        editor.deleteBackward(nil)
        #expect(editor.document.paragraphs == [NoteParagraph(.text, text: "a"), NoteParagraph(.text, text: "b")])
        editor.deleteBackward(nil)
        #expect(editor.document.paragraphs == [NoteParagraph(.text, text: "ab")])
    }

    @Test func deletingTheTextOfTheLastItemKeepsItsCheckbox() {
        let editor = editor(NoteDocument(paragraphs: [NoteParagraph(.text, text: "a"), NoteParagraph(.todo, text: "b")]))
        moveToEnd(editor)
        editor.deleteBackward(nil)
        #expect(kinds(editor) == [.text, .todo])
    }

    @Test func listCommandsWorkOnEverySelectedParagraph() {
        let editor = editor(NoteDocument(plainText: "um\ndois\ntrês"))
        editor.setSelectedRange(NSRange(location: 1, length: 5))
        editor.toggleBulletList(nil)
        #expect(kinds(editor) == [.bullet, .bullet, .text])
        editor.toggleBulletList(nil)
        #expect(kinds(editor) == [.text, .text, .text])
        editor.toggleChecklist(nil)
        editor.toggleChecked(nil)
        #expect(kinds(editor) == [.done, .done, .text])
    }

    @Test func boldAppliesToTheSelectionAndTogglesBack() {
        let editor = editor(NoteDocument(plainText: "olá mundo"))
        editor.setSelectedRange(NSRange(location: 4, length: 5))
        editor.toggleBold(nil)
        #expect(editor.document.paragraphs[0].runs == [TextRun("olá "), TextRun("mundo", bold: true)])
        editor.toggleBold(nil)
        #expect(editor.document.paragraphs[0].runs == [TextRun("olá mundo")])
    }

    @Test func boldWithoutSelectionAppliesToWhatIsTypedNext() {
        let editor = editor()
        type("a", in: editor)
        editor.toggleItalic(nil)
        type("b", in: editor)
        #expect(editor.document.paragraphs[0].runs == [TextRun("a"), TextRun("b", italic: true)])
    }

    @Test func underlineColorAndFontApplyToTheSelection() {
        let editor = editor(NoteDocument(plainText: "Nota\nolá mundo"))
        editor.setSelectedRange(NSRange(location: 9, length: 5))
        editor.toggleUnderline(nil)
        editor.apply(color: .red)
        editor.apply(font: .serif)
        #expect(editor.document.paragraphs[1].runs == [TextRun("olá "), TextRun("mundo", underline: true, color: .red, font: .serif)])
        #expect(editor.currentStyle == RunStyle(underline: true, color: .red, font: .serif))
        editor.apply(color: nil)
        editor.toggleUnderline(nil)
        #expect(editor.document.paragraphs[1].runs == [TextRun("olá "), TextRun("mundo", font: .serif)])
    }

    @Test func biggerAndSmallerStepThroughTheSizes() {
        let editor = editor(NoteDocument(plainText: "Nota\ntexto"))
        editor.setSelectedRange(NSRange(location: 5, length: 5))
        editor.makeTextBigger(nil)
        #expect(editor.currentStyle.size == .large)
        editor.makeTextBigger(nil)
        editor.makeTextBigger(nil) // already the largest
        #expect(editor.currentStyle.size == .huge)
        editor.makeTextSmaller(nil)
        editor.makeTextSmaller(nil)
        #expect(editor.currentStyle.size == nil)
        editor.makeTextSmaller(nil)
        #expect(editor.document.paragraphs[1].runs == [TextRun("texto", size: .small)])
    }

    @Test func colorWithoutSelectionAppliesToWhatIsTypedNext() {
        let editor = editor(NoteDocument(plainText: "Nota\n"))
        moveToEnd(editor)
        editor.apply(color: .blue)
        type("azul", in: editor)
        #expect(editor.document.paragraphs[1].runs == [TextRun("azul", color: .blue)])
    }

    @Test func typingAfterFormattedTextKeepsItsFormatting() {
        let editor = editor(NoteDocument(paragraphs: [
            NoteParagraph(.text, text: "Nota"),
            NoteParagraph(.text, runs: [TextRun("verde", color: .green)]),
        ]))
        moveToEnd(editor)
        type("!", in: editor)
        #expect(editor.document.paragraphs[1].runs == [TextRun("verde!", color: .green)])
    }

    @Test func pasteIsCleanedAndTakesTheKindOfTheItem() {
        let editor = editor(NoteDocument(paragraphs: [NoteParagraph(.todo, text: "x")]))
        moveToEnd(editor)
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("BilhetesTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        let rich = NSAttributedString(string: "y\nz", attributes: [.font: NSFont(name: "Courier", size: 30)!])
        pasteboard.writeObjects([rich])

        #expect(editor.readSelection(from: pasteboard, type: .rtf))
        #expect(editor.document.paragraphs == [NoteParagraph(.todo, text: "xy"), NoteParagraph(.todo, text: "z")])
        #expect((editor.textStorage?.attribute(.font, at: 1, effectiveRange: nil) as? NSFont)?.pointSize == TextStyle.fontSize)
    }

    @Test func undoRestoresTheTextAfterReturn() {
        let editor = editor(NoteDocument(paragraphs: [NoteParagraph(.bullet, text: "ab")]))
        let undoManager = UndoManager()
        let host = UndoHost(undoManager: undoManager)
        editor.delegate = host
        moveToEnd(editor)
        editor.insertNewline(nil)
        #expect(editor.string == "ab\n")
        undoManager.undo()
        #expect(editor.string == "ab")
        _ = host
    }
}

/// Gives the window-less editor an undo manager, as its window would.
@MainActor
private final class UndoHost: NSObject, NSTextViewDelegate {
    let undoManager: UndoManager
    init(undoManager: UndoManager) { self.undoManager = undoManager }
    func undoManager(for view: NSTextView) -> UndoManager? { undoManager }
}
