# Bilhetes

Notas adesivas para o Mac: cada nota é uma janelinha colorida que fica na tela, onde você escreve direto. Dá para ter quantas quiser, fixar por cima das outras janelas e recolher cada uma numa bolinha que você arrasta para onde quiser. Feito em Swift 6, SwiftUI e AppKit, sem dependências de terceiros e sem pedir nenhuma permissão de privacidade.

## Como usar

- **Nova nota:** ⌘N, o **+** no topo de uma nota, ou clique no ícone do Dock quando não houver nenhuma.
- **Mover e redimensionar:** arraste pela faixa do topo; redimensione pelas bordas.
- **Controles:** passe o mouse sobre a nota para ver, no topo, o alfinete, a cor, o **+**, o **−** (recolher) e a lixeira.
- **Alfinete** (⌥⌘P): a nota fica por cima de todas as janelas, em todas as mesas e sobre apps em tela cheia. Sem alfinete ela é uma janela comum.
- **Cores:** amarelo, laranja, rosa, roxo, azul, verde e cinza, com versão para o modo escuro. Notas novas usam a última cor escolhida.
- **Recolher** (⌘M ou **−**): a nota vira uma bolinha com a cor dela e a primeira letra do texto. Com o mouse em cima, a bolinha mostra o título e um resumo da nota. Todas as bolinhas ficam juntas, uma embaixo da outra, num canto da tela principal; um clique abre a nota de novo onde ela estava. Para escolher o canto (superior ou inferior, esquerdo ou direito) e o tamanho das bolinhas, use **Bilhetes › Ajustes…** (⌘,) ou clique com o botão direito numa bolinha. Esses ajustes valem só para o Mac em que você os escolheu. **Janela › Recolher Todas** (⌥⌘M) e **Expandir Todas** fazem isso com todas.
- **Formatação:** ⌘B negrito, ⌘I itálico, ⇧⌘7 lista com marcadores, ⇧⌘L checklist, ⇧⌘U marcar item. Clique na caixinha para marcar. Return continua a lista; Return num item vazio sai dela.
- **Apagar:** lixeira no topo ou ⇧⌘⌫ manda a nota para a **Lixeira**, sem perguntar; ⌘Z logo em seguida a traz de volta. Notas em branco são apagadas direto.
- **Lixeira** (Janela › Lixeira, ⌥⌘⌫, ou clique direito no ícone do Dock): lista as notas apagadas com uma prévia. **Recuperar** devolve a nota ao lugar de antes. A Lixeira nunca se esvazia sozinha: uma nota só some de vez com **Apagar Permanentemente…** ou **Esvaziar Lixeira…**, que pedem confirmação.
- **Abrir ao iniciar a sessão:** menu **Bilhetes › Abrir ao Iniciar Sessão** (só na cópia instalada, veja abaixo).

- **Sincronização entre Macs:** pelo iCloud da conta conectada no Mac, sem login no app. Texto, formatação, cor, alfinete e Lixeira aparecem nos seus outros Macs com o Bilhetes instalado (mesmo Apple ID e iCloud ligado). Posição e tamanho das notas ficam separados em cada Mac. Se a mesma nota for editada nos dois antes de sincronizar, fica a edição mais recente e a outra vai para a Lixeira. O estado aparece em **Bilhetes › Sincronização**, que também tem **Sincronizar Agora**.

As notas são gravadas sozinhas, meio segundo depois de cada mudança e ao encerrar o app, em `~/Library/Application Support/Bilhetes/notes.json`. A versão anterior fica em `notes.json.bak`. Se o arquivo estragar, o app o guarda como `notes-unreadable-<data>.json` e abre a cópia anterior.

## Requisitos

- macOS 14 ou mais novo.
- Xcode 26 ou mais novo para compilar (testado com o Xcode 27.2 no macOS 26.6).

## Instalar em outros Macs (sem compilar)

```bash
scripts/distribuir.sh
```

Gera `dist/Bilhetes.zip`: o app assinado com Developer ID e notarizado pela Apple. Copie o zip para qualquer Mac com macOS 14 ou mais novo, descompacte e arraste o Bilhetes para Aplicativos; ele abre sem aviso de segurança. O app não leva notas nem configurações: no Mac novo ele usa o iCloud conectado ali e baixa as notas sozinho. `scripts/distribuir.sh --instalar` também instala a cópia notarizada neste Mac.

## Instalar neste Mac

```bash
scripts/instalar.sh --abrir
```

O script compila em Release, encerra a cópia aberta (que grava as notas ao sair) e instala em `/Applications/Bilhetes.app`, a pasta Aplicativos do Finder (precisa de conta de administrador, sem pedir senha). Rode de novo para instalar uma versão nova; as notas não são tocadas. Se houver uma cópia antiga em `~/Applications`, ela é removida.

## Compilar e rodar para desenvolvimento

```bash
xcodebuild -project Bilhetes.xcodeproj -scheme Bilhetes -configuration Debug -destination 'platform=macOS' -derivedDataPath build build
```

```bash
open build/Build/Products/Debug/Bilhetes.app --args -debugStoreDirectory /tmp/bilhetes-teste
```

Em Debug, `-debugStoreDirectory` usa outra pasta para as notas, sem mexer nas suas. Testes:

```bash
xcodebuild -project Bilhetes.xcodeproj -scheme Bilhetes -destination 'platform=macOS' -derivedDataPath build test
```

O ícone é desenhado por código; para refazê-lo depois de mudar o desenho:

```bash
swift scripts/gerar-icone.swift Bilhetes/Assets.xcassets/AppIcon.appiconset
```

## Diagnóstico

```bash
/usr/bin/log stream --level debug --predicate 'subsystem == "com.samuelrodrigues.Bilhetes"'
```

## Desinstalar

Encerre o app, apague `/Applications/Bilhetes.app` e, se quiser apagar as notas, `~/Library/Application Support/Bilhetes`. Se tiver ativado "Abrir ao Iniciar Sessão", desative antes (ou remova em Ajustes do Sistema › Geral › Itens de Início).

Mais detalhes de projeto em [docs/PLANO.md](docs/PLANO.md) e [CLAUDE.md](CLAUDE.md).
