import CloudKit
import Foundation
import os

/// Checks whether CloudKit is usable: account status and a round trip to the container.
enum CloudProbe {
    nonisolated static let containerIdentifier = "iCloud.com.samuelrodrigues.Bilhetes"

    /// Human-readable result, also logged in the `sync` category.
    nonisolated static func check() async -> (ok: Bool, message: String) {
        let container = CKContainer(identifier: containerIdentifier)
        do {
            let status = try await container.accountStatus()
            guard status == .available else {
                return (false, "Conta do iCloud indisponível (status \(status.rawValue))")
            }
            let userID = try await container.userRecordID()
            let subscriptions = try await container.privateCloudDatabase.allSubscriptions()
            let kinds = subscriptions.map { "\($0.subscriptionType == .database ? "banco" : "outra")" }
            return (true, "CloudKit ok (\(CloudEnvironment.current.rawValue)): conta disponível, container responde (usuário \(userID.recordName.prefix(6))…), assinaturas de push: \(subscriptions.count) \(kinds)")
        } catch {
            return (false, "CloudKit falhou: \(error.localizedDescription)")
        }
    }

    /// `Bilhetes --cloud-check`: prints the result and exits (0 = ok), without any window.
    static func runFromCommandLine() -> Never {
        let semaphore = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result = (ok: false, message: "")
        Task.detached {
            result = await check()
            semaphore.signal()
        }
        semaphore.wait()
        print(result.message)
        exit(result.ok ? 0 : 1)
    }
}
