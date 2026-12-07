# Bilhetes — guia para o Claude

App nativo para macOS de notas adesivas: cada nota é uma janela flutuante que se edita direto na tela.
O plano e a fonte da verdade é [docs/PLANO.md](docs/PLANO.md) (decisões, etapas e questões em aberto).

## Comandos (a partir desta pasta)

```bash
xcodebuild -project Bilhetes.xcodeproj -scheme Bilhetes -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath build -allowProvisioningUpdates build
xcodebuild -project Bilhetes.xcodeproj -scheme Bilhetes -destination 'platform=macOS,arch=arm64' -derivedDataPath build -allowProvisioningUpdates test
pkill -x Bilhetes; open build/Build/Products/Debug/Bilhetes.app --args -debugStoreDirectory /caminho/de/teste
/usr/bin/log stream --level debug --predicate 'subsystem == "com.samuelrodrigues.Bilhetes"'
xcrun xcresulttool get test-results tests --path "$(ls -td build/Logs/Test/*.xcresult | head -1)"
```

- CloudKit: `build/Build/Products/Debug/Bilhetes.app/Contents/MacOS/Bilhetes --cloud-check` imprime se a conta do iCloud e o container respondem e sai (0 = ok), sem abrir janelas. "BadContainer" logo depois de criar o container é atraso de propagação (minutos). Funções chamadas fora da main thread em modo de linha de comando precisam ser `nonisolated` (o isolamento padrão é `MainActor`).
- Instalar: `scripts/instalar.sh --abrir` (Release em `/Applications`; remove uma cópia antiga em `~/Applications`). **Não rode o build Release sem instalar a pedido do usuário**: ele não aceita `-debugStoreDirectory` e usa as notas reais.
- Só em Debug: `-debugStoreDirectory <pasta>` usa outra pasta no lugar de `~/Library/Application Support/Bilhetes`. **Use sempre ao testar**, para não mexer nas notas reais do usuário.
- No zsh, `log` é um builtin: use sempre `/usr/bin/log`.
- O `xcodebuild test` não imprime a mensagem das falhas do Swift Testing; leia-as com o `xcresulttool` acima.
- O aviso `appintentsmetadataprocessor ... Metadata extraction skipped` vem da ferramenta, não do código: ignore.
- Posição, nível e título das janelas: `CGWindowListCopyWindowInfo` (camada 3 = `.floating`, 0 = `.normal`).
- Com o controle de apps em segundo plano dá para digitar, usar menus, clicar em alertas e tirar print das notas, mas **não** para arrastar, redimensionar ou passar o mouse por cima (o servidor de janelas só aceita mouse real): isso o usuário testa à mão. Os controles escondidos da faixa do topo também somem da acessibilidade; use os menus Nota e Janela. No editor, clique e Return pela acessibilidade não passam pelo `mouseDown`/`insertNewline` (o clique só põe o cursor; o Return insere "\n" direto): teste clique na caixinha e Return de teclado à mão; os testes `NoteEditorTests` exercitam o editor real sem janela. A bolinha aparece na acessibilidade como botão (o clique por ela usa `accessibilityPerformPress`, não o caminho do mouse).

## Projeto
- `Bilhetes.xcodeproj` escrito à mão (derivado do MacPulse), com pastas sincronizadas: arquivos novos em `Bilhetes/` e `BilhetesTests/` entram nos targets sem editar o `project.pbxproj`. Mude-o só com edições pontuais de build settings; nunca o reescreva. Esquema `Bilhetes` compartilhado, roda os testes.
- Bundle ID `com.samuelrodrigues.Bilhetes` (também subsystem do `os.Logger`). Testes: `com.samuelrodrigues.BilhetesTests`, hospedados no app (`TEST_HOST`).
- `MACOSX_DEPLOYMENT_TARGET = 14.0`, `SWIFT_VERSION = 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES` (importe explicitamente `os`, `CoreGraphics` etc. onde usar), sem App Sandbox / Hardened Runtime. Desde 07/12/2026 o app é assinado com o time pago `UD9LSJAYDC` (`CODE_SIGN_IDENTITY = "Apple Development"`, assinatura automática, `CODE_SIGN_ENTITLEMENTS = Config/Bilhetes.entitlements`: CloudKit no container `iCloud.com.samuelrodrigues.Bilhetes` e push de desenvolvimento). **Todo `xcodebuild` precisa de `-allowProvisioningUpdates`** (e `-destination 'platform=macOS,arch=arm64'`); num Mac novo, também `-allowProvisioningDeviceRegistration` (o usuário autorizou registrar os Macs dele). O target de testes continua com assinatura local. Ícone em `Assets.xcassets/AppIcon.appiconset`, gerado por `swift scripts/gerar-icone.swift Bilhetes/Assets.xcassets/AppIcon.appiconset` (não edite os PNGs à mão). O `AppDelegate` define `NSApp.applicationIconImage` a partir do catálogo: sem isso os alertas mostravam o ícone genérico no macOS 26.
- App **regular com ícone no Dock** (sem `LSUIElement`). Entrada em `App/main.swift` (AppKit puro, sem `App` SwiftUI); como host dos testes o app não abre janelas nem lê as notas reais.
- Tipos puros (`NoteRecord`, `NotePersistence`, `ScreenPlacement`, `NoteColor`) são `nonisolated`; o target de testes não tem isolamento padrão (testes do `NoteStore` usam `@MainActor`).

## Arquitetura
- `Models/`: `NoteRecord` (o que vai para o disco; campos novos devem ser opcionais no `init(from:)`; inclui `isCollapsed` e `bubbleOrigin`, que só é gravado quando o usuário arrasta a bolinha), `StoredRect`, `StoredPoint`, `NotesFile` (com `version`), `NoteColor` (paleta clara/escura).
- `Services/NoteStore.swift`: `NoteModel` (`@Observable`, alterado só pelo store) e `NoteStore` (grava ~0,5 s após a última mudança e ao encerrar; mover, fixar, recolher e mover a bolinha não mudam `updatedAt`, cor muda; a última cor escolhida fica em `UserDefaults` `lastNoteColor` e vale para notas novas). Nos testes use `TemporaryDirectory.makeStore()`, que usa um `UserDefaults` próprio.
- Lixeira: `NoteStore.notes` (na tela) e `NoteStore.trash` (com `deletedAt`, mais recente primeiro) são salvos juntos. `moveToTrash` apaga direto notas em branco; `restore` devolve expandida; só `deletePermanently`/`emptyTrash` removem de vez. `NoteWindowManager.delete` registra o "Desfazer Excluir Nota" no `undoManager` da próxima janela de nota que fica em frente (ou no `appUndoManager`, atendido pelo `undo:` do `AppDelegate` quando não sobra nenhuma janela). `TrashWindowController`/`TrashView`: janela da Lixeira (lista, prévia só de leitura com o `NoteEditorTextView` não editável, confirmações em folha).
- `Services/LoginItem`: "Abrir ao Iniciar Sessão" via `SMAppService.mainApp`, só para cópias em `/Applications` ou `~/Applications` (alerta explicando como instalar; pede aprovação nos Ajustes se preciso).
- `Services/NotePersistence`: `notes.json` atômico; antes de cada gravação copia o atual para `notes.json.bak`. Arquivo ilegível é renomeado para `notes-unreadable-<data>.json` (nunca sobrescrito) e o backup é usado.
- `Windows/`: `NoteWindow` (janela com barra de título transparente e oculta: mantém redimensionamento nativo, cantos, sombra e ⌘`), `NoteWindowController` (uma por nota; ações do menu chegam pela cadeia de responders e o `validateMenuItem` marca alfinete e cor; alfinete = nível `.floating` + `.canJoinAllSpaces`/`.fullScreenAuxiliary`; `NoteHostingView` aceita o primeiro clique; também cuida de recolher/expandir), `BubblePanel`/`BubbleView` (bolinha: `NSPanel` sem borda, não ativa o app, desenhada em AppKit; o `BubbleView` move a janela ele mesmo para separar clique de arraste), `NoteWindowManager` (abre tudo, Recolher/Expandir Todas, reencaixa ao mudar de monitores), `Screens` (telas atuais) e `ScreenPlacement` (cálculos puros: encaixe na tela, cascata, canto da bolinha e expansão pelo lado da tela, ver `Side`).
- `Models/NoteDocument`: parágrafos (`ParagraphKind`: `text`, `bullet`, `todo`, `done`) com trechos (`TextRun`: negrito/itálico). O JSON omite valores padrão. `NoteRecord` grava `document` e também `text` (texto puro, para leitura à mão e compatibilidade); arquivo sem `document` é lido a partir de `text`.
- `Text/`: `TextStyle` (fontes, atributos, atributo `.paragraphKind`, divisão em parágrafos só por "\n", normalização, limpeza do que é colado, desenho dos marcadores), `DocumentConverter` (`NoteDocument` ⇄ texto formatado) e `ListEditing` (regras puras dos comandos de lista), `NoteEditorTextView` (`NSTextView` TextKit 1 via `init(usingTextLayoutManager: false)`).
  - O tipo de cada parágrafo fica no atributo `.paragraphKind` de todos os seus caracteres; a fonte da verdade é o **último caractere** (a quebra de linha, ou o último caractere do parágrafo final). Depois de cada edição de caracteres, o delegate do `NSTextStorage` normaliza os parágrafos tocados (refaz todos os atributos a partir do tipo, mantendo só negrito/itálico).
  - O parágrafo final vazio não tem caractere: o tipo dele fica em `trailingKind` (definido em `shouldChangeText`/`didChangeText` quando uma edição chega ao fim do texto, e pelo Return) e vai para os `typingAttributes` quando o cursor está lá.
  - Marcadores e caixinhas são desenhados no `draw(_:)` do editor, na margem de `TextStyle.listIndent`; o clique na caixinha é tratado no `mouseDown`. Mudanças de tipo usam `shouldChangeText(in:replacementString: nil)` + `didChangeText()`, então entram no Desfazer.
  - ⇧⌘7 também é capturado pela tecla física (`performKeyEquivalent`), porque o caractere de Shift-7 depende do teclado.
- `Views/`: `NoteView` (SwiftUI; recebe `NoteActions` do controller), `NoteHeaderView` (controles ao passar o mouse; escondidos não recebem clique, para não atrapalhar o arraste), `ColorChoiceView`, `NoteTextView` (hospeda o `NoteEditorTextView`; o documento é carregado uma vez e depois só reportado), `WindowDragArea` (faixa do topo que arrasta a janela com `performDrag`).

## Restrições
- Swift 6 estrito, SwiftUI nas views, AppKit nas janelas e no editor. Mínimo macOS 14; APIs do macOS 26 só com `if #available`.
- Sem dependências de terceiros, sem permissões de privacidade, sem processos externos no código do app.
- Orçamento: 0% de CPU parado (sem timers) e < 50 MB com 10 notas abertas. Medido em 05/12/2026 (Debug, 10 notas formatadas, 2 min parado): 0,0% de CPU e 38 MB na coluna "Memória" (`top -stats mem`).
- Interface em português do Brasil; código e comentários em inglês.

## Decisões do usuário
- 05/12/2026: ver a tabela em [docs/PLANO.md](docs/PLANO.md). Desvios do plano: "Excluir nota" é ⇧⌘⌫ (⌘⌫ apaga até o início da linha no texto); as notas são `NSWindow`, não `NSPanel` (painéis ficam fora do ⌘` e do menu Janela).

## Fluxo de trabalho
- Ao fim de cada etapa: compilar sem warnings, rodar os testes, rodar o app com `-debugStoreDirectory`, commit e parar com um resumo (feito, verificado, o que testar à mão). Só seguir depois do OK.
- Na dúvida entre duas interpretações do plano, perguntar antes de implementar.
