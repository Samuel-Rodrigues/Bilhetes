import Foundation

/// Pages of the project on GitHub, opened from the Ajuda menu.
nonisolated enum AppLinks {
    static let repository = URL(string: "https://github.com/samuel-rodrigues/Bilhetes")!
    static let guide = URL(string: "https://github.com/samuel-rodrigues/Bilhetes/blob/main/README.pt-BR.md#como-usar")!
    static let releases = URL(string: "https://github.com/samuel-rodrigues/Bilhetes/releases")!
    /// GitHub API: the latest published release (not drafts or pre-releases).
    static let latestReleaseAPI = URL(string: "https://api.github.com/repos/samuel-rodrigues/Bilhetes/releases/latest")!
    static let newIssue = URL(string: "https://github.com/samuel-rodrigues/Bilhetes/issues/new")!
}
