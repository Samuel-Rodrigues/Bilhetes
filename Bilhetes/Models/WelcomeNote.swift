import Foundation

/// The note created the first time Bilhetes opens on a Mac with no notes (instead of a
/// blank one), and again from Ajuda › Mostrar Nota de Boas-vindas. It is an ordinary note:
/// it syncs, and the user deletes it when done.
nonisolated enum WelcomeNote {
    /// `UserDefaults` key: set once this Mac has shown the welcome note or already had notes.
    static let shownKey = "didShowWelcomeNote"

    static var document: NoteDocument {
        NoteDocument(paragraphs: [
            NoteParagraph(text: "Bem-vindo ao Bilhetes"),
            NoteParagraph(text: "Cada nota tem uma bolinha. Clique nela para abrir ou fechar a nota."),
            NoteParagraph(text: ""),
            NoteParagraph(.todo, text: "Nota nova: + ou ⌘N"),
            NoteParagraph(.todo, text: "Em qualquer app: ⌃⌥N cria uma nota, ⌃⌥B mostra ou esconde"),
            NoteParagraph(.todo, text: "Arraste uma bolinha para mover tudo; segure para mudar a ordem"),
            NoteParagraph(.todo, text: "Botão Aa: negrito, listas e cores"),
            NoteParagraph(.todo, text: "Clique nas caixinhas para marcar"),
            NoteParagraph(text: ""),
            NoteParagraph(runs: [
                TextRun("Mais em Ajustes (⌘,) e em Ajuda › Guia do Bilhetes. Depois, é só apagar esta nota.", style: RunStyle(color: .gray)),
            ]),
        ])
    }
}
