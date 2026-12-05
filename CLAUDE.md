# Bilhetes — guia para o Claude

App nativo para macOS de notas adesivas: cada nota é uma janela flutuante que se edita direto na tela.
O plano e a fonte da verdade é [docs/PLANO.md](docs/PLANO.md) (decisões, etapas e questões em aberto).

## Comandos (a partir desta pasta)

```bash
xcodebuild -project Bilhetes.xcodeproj -scheme Bilhetes -configuration Debug -destination 'platform=macOS' -derivedDataPath build build
xcodebuild -project Bilhetes.xcodeproj -scheme Bilhetes -destination 'platform=macOS' -derivedDataPath build test
pkill -x Bilhetes; open build/Build/Products/Debug/Bilhetes.app --args -debugStoreDirectory /caminho/de/teste
/usr/bin/log stream --level debug --predicate 'subsystem == "com.samuelrodrigues.Bilhetes"'
xcrun xcresulttool get test-results tests --path "$(ls -td build/Logs/Test/*.xcresult | head -1)"
```

- Só em Debug: `-debugStoreDirectory <pasta>` usa outra pasta no lugar de `~/Library/Application Support/Bilhetes`. **Use sempre ao testar**, para não mexer nas notas reais do usuário.
- No zsh, `log` é um builtin: use sempre `/usr/bin/log`.
- O `xcodebuild test` não imprime a mensagem das falhas do Swift Testing; leia-as com o `xcresulttool` acima.
- O aviso `appintentsmetadataprocessor ... Metadata extraction skipped` vem da ferramenta, não do código: ignore.
- Posição, nível e título das janelas: `CGWindowListCopyWindowInfo` (camada 3 = `.floating`, 0 = `.normal`).
- Com o controle de apps em segundo plano dá para digitar, usar menus, clicar em alertas e tirar print das notas, mas **não** para arrastar, redimensionar ou passar o mouse por cima (o servidor de janelas só aceita mouse real): isso o usuário testa à mão. Os controles escondidos da faixa do topo também somem da acessibilidade; use o menu Nota.

## Projeto
- `Bilhetes.xcodeproj` escrito à mão (derivado do MacPulse), com pastas sincronizadas: arquivos novos em `Bilhetes/` e `BilhetesTests/` entram nos targets sem editar o `project.pbxproj`. Mude-o só com edições pontuais de build settings; nunca o reescreva. Esquema `Bilhetes` compartilhado, roda os testes.
- Bundle ID `com.samuelrodrigues.Bilhetes` (também subsystem do `os.Logger`). Testes: `com.samuelrodrigues.BilhetesTests`, hospedados no app (`TEST_HOST`).
- `MACOSX_DEPLOYMENT_TARGET = 14.0`, `SWIFT_VERSION = 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES` (importe explicitamente `os`, `CoreGraphics` etc. onde usar), sem App Sandbox / Hardened Runtime, `CODE_SIGN_IDENTITY = "-"`. Ainda sem catálogo de assets (ícone na etapa 5).
- App **regular com ícone no Dock** (sem `LSUIElement`). Entrada em `App/main.swift` (AppKit puro, sem `App` SwiftUI); como host dos testes o app não abre janelas nem lê as notas reais.
- Tipos puros (`NoteRecord`, `NotePersistence`, `ScreenPlacement`, `NoteColor`) são `nonisolated`; o target de testes não tem isolamento padrão (testes do `NoteStore` usam `@MainActor`).

## Arquitetura
- `Models/`: `NoteRecord` (o que vai para o disco; campos novos devem ser opcionais no `init(from:)`), `StoredRect`, `NotesFile` (com `version`), `NoteColor` (paleta clara/escura).
- `Services/NoteStore.swift`: `NoteModel` (`@Observable`, alterado só pelo store) e `NoteStore` (grava ~0,5 s após a última mudança e ao encerrar; mover e fixar não mudam `updatedAt`, cor muda; a última cor escolhida fica em `UserDefaults` `lastNoteColor` e vale para notas novas). Nos testes use `TemporaryDirectory.makeStore()`, que usa um `UserDefaults` próprio.
- `Services/NotePersistence`: `notes.json` atômico; antes de cada gravação copia o atual para `notes.json.bak`. Arquivo ilegível é renomeado para `notes-unreadable-<data>.json` (nunca sobrescrito) e o backup é usado.
- `Windows/`: `NoteWindow` (janela com barra de título transparente e oculta: mantém redimensionamento nativo, cantos, sombra e ⌘`), `NoteWindowController` (uma por nota; ações do menu chegam pela cadeia de responders e o `validateMenuItem` marca alfinete e cor; alfinete = nível `.floating` + `.canJoinAllSpaces`/`.fullScreenAuxiliary`; `NoteHostingView` aceita o primeiro clique), `NoteWindowManager`, `ScreenPlacement` (cálculos puros de posição).
- `Views/`: `NoteView` (SwiftUI; recebe `NoteActions` do controller), `NoteHeaderView` (controles ao passar o mouse; escondidos não recebem clique, para não atrapalhar o arraste), `ColorChoiceView`, `NoteTextView` (`NSTextView` em `NSViewRepresentable`; o texto é posto uma vez e depois só reportado), `WindowDragArea` (faixa do topo que arrasta a janela com `performDrag`).

## Restrições
- Swift 6 estrito, SwiftUI nas views, AppKit nas janelas e no editor. Mínimo macOS 14; APIs do macOS 26 só com `if #available`.
- Sem dependências de terceiros, sem permissões de privacidade, sem processos externos no código do app.
- Orçamento: 0% de CPU parado (sem timers) e < 50 MB com 10 notas abertas.
- Interface em português do Brasil; código e comentários em inglês.

## Decisões do usuário
- 05/12/2026: ver a tabela em [docs/PLANO.md](docs/PLANO.md). Desvios do plano: "Excluir nota" é ⇧⌘⌫ (⌘⌫ apaga até o início da linha no texto); as notas são `NSWindow`, não `NSPanel` (painéis ficam fora do ⌘` e do menu Janela).

## Fluxo de trabalho
- Ao fim de cada etapa: compilar sem warnings, rodar os testes, rodar o app com `-debugStoreDirectory`, commit e parar com um resumo (feito, verificado, o que testar à mão). Só seguir depois do OK.
- Na dúvida entre duas interpretações do plano, perguntar antes de implementar.
