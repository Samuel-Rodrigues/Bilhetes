import AppKit
import Foundation
import os

/// A version number such as "1.0" or the release tag "v1.2.3", compared part by part
/// ("1.0" equals "1.0.0"; "1.10" is newer than "1.9").
nonisolated struct AppVersion: Comparable, Sendable, CustomStringConvertible {
    let parts: [Int]

    init?(_ string: String) {
        var text = Substring(string.trimmingCharacters(in: .whitespaces))
        if text.first == "v" || text.first == "V" { text = text.dropFirst() }
        var parts: [Int] = []
        for piece in text.split(separator: ".", omittingEmptySubsequences: false) {
            guard let number = Int(piece), number >= 0 else { return nil }
            parts.append(number)
        }
        guard !parts.isEmpty else { return nil }
        self.parts = parts
    }

    var description: String { parts.map(String.init).joined(separator: ".") }

    private func padded(to count: Int) -> [Int] {
        parts + Array(repeating: 0, count: max(0, count - parts.count))
    }

    static func == (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let count = max(lhs.parts.count, rhs.parts.count)
        return lhs.padded(to: count) == rhs.padded(to: count)
    }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let count = max(lhs.parts.count, rhs.parts.count)
        return lhs.padded(to: count).lexicographicallyPrecedes(rhs.padded(to: count))
    }
}

/// The part of GitHub's "latest release" answer that matters here.
nonisolated struct ReleaseInfo: Decodable, Equatable, Sendable {
    let tagName: String
    let pageURL: URL

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case pageURL = "html_url"
    }
}

nonisolated enum UpdateCheckResult: Equatable, Sendable {
    case available(AppVersion, page: URL)
    case upToDate
    /// The repository has no published release yet.
    case noReleases

    /// `release` is `nil` when GitHub has no release (404).
    static func evaluate(_ release: ReleaseInfo?, current: AppVersion) -> UpdateCheckResult {
        guard let release else { return .noReleases }
        guard let latest = AppVersion(release.tagName), latest > current else { return .upToDate }
        return .available(latest, page: release.pageURL)
    }
}

/// Asks GitHub for the latest release of Bilhetes. Bilhetes > Procurar Atualizações… always
/// answers; the automatic check (at launch and when the app comes back to the front, at most
/// once a day, if on in Ajustes) speaks only about a new version, and once per version.
/// No timers: it only runs on those events.
@MainActor
final class UpdateChecker {
    static let lastCheckKey = "lastUpdateCheck"
    static let announcedVersionKey = "announcedUpdateVersion"
    static let interval: TimeInterval = 24 * 60 * 60

    private let settings: BubbleSettings
    private let defaults: UserDefaults
    private var isChecking = false
    /// Not in the first seconds after launch: the notes and the first sync come up first
    /// (activation at launch would otherwise check at once).
    private let notBefore = Date.now.addingTimeInterval(10)

    init(settings: BubbleSettings, defaults: UserDefaults = .standard) {
        self.settings = settings
        self.defaults = defaults
    }

    static var currentVersion: AppVersion {
        let text = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return text.flatMap(AppVersion.init) ?? AppVersion("0")!
    }

    private var releaseURL: URL {
        #if DEBUG
        // `-debugReleasesURL <url>`: another repository's latest release, to see the alert.
        if let text = defaults.string(forKey: "debugReleasesURL"), let url = URL(string: text) {
            return url
        }
        #endif
        return AppLinks.latestReleaseAPI
    }

    /// The automatic check is off in test runs with their own notes folder, unless
    /// `-debugReleasesURL` asks for it.
    private var automaticCheckAllowed: Bool {
        #if DEBUG
        if defaults.string(forKey: "debugStoreDirectory") != nil {
            return defaults.string(forKey: "debugReleasesURL") != nil
        }
        #endif
        return true
    }

    func checkIfDue(now: Date = .now) {
        guard settings.checkForUpdates, automaticCheckAllowed, !isChecking, now >= notBefore else { return }
        let last = defaults.object(forKey: Self.lastCheckKey) as? Date ?? .distantPast
        guard now.timeIntervalSince(last) >= Self.interval else { return }
        defaults.set(now, forKey: Self.lastCheckKey)
        Task { await check(manual: false) }
    }

    func checkNow() {
        guard !isChecking else { return }
        Task { await check(manual: true) }
    }

    private func check(manual: Bool) async {
        isChecking = true
        defer { isChecking = false }
        let current = Self.currentVersion
        let result: UpdateCheckResult
        do {
            result = .evaluate(try await fetchLatestRelease(), current: current)
        } catch {
            Log.app.error("Update check failed: \(error.localizedDescription, privacy: .public)")
            if manual { showFailure() }
            return
        }
        Log.app.info("Update check: \(String(describing: result), privacy: .public)")
        if manual { defaults.set(Date.now, forKey: Self.lastCheckKey) }
        switch result {
        case .available(let version, let page):
            if !manual, defaults.string(forKey: Self.announcedVersionKey) == version.description { return }
            defaults.set(version.description, forKey: Self.announcedVersionKey)
            showAvailable(version, current: current, page: page)
        case .upToDate, .noReleases:
            if manual { showUpToDate(current) }
        }
    }

    private func fetchLatestRelease() async throws -> ReleaseInfo? {
        var request = URLRequest(url: releaseURL, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // GitHub refuses requests without a User-Agent.
        request.setValue("Bilhetes/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil }
        guard status == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(ReleaseInfo.self, from: data)
    }

    // MARK: Alerts

    private func showAvailable(_ version: AppVersion, current: AppVersion, page: URL) {
        let alert = NSAlert()
        alert.messageText = "O Bilhetes \(version) está disponível"
        alert.informativeText = "Você está com a versão \(current). Baixe o zip da nova versão, descompacte e coloque o Bilhetes em Aplicativos no lugar do atual. Suas notas continuam onde estão."
        alert.addButton(withTitle: "Baixar")
        alert.addButton(withTitle: "Agora Não")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(page)
        }
    }

    private func showUpToDate(_ current: AppVersion) {
        let alert = NSAlert()
        alert.messageText = "O Bilhetes está atualizado"
        alert.informativeText = "A versão \(current) é a mais recente."
        NSApp.activate()
        alert.runModal()
    }

    private func showFailure() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Não foi possível procurar atualizações"
        alert.informativeText = "Confira a conexão com a internet e tente de novo. As versões também ficam na página do Bilhetes no GitHub."
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Abrir Página")
        NSApp.activate()
        if alert.runModal() == .alertSecondButtonReturn {
            NSWorkspace.shared.open(AppLinks.releases)
        }
    }
}
