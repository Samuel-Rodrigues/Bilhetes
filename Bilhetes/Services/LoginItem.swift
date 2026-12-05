import AppKit
import os
import ServiceManagement

/// "Abrir ao Iniciar Sessão" through `SMAppService.mainApp`. It only makes sense for an
/// installed copy (~/Applications or /Applications), not the build folder.
enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static var isInstalledInApplications: Bool {
        isApplicationsPath(Bundle.main.bundlePath, home: NSHomeDirectory())
    }

    nonisolated static func isApplicationsPath(_ path: String, home: String) -> Bool {
        path.hasPrefix("/Applications/") || path.hasPrefix(home + "/Applications/")
    }

    /// Turns the login item on or off, explaining in an alert when it cannot.
    static func toggle() {
        let service = SMAppService.mainApp
        if service.status == .enabled || service.status == .requiresApproval {
            do {
                try service.unregister()
            } catch {
                showError(error)
            }
            return
        }
        guard isInstalledInApplications else {
            let alert = NSAlert()
            alert.messageText = "Instale o Bilhetes primeiro"
            alert.informativeText = """
                Só a cópia instalada em Aplicativos pode abrir ao iniciar a sessão. Na pasta do projeto, rode:

                scripts/instalar.sh --abrir

                Depois ative a opção na cópia instalada.
                """
            alert.runModal()
            return
        }
        do {
            try service.register()
            if service.status == .requiresApproval {
                let alert = NSAlert()
                alert.messageText = "Falta autorizar nos Ajustes do Sistema"
                alert.informativeText = "Ative o Bilhetes em Ajustes do Sistema › Geral › Itens de Início."
                alert.addButton(withTitle: "Abrir Ajustes")
                alert.addButton(withTitle: "Agora Não")
                if alert.runModal() == .alertFirstButtonReturn {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        } catch {
            showError(error)
        }
    }

    private static func showError(_ error: Error) {
        Log.app.error("Login item change failed: \(error.localizedDescription, privacy: .public)")
        let alert = NSAlert()
        alert.messageText = "Não foi possível mudar a abertura ao iniciar a sessão"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
