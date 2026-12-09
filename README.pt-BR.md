[🇺🇸 Read in English](README.md)

# Bilhetes

**Notas adesivas que flutuam no seu Mac.** Cada nota é uma bolinha colorida num canto da tela; um clique abre o card da nota ao lado, onde você escreve direto. As notas sincronizam entre os seus Macs pelo iCloud.

<p align="center"><img src="docs/imagens/bilhetes.png" width="372" alt="Bilhetes: bolinhas coloridas numa coluna com as notas abertas ao lado"></p>

App nativo, feito em Swift, SwiftUI e AppKit, sem dependências de terceiros, sem conta para criar e sem pedir nenhuma permissão de privacidade.

## Baixar

1. Baixe o **Bilhetes.zip** da [última versão](../../releases/latest).
2. Descompacte e arraste o **Bilhetes** para a pasta **Aplicativos**.
3. Abra. O app é assinado e notarizado pela Apple, então abre sem aviso de segurança.

Requer **macOS 14 (Sonoma) ou mais novo**. Para sincronizar entre Macs, basta estar com o iCloud ligado e o mesmo Apple ID em cada um.

## Destaques

- Bolinhas ou mini cards num canto da tela; o grupo inteiro se arrasta para qualquer lugar, em qualquer tela.
- Formatação como no Notas: título, negrito, itálico, sublinhado, listas, checklist, cores, fontes e tamanhos.
- Grupos de notas (Casa, Trabalho…), busca com ⌘F e notas no Spotlight do Mac.
- Atalhos que funcionam em qualquer app: **⌃⌥N** cria uma nota, **⌃⌥B** mostra ou esconde o Bilhetes.
- Não atrapalha: sem o alfinete, se recolhe numa bolinha flutuante quando o mouse sai e abre de novo assim que o mouse encosta nela. Com o alfinete, fica sempre aberto por cima de todas as janelas, em todas as mesas e sobre apps em tela cheia.
- Lixeira com recuperação e ⌘Z.
- Avisa quando sai uma versão nova.
- As notas saem da bolinha e voltam para ela com o efeito gênio, como janelas indo para a Dock.
- Visual Liquid Glass do macOS 26.

## Privacidade

O Bilhetes não coleta nada. As notas ficam no seu Mac (`~/Library/Application Support/Bilhetes`) e no **seu** iCloud privado; ninguém além de você tem acesso a elas, nem o autor do app. Não há análise de uso, anúncios ou servidores próprios.

Uma vez por dia o Bilhetes pergunta ao GitHub se saiu uma versão nova; o pedido leva só a versão do app. Dá para desligar em Ajustes (⌘,); **Bilhetes › Procurar Atualizações…** continua funcionando.

## Como usar

- **Grupos:** cada nota pode estar num grupo (Casa, Trabalho…). O título da barra ("Todos ⌄") escolhe qual grupo este Mac mostra; cada Mac pode mostrar um grupo diferente, e notas sem grupo aparecem só em Todos. Notas novas entram no grupo exibido. Para mudar uma nota de grupo, use a pasta nos controles do card ou o botão direito na bolinha (Mover para o Grupo). Em **Ajustes › Grupos** dá para escolher o grupo, criar, renomear e apagar grupos (apagar não apaga as notas). O grupo de cada nota sincroniza pelo iCloud.
- **Atalhos em qualquer app:** **⌃⌥N** cria uma nota pronta para digitar e **⌃⌥B** mostra ou esconde o Bilhetes, mesmo com outro app na frente (dá para desligar nos Ajustes).
- **Buscar:** **⌘F** ou a lupa da barra abre uma busca no estilo do Spotlight: digite, escolha com ↑ ↓ e Return abre a nota. As notas também aparecem no Spotlight do Mac; clicar num resultado abre a nota.
- **Nova nota:** o botão **+** depois da última bolinha, ⌘N, o **+** no topo de uma nota, ou clique no ícone do Dock quando não houver nenhuma.
- **Bolinhas e cards:** cada nota tem uma bolinha com a cor dela e a primeira letra do texto, numa coluna num canto da tela principal (padrão: superior esquerdo), na ordem em que as notas foram criadas (ou na que você arrumou). Clique numa bolinha para abrir o card da nota na coluna ao lado, na mesma ordem das bolinhas; clique de novo (ou no **−** do card, ou ⌘M) para fechar, e os de baixo sobem. A bolinha de um card aberto fica preenchida com a cor e a letra branca; a de um card fechado fica clara, com contorno e letra na cor. Com o mouse em cima de uma bolinha fechada, ela mostra o título e um resumo da nota. Os cards não se movem; a altura acompanha o texto (até um limite, depois rola) e a largura você ajusta puxando as bordas, guardada neste Mac. Se não couberem na altura da tela, continuam numa segunda coluna.
- **Reordenar:** segure uma bolinha parada por meio segundo; ela cresce um pouco e se solta da fila. Arraste para cima ou para baixo: as outras bolinhas e os cards abertos abrem espaço. Solte para fixar a nova ordem. Os cards abertos seguem sempre a ordem das bolinhas. A ordem fica guardada só neste Mac; notas novas entram no topo.
- **Mover o grupo:** arraste a faixa do topo de qualquer card, qualquer bolinha e todas as bolinhas e os cards abertos vão juntos (não dá para mover uma sozinha). Solte onde quiser, em qualquer tela; perto de uma borda, o grupo gruda nela. Na metade esquerda da tela os cards abrem à direita das bolinhas, na direita abrem à esquerda. De cima para baixo a ordem é sempre a mesma: a barra no topo, as bolinhas logo abaixo e os cards descendo; perto da parte de baixo da tela, o grupo sobe só o necessário para caber. A posição fica guardada neste Mac.
- **Bolinhas ou mini cards:** no menu **Visualizar** (**⌘1** bolinhas, **⌘2** mini cards), em **Ajustes › Notas na coluna › Estilo** ou no botão direito da barra dá para trocar as bolinhas por mini cards: linhas na cor de cada nota, com o título e o começo do texto. A nota aberta ganha uma borda na cor dela; a setinha › abre o card e ‹ fecha.
- **Canto e tamanho:** **Bilhetes › Ajustes…** (⌘,) ou botão direito numa bolinha. Escolher um canto leva o grupo de volta para ele. Valem só para o Mac em que você os escolheu.
- **Controles:** passe o mouse sobre a nota para ver, no topo, a cor, o **+**, o **−** (fechar o card) e a lixeira.
- **Barra do grupo:** em cima da coluna de bolinhas e, com cards abertos, da largura do grupo todo (bolinhas + cards), para ficar fácil de arrastar. O botão vermelho fecha todos os cards (ficam as bolinhas); o amarelo minimiza o Bilhetes numa bolinha só, com o número de notas (clique nela para trazer tudo de volta). Sem o alfinete, o Bilhetes também se recolhe nessa bolinha sozinho, cerca de 1 s depois que o mouse sai da área dele, e abre de novo assim que o mouse encosta na bolinha; a bolinha fica sempre por cima de todas as janelas. O alfinete mantém o app sempre aberto, em todas as mesas e sobre apps em tela cheia (⌥⌘P, ou Janela › Manter Bilhetes por Cima). Arrastar a barra move o grupo. Ao criar uma nota com o grupo minimizado, ele volta.
- **Cores:** amarelo, laranja, rosa, roxo, azul, verde e cinza. O Bilhetes fica sempre no modo claro, mesmo com o Mac no escuro. Notas novas usam a última cor escolhida.
- **Janela › Fechar Todas** (⌥⌘M) e **Abrir Todas** fazem isso com todos os cards.
- **Título:** a primeira linha da nota aparece grande e em negrito, como no Notas (se ela for uma lista, não).
- **Links:** endereços de site e e-mails viram links sozinhos (sublinhados, na cor de link); um clique abre no navegador ou no app de e-mail.
- **Formatação:** o botão **Aa** nos controles do card abre um painel como o do Notas: negrito, itálico, sublinhado, lista com marcadores, checklist, **cor do texto** (automática e mais seis), **tamanho** (Pequeno, Normal, Grande, Enorme) e **fonte** (Sistema, Serifada, Arredondada, Monoespaçada, Manuscrita). Também pelo menu Formatar: ⌘B negrito, ⌘I itálico, ⌘U sublinhado, ⇧⌘7 lista, ⇧⌘L checklist, ⇧⌘U marcar item, ⌘+ aumentar e ⌘− diminuir o texto, Cor do Texto ▸, Fonte ▸ e Tamanho ▸. Clique na caixinha para marcar. Return continua a lista; Return num item vazio sai dela. Sem nada selecionado, a escolha vale para o que você digitar em seguida.
- **Apagar:** lixeira no topo ou ⇧⌘⌫ manda a nota para a **Lixeira**, sem perguntar; ⌘Z logo em seguida a traz de volta. Notas em branco são apagadas direto.
- **Lixeira** (Janela › Lixeira, ⌥⌘⌫, ou clique direito no ícone do Dock): lista as notas apagadas com uma prévia. **Recuperar** devolve a nota ao lugar de antes. A Lixeira nunca se esvazia sozinha: uma nota só some de vez com **Apagar Permanentemente…** ou **Esvaziar Lixeira…**, que pedem confirmação.
- **Abrir ao iniciar a sessão:** menu **Bilhetes › Abrir ao Iniciar Sessão** (só na cópia instalada, veja abaixo).

- **Sincronização entre Macs:** pelo iCloud da conta conectada no Mac, sem login no app. Texto, formatação, cor e Lixeira aparecem nos seus outros Macs com o Bilhetes instalado (mesmo Apple ID e iCloud ligado). Posição e tamanho das notas ficam separados em cada Mac. Se a mesma nota for editada nos dois antes de sincronizar, fica a edição mais recente e a outra vai para a Lixeira. O estado aparece em **Bilhetes › Sincronização**, que também tem **Sincronizar Agora**.

As notas são gravadas sozinhas, meio segundo depois de cada mudança e ao encerrar o app, em `~/Library/Application Support/Bilhetes/notes.json`. A versão anterior fica em `notes.json.bak`. Se o arquivo estragar, o app o guarda como `notes-unreadable-<data>.json` e abre a cópia anterior.

## Compilar a partir do código

Precisa do **Xcode 26 ou mais novo** (testado com o Xcode 27.2 no macOS 26.6).

A sincronização usa o container do iCloud `iCloud.com.samuelrodrigues.Bilhetes`, que pertence ao time de desenvolvedor do autor. Para compilar a sua própria cópia, escolha o seu time em **Signing & Capabilities** no Xcode e troque o bundle ID e o container (em `Config/Bilhetes.entitlements` e em `CloudProbe.containerIdentifier`) por identificadores seus, ou rode sem sincronização: com `-debugStoreDirectory` (abaixo) ela fica desligada.

### Desenvolvimento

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

### Para o mantenedor

`scripts/instalar.sh --abrir` compila em Release e instala em `/Applications` deste Mac. `scripts/distribuir.sh` gera `dist/Bilhetes.zip`, assinado com Developer ID e notarizado pela Apple (usa a conta da Apple conectada no Xcode); é esse zip que vai para a release. `scripts/publicar.sh` envia o código, cria a tag `vX.Y` e a release no GitHub com esse zip e as notas de `docs/novidades/X.Y.md` (precisa do `gh` com login feito).

## Diagnóstico

```bash
/usr/bin/log stream --level debug --predicate 'subsystem == "com.samuelrodrigues.Bilhetes"'
```

## Desinstalar

Encerre o app, apague `/Applications/Bilhetes.app` e, se quiser apagar as notas, `~/Library/Application Support/Bilhetes`. Se tiver ativado "Abrir ao Iniciar Sessão", desative antes (ou remova em Ajustes do Sistema › Geral › Itens de Início).

## Licença

[MIT](LICENSE). O nome "Bilhetes" e o ícone não fazem parte da licença.

Mais detalhes de projeto em [docs/PLANO.md](docs/PLANO.md) e [CLAUDE.md](CLAUDE.md).
