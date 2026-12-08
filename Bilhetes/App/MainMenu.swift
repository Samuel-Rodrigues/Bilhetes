import AppKit

/// Main menu built in code (no storyboard). Note actions use a nil target and reach the
/// key note's `NoteWindowController` through the responder chain, so they are disabled
/// when no note is in front.
enum MainMenu {
    static let windowMenuTitle = "Janela"
    static let helpMenuTitle = "Ajuda"
    /// Disabled item showing the sync status; its title is updated by `AppDelegate`.
    private(set) static var syncStatusItem: NSMenuItem?

    static func make() -> NSMenu {
        let main = NSMenu()
        main.addItem(submenu(appMenu(), title: "Bilhetes"))
        main.addItem(submenu(fileMenu(), title: "Arquivo"))
        main.addItem(submenu(editMenu(), title: "Editar"))
        main.addItem(submenu(formatMenu(), title: "Formatar"))
        main.addItem(submenu(viewMenu(), title: "Visualizar"))
        main.addItem(submenu(noteMenu(), title: "Nota"))
        main.addItem(submenu(windowMenu(), title: windowMenuTitle))
        main.addItem(submenu(helpMenu(), title: helpMenuTitle))
        return main
    }

    private static func appMenu() -> NSMenu {
        let menu = NSMenu(title: "Bilhetes")
        menu.addItem(item("Sobre o Bilhetes", #selector(NSApplication.orderFrontStandardAboutPanel(_:))))
        menu.addItem(item("Procurar Atualizações…", #selector(AppDelegate.checkForUpdates(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Ajustes…", #selector(AppDelegate.showSettings(_:)), key: ","))
        menu.addItem(.separator())
        menu.addItem(item("Abrir ao Iniciar Sessão", #selector(AppDelegate.toggleOpenAtLogin(_:))))
        let sync = NSMenu(title: "Sincronização")
        let status = NSMenuItem(title: SyncStatus.starting.menuTitle, action: nil, keyEquivalent: "")
        status.isEnabled = false
        syncStatusItem = status
        sync.addItem(status)
        sync.addItem(.separator())
        sync.addItem(item("Sincronizar Agora", #selector(AppDelegate.syncNow(_:))))
        sync.autoenablesItems = true
        menu.addItem(submenu(sync, title: "Sincronização"))
        menu.addItem(.separator())
        let services = NSMenu(title: "Serviços")
        NSApp.servicesMenu = services
        menu.addItem(submenu(services, title: "Serviços"))
        menu.addItem(.separator())
        menu.addItem(item("Ocultar Bilhetes", #selector(NSApplication.hide(_:)), key: "h"))
        menu.addItem(item("Ocultar Outros", #selector(NSApplication.hideOtherApplications(_:)), key: "h", modifiers: [.command, .option]))
        menu.addItem(item("Mostrar Tudo", #selector(NSApplication.unhideAllApplications(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Encerrar Bilhetes", #selector(NSApplication.terminate(_:)), key: "q"))
        return menu
    }

    private static func fileMenu() -> NSMenu {
        let menu = NSMenu(title: "Arquivo")
        menu.addItem(item("Nova Nota", #selector(AppDelegate.newNote(_:)), key: "n"))
        menu.addItem(.separator())
        // ⇧⌘⌫ instead of ⌘⌫: in a text view ⌘⌫ deletes to the start of the line.
        menu.addItem(item(
            "Mover para a Lixeira",
            #selector(NoteWindowController.deleteNote(_:)),
            key: "\u{8}",
            modifiers: [.command, .shift]
        ))
        return menu
    }

    private static func editMenu() -> NSMenu {
        let menu = NSMenu(title: "Editar")
        menu.addItem(item("Desfazer", #selector(AppDelegate.undo(_:)), key: "z"))
        menu.addItem(item("Refazer", #selector(AppDelegate.redo(_:)), key: "z", modifiers: [.command, .shift]))
        menu.addItem(.separator())
        menu.addItem(item("Buscar Notas…", #selector(AppDelegate.showSearch(_:)), key: "f"))
        menu.addItem(.separator())
        menu.addItem(item("Recortar", #selector(NSText.cut(_:)), key: "x"))
        menu.addItem(item("Copiar", #selector(NSText.copy(_:)), key: "c"))
        menu.addItem(item("Colar", #selector(NSText.paste(_:)), key: "v"))
        menu.addItem(item("Apagar", #selector(NSText.delete(_:))))
        menu.addItem(item("Selecionar Tudo", #selector(NSText.selectAll(_:)), key: "a"))
        return menu
    }

    /// Like Finder's View menu: how the notes show in the column.
    private static func viewMenu() -> NSMenu {
        let menu = NSMenu(title: "Visualizar")
        menu.addItem(item("Como Bolinhas", #selector(AppDelegate.showAsBubbles(_:)), key: "1"))
        menu.addItem(item("Como Mini Cards", #selector(AppDelegate.showAsMiniCards(_:)), key: "2"))
        return menu
    }

    /// Small filled circle for the text color menu.
    private static func swatch(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5)).fill()
            return true
        }
    }

    private static func formatMenu() -> NSMenu {
        let menu = NSMenu(title: "Formatar")
        menu.addItem(item("Negrito", #selector(NoteEditorTextView.toggleBold(_:)), key: "b"))
        menu.addItem(item("Itálico", #selector(NoteEditorTextView.toggleItalic(_:)), key: "i"))
        menu.addItem(item("Sublinhado", #selector(NoteEditorTextView.toggleUnderline(_:)), key: "u"))
        menu.addItem(.separator())

        let colors = NSMenu(title: "Cor do Texto")
        colors.addItem(item("Automática", #selector(NoteEditorTextView.chooseTextColor(_:))))
        colors.addItem(.separator())
        for color in TextColor.allCases {
            let colorItem = item(color.title, #selector(NoteEditorTextView.chooseTextColor(_:)))
            colorItem.representedObject = color.rawValue
            colorItem.image = swatch(color.color)
            colors.addItem(colorItem)
        }
        menu.addItem(submenu(colors, title: "Cor do Texto"))

        let fonts = NSMenu(title: "Fonte")
        fonts.addItem(item("Sistema", #selector(NoteEditorTextView.chooseTextFont(_:))))
        for font in TextFont.allCases {
            let fontItem = item(font.title, #selector(NoteEditorTextView.chooseTextFont(_:)))
            fontItem.representedObject = font.rawValue
            // Each name in its own typeface, as in the Fonts menus of the Mac.
            fontItem.attributedTitle = NSAttributedString(string: font.title, attributes: [
                .font: TextStyle.font(bold: false, italic: false, family: font).withSize(NSFont.systemFontSize),
            ])
            fonts.addItem(fontItem)
        }
        menu.addItem(submenu(fonts, title: "Fonte"))

        let sizes = NSMenu(title: "Tamanho")
        sizes.addItem(item("Aumentar", #selector(NoteEditorTextView.makeTextBigger(_:)), key: "+"))
        sizes.addItem(item("Diminuir", #selector(NoteEditorTextView.makeTextSmaller(_:)), key: "-"))
        sizes.addItem(.separator())
        for size in TextSize.steps {
            let sizeItem = item(size?.title ?? "Normal", #selector(NoteEditorTextView.chooseTextSize(_:)))
            sizeItem.representedObject = size?.rawValue
            sizes.addItem(sizeItem)
        }
        menu.addItem(submenu(sizes, title: "Tamanho"))
        menu.addItem(.separator())
        // ⇧⌘7 is also caught by the editor by physical key, for keyboards where it would not match.
        menu.addItem(item("Lista com Marcadores", #selector(NoteEditorTextView.toggleBulletList(_:)), key: "7", modifiers: [.command, .shift]))
        menu.addItem(item("Checklist", #selector(NoteEditorTextView.toggleChecklist(_:)), key: "l", modifiers: [.command, .shift]))
        menu.addItem(item("Marcar Item", #selector(NoteEditorTextView.toggleChecked(_:)), key: "u", modifiers: [.command, .shift]))
        return menu
    }

    private static func noteMenu() -> NSMenu {
        let menu = NSMenu(title: "Nota")
        let colors = NSMenu(title: "Cor")
        for color in NoteColor.allCases {
            let colorItem = item(color.displayName, #selector(NoteWindowController.setNoteColor(_:)))
            colorItem.representedObject = color.rawValue
            colorItem.image = color.swatch()
            colors.addItem(colorItem)
        }
        menu.addItem(submenu(colors, title: "Cor"))
        return menu
    }

    private static func windowMenu() -> NSMenu {
        // AppKit adds tiling and the note windows (by title) below these items, because
        // this is `NSApp.windowsMenu`. Collapsed notes are not listed: their window is hidden.
        let menu = NSMenu(title: windowMenuTitle)
        menu.addItem(item("Fechar Nota", #selector(NoteWindowController.collapseNote(_:)), key: "m"))
        menu.addItem(item(
            "Fechar Todas",
            #selector(AppDelegate.collapseAllNotes(_:)),
            key: "m",
            modifiers: [.command, .option]
        ))
        menu.addItem(item("Abrir Todas", #selector(AppDelegate.expandAllNotes(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Manter Bilhetes por Cima", #selector(AppDelegate.toggleKeepOnTop(_:)), key: "p", modifiers: [.command, .option]))
        menu.addItem(item("Minimizar Bilhetes", #selector(AppDelegate.toggleMinimized(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Trazer Todas para a Frente", #selector(AppDelegate.bringAllNotesToFront(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Lixeira", #selector(AppDelegate.showTrash(_:)), key: "\u{8}", modifiers: [.command, .option]))
        return menu
    }

    private static func helpMenu() -> NSMenu {
        // `NSApp.helpMenu`: macOS adds its menu search field at the top.
        let menu = NSMenu(title: helpMenuTitle)
        menu.addItem(item("Guia do Bilhetes", #selector(AppDelegate.openGuide(_:)), key: "?"))
        menu.addItem(item("Mostrar Nota de Boas-vindas", #selector(AppDelegate.showWelcomeNote(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Novidades e Versões", #selector(AppDelegate.openReleases(_:))))
        menu.addItem(item("Relatar um Problema…", #selector(AppDelegate.reportProblem(_:))))
        menu.addItem(item("Bilhetes no GitHub", #selector(AppDelegate.openRepository(_:))))
        return menu
    }

    private static func submenu(_ menu: NSMenu, title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    private static func item(
        _ title: String,
        _ action: Selector,
        key: String = "",
        modifiers: NSEvent.ModifierFlags = .command
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        if !key.isEmpty {
            item.keyEquivalentModifierMask = modifiers
        }
        return item
    }
}
