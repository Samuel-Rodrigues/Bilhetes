import Foundation

/// Group names: trimmed, never empty, compared without case or accents ("Trabalho" and
/// "trabalho" are the same group), listed in alphabetical order.
nonisolated enum NoteGroups {
    static let maxLength = 40

    /// The name as it is kept, or `nil` for a blank one.
    static func cleaned(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxLength))
    }

    static func same(_ a: String?, _ b: String?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (a?, b?): a.compare(b, options: [.caseInsensitive, .diacriticInsensitive], locale: locale) == .orderedSame
        default: false
        }
    }

    /// Distinct names (the first spelling wins), alphabetical.
    static func sorted(_ names: [String]) -> [String] {
        var result: [String] = []
        for name in names.compactMap(cleaned) where !result.contains(where: { same($0, name) }) {
            result.append(name)
        }
        return result.sorted { $0.compare($1, options: [.caseInsensitive, .diacriticInsensitive], locale: locale) == .orderedAscending }
    }

    private static let locale = Locale(identifier: "pt_BR")
}
