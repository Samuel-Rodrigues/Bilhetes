import Foundation

/// Finding notes by their text: every word typed must appear (in any order), ignoring case
/// and accents. Pure, so it can be tested without windows.
nonisolated enum NoteSearch {
    struct Candidate: Equatable, Sendable {
        var id: UUID
        var title: String
        var text: String
        var updatedAt: Date
    }

    struct Result: Equatable, Sendable, Identifiable {
        var id: UUID
        var title: String
        /// A line of the body: where the first word was found, or the line after the title;
        /// shortened around the match.
        var snippet: String
    }

    /// Matching notes, most recently edited first. An empty query lists every note.
    static func results(for query: String, in candidates: [Candidate]) -> [Result] {
        let words = fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
        return candidates
            .filter { candidate in
                let haystack = fold(candidate.text)
                return words.allSatisfy { haystack.contains($0) }
            }
            .sorted { $0.updatedAt > $1.updatedAt }
            .map { Result(id: $0.id, title: $0.title, snippet: snippet(of: $0.text, around: words.first)) }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt_BR"))
    }

    static let snippetLength = 90

    /// A line of the body (the title is shown on its own): the first one with `word`, or
    /// the first one.
    static func snippet(of text: String, around word: String?) -> String {
        let body = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .dropFirst()
        guard let first = body.first else { return "" }
        if let word, !word.isEmpty, let line = body.first(where: { fold($0).contains(word) }) {
            return shortened(line, around: word)
        }
        return shortened(first, around: nil)
    }

    /// `line` cut to `snippetLength` characters, keeping `word` in view.
    private static func shortened(_ line: String, around word: String?) -> String {
        guard line.count > snippetLength else { return line }
        var start = line.startIndex
        if let word, let range = fold(line).range(of: word) {
            let offset = fold(line).distance(from: fold(line).startIndex, to: range.lowerBound)
            let lead = max(0, min(offset - 20, line.count - snippetLength))
            start = line.index(line.startIndex, offsetBy: lead)
        }
        let end = line.index(start, offsetBy: snippetLength, limitedBy: line.endIndex) ?? line.endIndex
        let prefix = start == line.startIndex ? "" : "…"
        let suffix = end == line.endIndex ? "" : "…"
        return prefix + line[start..<end].trimmingCharacters(in: .whitespaces) + suffix
    }
}
