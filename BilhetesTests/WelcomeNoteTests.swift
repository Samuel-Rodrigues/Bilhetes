import Foundation
import Testing
@testable import Bilhetes

struct WelcomeNoteTests {
    @Test func startsWithItsTitleAndHasAChecklist() {
        let document = WelcomeNote.document
        #expect(document.paragraphs.first?.text == "Bem-vindo ao Bilhetes")
        #expect(document.paragraphs.first?.kind == .text)
        #expect(document.paragraphs.filter { $0.kind == .todo }.count == 5)
    }

    @Test func survivesSavingAndLoading() throws {
        let document = WelcomeNote.document
        let data = try JSONEncoder().encode(document)
        #expect(try JSONDecoder().decode(NoteDocument.self, from: data) == document)
    }

    @Test func mentionsTheShortcutsItTeaches() {
        let text = WelcomeNote.document.plainText
        #expect(text.contains("⌃⌥N"))
        #expect(text.contains("⌃⌥B"))
        #expect(text.contains("Ajuda › Guia do Bilhetes"))
    }
}
