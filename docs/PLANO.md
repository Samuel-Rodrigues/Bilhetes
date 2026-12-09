# Bilhetes — plano

App nativo para macOS de notas adesivas: cada nota é uma janelinha flutuante na tela, que você edita direto, arrasta, redimensiona, fixa por cima das outras janelas e recolhe para uma bolinha colorida.

> Nome provisório: **Bilhetes** (evitei "Post-it", que é marca registrada da 3M). Dá para trocar antes da etapa 1.

## Decisões já tomadas (05/12/2026)

| Tema | Decisão |
|---|---|
| Tipo | Janelas flutuantes próprias (`NSWindow` com barra de título oculta), não WidgetKit: widget nativo não aceita digitação. |
| Camada | Para o app inteiro (decisão de 08/12/2026): "Manter Bilhetes por Cima" põe todos os cards e bolinhas em `.floating`; sem isso, janelas normais. |
| Minimizar | A nota vira uma **bolinha flutuante** com a cor dela, que pode ser arrastada; clique expande de volta. |
| V1 | Cores por nota e formatação básica (negrito, itálico, lista com marcador, checklist). |
| Fora da V1 | Ícone na barra de menus, atalho global, sincronização via iCloud. |

## Base técnica (igual ao MacPulse)

- Swift 6 com concorrência estrita, SwiftUI nas views, AppKit nas janelas e no editor de texto. Mínimo macOS 14; APIs do macOS 26 só com `if #available` e alternativa.
- `Bilhetes.xcodeproj` escrito à mão, com pastas sincronizadas; esquema compartilhado; testes com Swift Testing.
- `MACOSX_DEPLOYMENT_TARGET = 14.0`, `SWIFT_VERSION = 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, sem App Sandbox / Hardened Runtime, assinatura local (`CODE_SIGN_IDENTITY = "-"`).
- Bundle ID `com.samuelrodrigues.Bilhetes` (também subsystem do `os.Logger`).
- Sem dependências de terceiros. Interface em português do Brasil; código e comentários em inglês.
- **App com ícone no Dock** (não `LSUIElement`), já que não haverá ícone na barra de menus: é por ele e pelo menu principal que se cria nota e se mostram as notas. Fechar/recolher todas as notas não encerra o app.

## Comportamento

### Nota expandida
- Janela sem moldura, cantos arredondados, sombra leve, fundo na cor da nota. Desde 08/12/2026 é um card fixo (ver "Bolinhas e cards").
- A faixa do topo mostra os controles só com o mouse em cima: **cor** (popover com as 7 cores), **fechar** (fica só a bolinha), **+** (nova nota ao lado) e **excluir**. Os botões funcionam no primeiro clique, mesmo com a nota em segundo plano.
- Excluir manda a nota para a Lixeira, sem confirmação (ver "Lixeira").
- Clicar na nota a ativa para digitar (painel que pode virar `key`), sem trazer as outras notas junto.

### Bolinhas e cards (decisão de 08/12/2026, substitui a nota solta na tela e as bolinhas só das recolhidas)
- **Toda nota tem uma bolinha**, aberta ou fechada: círculo com a cor da nota e a inicial da primeira palavra, numa coluna num canto da tela principal (a da barra de menus), na ordem de criação ou na que o usuário arrumou. Tamanho Pequeno/Médio/Grande (44/52/60 pt; padrão Médio; antes eram 40 pt, pequeno demais).
- **Card:** clicar numa bolinha abre o card da nota na coluna ao lado das bolinhas, na posição correspondente à da bolinha (os cards abertos seguem a ordem das bolinhas). Clicar de novo, o **−** do card ou ⌘M fecham o card; os de baixo sobem com animação. A bolinha de um card aberto tem um anel.
- **Cards fixos:** não se movem. Cada card tem o seu tamanho (novo: 240×220 pt; mínimo 180×120, largura máxima 640), alterado puxando as bordas. O tamanho fica salvo só neste Mac (não sincroniza) e volta ao fechar e abrir o card, ou o app. Decisão de 08/12/2026. Os cards se alinham pelo lado das bolinhas; durante o redimensionamento os seguintes acompanham e, ao soltar, o card se encaixa no lugar. Cards que não cabem na altura da tela começam uma nova coluna, mais para o meio.
- **Botão + (decisão de 08/12/2026):** depois da última bolinha, um círculo de vidro neutro do tamanho de uma bolinha com um +; clique cria uma nota, arrastar move o grupo, botão direito mostra o menu do grupo. Some com o grupo minimizado.
- **Nota nova** (⌘N, **+**) ganha bolinha no **topo** da coluna e abre o card no topo da pilha, pronta para digitar (decisão de 08/12/2026; antes ia para o fim). Nota nova vinda do outro Mac também entra no topo; nota restaurada da Lixeira volta ao lugar dela.
- **Canto (Ajustes):** superior/inferior, esquerdo/direito; padrão superior esquerdo. Nos cantos da direita tudo se espelha (bolinhas na borda, cards à esquerda); nos de baixo tudo começa embaixo e sobe. 12 pt das bordas da área útil (fora da barra de menus e do Dock), 10 pt entre bolinhas e entre cards, 12 pt entre as colunas. Bolinhas demais para a altura continuam numa segunda coluna e empurram os cards para dentro.
- **Reordenar (decisão de 08/12/2026):** segurar uma bolinha parada por 0,45 s a "levanta" (cresce ~18%, fica por cima de tudo, vibração no trackpad); arrastar então a leva para a vaga mais próxima, e as outras bolinhas e os cards abertos abrem espaço ao vivo. Soltar grava a nova ordem. Arrastar sem segurar continua movendo o grupo. Os cards abertos seguem sempre a ordem das bolinhas (substitui "o card aberto vai para o fim da pilha"). A ordem (`sortIndex`) fica só neste Mac; notas novas entram no fim; nota restaurada volta ao lugar dela.
- **Mover o grupo (decisão de 08/12/2026):** arrastar qualquer bolinha, a barra, o + ou a faixa do topo de qualquer card (mais de 3 pt) move todas as bolinhas e os cards abertos juntos; não dá para mover uma sozinha. Ao soltar, o grupo fica onde foi solto (em qualquer tela), mantido dentro da tela, e gruda numa borda se ficar a menos de 32 pt dela. A posição é o canto externo da primeira bolinha (`anchor`), guardada em `UserDefaults` deste Mac. Para os lados, o grupo cresce para o meio da tela (metade esquerda → cards à direita, e o contrário). Na vertical, desde 08/12/2026 a ordem é sempre de cima para baixo (barra, bolinhas, cards), em qualquer altura da tela; o `anchor` é o topo do grupo, e perto da parte de baixo (ou num canto inferior escolhido nos Ajustes) o grupo sobe só o necessário para caber acima da borda. Soltar exatamente num canto da tela principal, ou escolher um canto nos Ajustes ou no botão direito, volta ao modo de canto. Se a tela do grupo sumir, ele vai para a tela principal.
- Com o mouse parado (~0,15 s) numa bolinha **fechada**, ela cresce para o meio da tela e vira uma pílula com o título e um resumo (linhas seguintes separadas por " · "). Nas abertas não, o card já está à vista.
- Botão direito na bolinha: Abrir/Fechar Nota, Posição das Bolinhas (4 cantos), Tamanho das Bolinhas, Ajustes….
- **Ajustes… (⌘,):** desenho da tela em que se clica no canto, e o tamanho. Vale na hora, com animação. Canto e tamanho ficam em `UserDefaults` deste Mac e não sincronizam.
- **Barra do grupo (decisão de 08/12/2026):** (os botões de bolinhas/mini cards saíram da barra em 08/12/2026, para caber o nome do grupo; seguem no menu Visualizar, ⌘1/⌘2, nos Ajustes e no botão direito) cápsula de 26 pt de altura no início do grupo (no `anchor`), na largura das bolinhas mais os cards abertos (mínimo 66 pt), para facilitar arrastar; bolinhas e cards começam abaixo dela. Vermelho: fecha todos os cards. Amarelo: minimiza o grupo, que vira uma bolinha só no `anchor`, com o número de notas; clique nela traz tudo de volta como estava (criar, restaurar ou receber uma nota nova também traz). Alfinete: "Manter Bilhetes por Cima" para o app inteiro (substitui o alfinete por nota; o campo `isPinned` continua no iCloud, sem uso). Com o mouse em cima, ✕ e − aparecem nos botões como no Mac. Arrastar a barra move o grupo; botão direito mostra o menu de posição, tamanho e Ajustes. Minimizado e "por cima" ficam em `UserDefaults` deste Mac.
- A bolinha não ativa o app e não entra no ⌘` nem no menu Janela.
- Se um monitor for conectado, desconectado ou reorganizado, tudo se realinha na tela principal.

### Visual (decisão de 08/12/2026: cara de macOS 26, Liquid Glass)
- **Sempre modo claro (decisão de 08/12/2026):** o app não tem modo escuro; `NSApp.appearance = .aqua` no início, mesmo com o Mac no escuro. As variantes escuras das cores continuam no código, sem uso.
- **Barra do grupo e bolinhas em Liquid Glass** (`NSGlassEffectView` no macOS 26+; antes, material desfocado `.popover`). A barra tem 30 pt de altura, os botões vermelho e amarelo do tamanho e espaçamento dos de janela do Mac (12 pt, 8 pt), o alfinete na ponta direita (realçado com a cor de destaque quando ligado, círculo suave ao passar o mouse) e o nome "Bilhetes" no meio quando há espaço.
- **Efeito gênio (decisão de 08/12/2026):** abrir um card, ou criar uma nota, faz ele sair da bolinha/mini card como o gênio da Dock; fechar (clique, −, ⌘M, Fechar Todas) faz ele voltar para ela. 0,24 s, desligado com "Reduzir movimento" do macOS.
- **Prévia ao passar o mouse (decisão de 08/12/2026):** instantânea, sem espera; a bolinha fechada se alarga em 0,12 s (o mini card já mostra título e corpo).
- **Bolinhas (revisto em 08/12/2026):** como os ícones de lista do Lembretes: cor do sistema (`NoteColor.accent`, viva) sobre o vidro, inicial branca em SF Rounded com sombra leve; nota vazia mostra um lápis. Na pílula do resumo só a ponta redonda é colorida; título e resumo ficam no vidro neutro. Aberta × fechada (revisto em 08/12/2026, o anel azul era discreto demais): card aberto = bolinha cheia na cor, letra branca; card fechado = bolinha clara (um toque da cor sobre o vidro), contorno fino e letra num tom escuro da cor (`NoteColor.ink`), como botão selecionado × não selecionado no Mac; troca com fade curto. A pílula do resumo também é de vidro.
- **Grupo minimizado:** bolinha de vidro com o símbolo de notas e o número de notas.
- **Cards (revisto em 08/12/2026):** fundo como app de notas nativo: pastel limpo no modo claro (como o Stickies) e, no escuro, cinza-escuro com só um toque da cor (a cor escura cheia ficava pesada). No topo, à esquerda, um ponto na cor da nota e quando foi editada ("Hoje, 10:24", "Ontem, 18:02", "3 de nov., 09:05"), como o Notas mostra a data. Controles (paleta multicolor, +, −, lixeira) numa cápsula de vidro flutuante no canto superior direito, que aparece com o mouse em cima (mola curta); botões com círculo de realce ao passar o mouse. Texto com mais margem.
- **Título (decisão de 08/12/2026):** a primeira linha, quando é texto (não lista), aparece como título, 19 pt em negrito, como no Notas. É só aparência: o documento salvo e sincronizado não muda. Negrito posto pelo usuário no título aparece mais pesado que o título, para continuar sendo guardado.
- **Formatação ampliada (decisão de 08/12/2026):** além de negrito e itálico, sublinhado (⌘U), cor do texto (automática, vermelho, laranja, verde, azul, roxo, cinza, tons legíveis nos fundos pastel) tamanho (Pequeno 0,85×, Normal, Grande 1,3×, Enorme 1,7×, relativo ao texto ou ao título; ⌘+/⌘− e Tamanho ▸) e fonte (Sistema, Serifada/New York, Arredondada/SF Rounded, Monoespaçada/SF Mono, Manuscrita/Noteworthy, a do Stickies). Botão **Aa** nos controles do card abre um painel como o do Notas (B I U, listas, cores, fontes); menu Formatar com Sublinhado, Cor do Texto ▸, Fonte ▸. Fica no documento (`TextRun` ganhou `underline`, `color`, `font`, gravados só quando diferentes do padrão), então sincroniza sem mudar o esquema do CloudKit; uma versão antiga que editar a nota perde essas três.
- **Links (decisão de 08/12/2026):** sites e e-mails viram links automaticamente (`NSDataDetector`), na cor de link, sublinhados, com cursor de mãozinha; um clique abre. Só aparência: o documento salvo e sincronizado guarda só o texto.
- **Ajustes:** formulário agrupado como os Ajustes do Sistema (Posição, Bolinhas, Manter por cima).

### Bolinhas ou mini cards (decisão de 08/12/2026)
- Ajuste por Mac (`BubbleSettings.style`): **Bolinhas** (padrão) ou **Mini cards**, em Ajustes › Notas na coluna › Estilo, no botão direito da barra/bolinha (Estilo ▸) nos dois botões de visualização da barra, à esquerda da lupa, como os do Finder (grade = bolinhas, lista = mini cards; o atual numa pílula branca) e no menu Visualizar (Como Bolinhas ⌘1, Como Mini Cards ⌘2). (Um botão abaixo do + foi testado e trocado por este, mais limpo.)
- Mini card (revisto várias vezes em 08/12/2026; quadradinhos foram testados e trocados de volta por linhas): linha arredondada (raio 12) de 164/186/208 pt de largura (Pequeno/Médio/Grande) e 4,5 vezes mais larga que alta (36/41/46 pt; versões mais altas ficaram altas demais), sempre no pastel da nota, aberta ou fechada (decisão de 08/12/2026), 5 pt de espaço entre elas (as bolinhas seguem com 10), com o ponto na cor da nota, o título em negrito na 1ª linha e o começo do corpo na 2ª ("Nenhum texto adicional" se não houver), cada uma cortada com "…". Aberta: cheia, com contorno de 2 pt na cor da nota; fechada: sem borda e esmaecida (50% em direção ao branco, decisão de 08/12/2026, a borda sozinha não deixava claro o que estava aberto). Uma seta discreta na ponta direita mostra o que o clique faz: › abre o card (para o lado onde ele aparece), ‹ fecha; espelhada quando os cards abrem à esquerda. Sem prévia ao passar o mouse (a linha já mostra tudo). O + vira "+ Nova nota" (decisão de 08/12/2026): cápsula do mesmo vidro da barra, 32 pt de altura, texto cinza, mais discreta que as notas; o app não tem fundo geral, cada peça tem o seu (um contorno tracejado sem vidro sumia em mesas escuras). A opção de abrir a nota dentro do próprio mini card foi descartada: com várias notas abertas a coluna ficava confusa.
- Card com só o título: "Escreva algo…" em cinza na linha de baixo (some ao dar Return); o card cresce para caber. O topo do card mostra "· grupo" só quando o grupo exibido é Todos.
- Sempre claro também sobre janelas escuras: o vidro fica fixo no visual claro e tem uma base branca translúcida por baixo do que é desenhado (antes ficava escuro sobre fundo escuro, com texto escuro).

### Grupos (decisões de 08/12/2026)
- Cada nota tem um grupo opcional (`group`, nome livre, comparado sem maiúsculas/acentos). O grupo **sincroniza** (campo novo `group` no registro `Note` do CloudKit, publicado em produção em 08/12/2026 pelo painel do CloudKit, só com o campo e seus 3 índices; o esquema de produção só ganha campos). Mudar de grupo atualiza `changedAt`, não `updatedAt`.
- **Grupo exibido é de cada Mac** (`BubbleSettings.visibleGroup`, `nil` = Todos, o padrão). Só as notas do grupo exibido ficam na tela (bolinhas, cards, contagem do grupo minimizado); notas sem grupo aparecem só em Todos. Nota nova entra no grupo exibido. Reordenar dentro de um grupo não mexe na posição das notas de outros grupos.
- **No app:** o título da barra é um botão de menu ("Todos ⌄"): Todos, os grupos, Novo Grupo…, Gerenciar Grupos…. Mudar a nota de grupo: botão de pasta nos controles do card (cheia quando tem grupo) ou "Mover para o Grupo ▸" no botão direito da bolinha. O topo do card mostra "data · grupo".
- **Ajustes › Grupos:** escolher o grupo deste Mac, lista com quantidade de notas, Renomear… (vale em todos os Macs), Apagar… (pede confirmação; as notas ficam sem grupo), Novo Grupo…. Um grupo criado sem notas fica guardado só neste Mac (`localGroups`) até alguma nota entrar nele.
- **Busca e Spotlight:** a busca mostra o grupo de cada nota; abrir uma nota de outro grupo passa este Mac para o grupo dela. O Spotlight indexa o grupo como palavra-chave.

### Atalhos, altura automática e busca (decisões de 08/12/2026)
- **Atalhos em qualquer app:** ⌃⌥N cria uma nota pronta para digitar; ⌃⌥B minimiza o grupo ou o traz de volta na frente. Carbon hot keys (sem pedir permissão); se outro app já usa a combinação, só aquela fica sem funcionar. Ligados por padrão, com chave nos Ajustes (seção Atalhos).
- **Card do tamanho do texto:** a altura segue o texto (cabeçalho + texto + 14 pt), entre 80 e 480 pt; acima disso o texto rola. Só a largura se ajusta puxando a borda (guardada por nota). Nota nova começa com 96 pt.
- **Busca (⌘F, Editar › Buscar Notas…, ou a lupa da barra):** painel de vidro no estilo do Spotlight, perto do topo da tela onde está o ponteiro (desde 08/12/2026; antes, sempre a principal), e painel não ativador, para aparecer também sobre app em tela cheia. Todas as palavras, em qualquer ordem, sem diferenciar maiúsculas nem acentos; vazia lista todas, da mais recente para a mais antiga. ↑ ↓ escolhem, Return abre o card pronto para digitar, Esc fecha; clicar em outra janela do Bilhetes ou em outro app também fecha.
- **Spotlight do Mac:** título, texto e datas de cada nota (sem as da Lixeira e as vazias) vão para o índice do Spotlight alguns segundos depois de cada gravação; clicar num resultado abre o card. Desligado com `-debugStoreDirectory`, para notas de teste nunca chegarem ao Spotlight real.

### Lixeira (decisões de 05/12/2026)
- Apagar uma nota (lixeira no topo, ⇧⌘⌫ "Mover para a Lixeira") a manda para a Lixeira **sem confirmação**; ⌘Z logo em seguida a traz de volta ("Desfazer Excluir Nota").
- Notas vazias (só espaços) não vão para a Lixeira: são apagadas direto.
- A Lixeira **nunca apaga sozinha**. Uma nota só some de vez quando você a apaga na Lixeira ("Apagar Permanentemente…", ou ⌫ na lista) ou usa "Esvaziar Lixeira…", ambos com confirmação.
- Janela Lixeira (Janela › Lixeira, ⌥⌘⌫, ou o menu do ícone no Dock): lista da mais recente para a mais antiga (cor, primeira linha, quando foi apagada) e prévia só de leitura da selecionada, com formatação. "Recuperar" devolve a nota expandida, no lugar e com a cor e o alfinete de antes (ajustada à tela, se aquela tela sumiu).
- As notas da Lixeira ficam no mesmo `notes.json`, com `deletedAt`.

### Cores
Amarelo (padrão), laranja, rosa, roxo, azul, verde, cinza, cada uma com variante para o modo escuro. Nova nota usa a última cor escolhida.

### Formatação
- ⌘B negrito, ⌘I itálico, ⇧⌘7 lista com marcador, ⇧⌘L checklist, ⇧⌘U marcar/desmarcar item (mesmos atalhos do app Notas). Os comandos de lista valem para todos os parágrafos selecionados; repetir o comando tira a lista.
- Return continua a lista (item novo de checklist nasce desmarcado); Return num item vazio sai da lista; Backspace no início de um item tira o marcador antes de juntar as linhas. Clique na caixinha marca/desmarca (item marcado fica riscado e esmaecido, caixinha na cor de destaque do sistema).
- Colar e arrastar texto trazem só o texto (mantendo negrito/itálico), sem fontes, cores e imagens de fora; o texto colado entra no tipo do item onde caiu.
- Limitação conhecida: as caixinhas não aparecem para o VoiceOver (ele lê só o texto).

### Menu principal
- **Arquivo:** Nova nota (⌘N), Mover para a Lixeira (⇧⌘⌫; ⌘⌫ fica com o texto, onde apaga até o início da linha).
- **Nota:** Cor ▸ (com a cor atual marcada). **Janela** também tem Manter Bilhetes por Cima (⌥⌘P) e Minimizar/Mostrar Bilhetes.
- **Formatar:** Negrito (⌘B), Itálico (⌘I), Lista com Marcadores (⇧⌘7), Checklist (⇧⌘L), Marcar Item (⇧⌘U).
- **Janela:** Fechar Nota (⌘M), Fechar Todas (⌥⌘M), Abrir Todas, Trazer Todas para a Frente (notas e bolinhas), Lixeira (⌥⌘⌫), e a lista das notas expandidas pela primeira linha (do AppKit). Escolher nessa lista uma nota que acabou de ser recolhida a mostra expandida.
- **App:** Abrir ao Iniciar Sessão (`SMAppService.mainApp`; só na cópia instalada em Aplicativos, senão explica como instalar).
- Clicar no ícone do Dock sem nenhuma nota visível traz todas para frente; sem nenhuma nota, cria uma.

### Telas e Spaces
- A posição é salva junto com a tela em que a nota está. Se aquela tela não existir mais ao abrir, a nota vai para a tela principal, dentro da área visível.
- Com "Manter Bilhetes por Cima", tudo aparece em todas as mesas (Spaces); sem isso, fica na mesa onde está.

## Sincronização entre Macs via CloudKit (decisões de 07/12/2026)

O usuário escolheu CloudKit (opção 2) em vez de uma pasta no iCloud Drive. Sem login no app: vale a conta do iCloud conectada em cada Mac (mesmo Apple ID e iCloud ligado nos dois).

- **Assinatura:** o app deixa de ser assinado só localmente e passa a usar o time pago individual `UD9LSJAYDC` (Apple Development, assinatura automática), com o container `iCloud.com.samuelrodrigues.Bilhetes` e push. O Xcode registrou este Mac no time e criou App ID, container (permanente) e perfil, com autorização do usuário. Cada Mac que for rodar o app precisa estar registrado no time; isso acontece ao compilar nele com `scripts/instalar.sh`. Ambiente do CloudKit: Development (os dois Macs usam builds de desenvolvimento).
- **O que sincroniza:** texto e formatação, cor, Lixeira (apagar, recuperar, apagar de vez, esvaziar).
- **O que fica em cada Mac:** altura do card, card aberto/fechado e sua ordem, canto e tamanho das bolinhas (as telas são diferentes). Nota nova vinda do outro Mac ganha bolinha e abre o card no topo.
- **Conflito** (mesma nota editada nos dois Macs antes de sincronizar): fica a versão editada por último; a outra, se o texto for diferente, vira uma nota na Lixeira, para nada se perder.
- **Nota nova no outro Mac (07/12/2026):** o card sobe assim que é criado, mesmo vazio, e no outro Mac abre na frente das janelas mesmo com o Bilhetes em segundo plano (sem tirar o foco do app em uso).
- **Nota aberta mudada no outro Mac:** o texto é atualizado na tela, exceto se você estiver digitando nela naquele momento (aí a sua edição, mais nova, prevalece).
- **Sem internet:** as mudanças ficam na fila e vão quando a conexão voltar.
- **Conta:** sair do iCloud ou trocar de conta nunca apaga notas locais; o app só para de sincronizar e mostra isso no menu.
- **Menu:** Bilhetes › Sincronização mostra o estado (ativa, sem conta do iCloud, erro) e tem "Sincronizar Agora".

**Distribuição para qualquer Mac (decisão de 07/12/2026):** o usuário quer copiar o mesmo app para qualquer MacBook, sem compilar em cada um. O app instalado/distribuído é assinado com **Developer ID** (perfil de distribuição direta, vale para qualquer Mac), com hardened runtime e notarização, e usa o CloudKit de **produção**; builds de teste continuam no ambiente de desenvolvimento. Cada pessoa usa o iCloud conectado no próprio Mac (banco privado dela); sem conta, o app funciona só local. A estrutura do registro `Note` foi publicada em produção pelo CloudKit Console e daqui para frente **só pode ganhar campos** (nunca remover ou mudar o tipo de um campo existente).

Etapas da distribuição: (D1) Developer ID, hardened runtime, estado de sincronização por ambiente — feita; (D2) publicar o esquema em produção — feita em 07/12/2026 pelo CloudKit Console (tipo `Note`, 8 campos, 19 índices, papéis padrão), app de produção instalado aqui e sincronizando; (D3) notarização e `scripts/distribuir.sh` gerando um zip para qualquer Mac — feita em 07/12/2026 (notarização pela conta do Xcode, sem senha à parte; ~40 s). Num Mac sem notas, a nota em branco só é criada depois da primeira sincronização (no máximo 8 s), se o iCloud também não trouxer nenhuma.

Etapas:
1. **Assinatura e iCloud** (feita em 07/12/2026): time, entitlements em `Config/Bilhetes.entitlements`, container e push funcionando; `Bilhetes --cloud-check` testa a conta e o container sem abrir janelas.
2. **Sincronização** (feita em 07/12/2026; testada com duas pastas na zona de teste: nota nova, cor, texto, conflito com cópia na Lixeira e atualização do editor aberto) com `CKSyncEngine` (macOS 14+): zona própria no banco privado, um registro `Note` por nota (id = UUID da nota), estado do motor e metadados dos registros salvos em Application Support; aplicar mudanças remotas nas janelas abertas; conflitos; indicador no menu. Testes do mapeamento nota ⇄ registro e da regra de conflito.
3. **Dois Macs:** levar o projeto para o outro MacBook (o repositório ainda não tem remoto), instalar lá e testar criar, editar, apagar, recuperar e conflito.

## Arquitetura

```
Bilhetes/
  App/        BilhetesApp (main), AppDelegate, MainMenu
  Models/     Note, NoteColor, NoteState, NoteDocument (parágrafos e trechos)
  Services/   NoteStore (@Observable), NotePersistence (JSON em disco), LoginItem
  Text/       DocumentConverter (NoteDocument ⇄ NSAttributedString), ListEditing, ChecklistAttachment
  Windows/    NoteWindowController, NotePanel, BubblePanel, ScreenPlacement
  Views/      NoteView, NoteHeaderView, BubbleView, ColorPicker, RichTextView (NSViewRepresentable)
BilhetesTests/
```

- **Modelo próprio para o conteúdo**, não RTF: `NoteDocument` = lista de parágrafos (`texto`, `marcador`, `checklist(marcado)`), cada um com trechos (`texto`, `negrito`, `itálico`). É `Codable`, testável e não perde as caixinhas da checklist (RTF não guarda anexos personalizados).
- **Editor:** `NSTextView` com TextKit 1 dentro de um `NSViewRepresentable`. O `TextEditor` do SwiftUI no macOS 14 não tem texto formatado, e anexos clicáveis (caixinhas) são mais simples e estáveis no TextKit 1.
- **Janelas:** um `NoteWindowController` por nota, alternando entre a janela da nota e a da bolinha. Nível `.floating` ou `.normal` conforme o alfinete.
- **Persistência:** `~/Library/Application Support/Bilhetes/notes.json`, gravação atômica com espera de ~0,5 s após a última mudança, gravação ao encerrar e cópia da versão anterior (`notes.json.bak`). Por nota: id, datas, cor, alfinete, estado (expandida/bolinha), quadro expandido, origem da bolinha, tela, documento.
- **Cálculos puros separados** (posição na tela, conversão do documento, regras de lista) para testes sem janela.

## Orçamento

- 0% de CPU parado (sem timers; nada roda sem interação além da gravação após editar).
- < 50 MB na coluna "Memória" do Monitor de Atividade com 10 notas abertas.

## Etapas

Ao fim de cada uma: compilar sem warnings, rodar os testes, commit e parar com um resumo (feito, verificado, o que testar à mão). Só seguir depois do seu OK.

1. **Esqueleto.** Projeto Xcode, app no Dock com menu principal, ⌘N cria nota com texto simples numa janela própria, mover/redimensionar, salvar e restaurar notas e posições. Testes da persistência.
2. **Aparência e controles.** Faixa do topo com controles ao passar o mouse, cores e modo escuro, alfinete (nível da janela), excluir com confirmação, menu Janela com a lista de notas.
3. **Bolinha.** Recolher/expandir, arrastar × clicar, posições separadas, Recolher/Expandir todas, ajuste à tela e vários monitores. Testes de posicionamento.
4. **Formatação.** `NoteDocument` e conversor, negrito/itálico, lista com marcador, checklist clicável, regras do Return, colar texto limpo. Testes de ida e volta do conversor e das regras de lista.
5. **Acabamento.** Abrir ao iniciar sessão, ícone do app (desenhado por `scripts/gerar-icone.swift`), `scripts/instalar.sh` (compila em Release e copia para `/Applications`, sem `sudo`; decisão de 05/12/2026: `/Applications` em vez de `~/Applications`, para aparecer em Aplicativos no Finder), README e CLAUDE.md, medição de CPU e memória.

## Publicação no GitHub (decisões de 08/12/2026)

- **Onde:** repositório público no GitHub, com o app notarizado na aba Releases (como o Reactotron). Sem Mac App Store por enquanto.
- **Nome:** continua **Bilhetes** ("Post-it" é marca da 3M). Bundle ID e container do iCloud não mudam.
- **Licença:** MIT. Cobre o código; o nome e o ícone continuam do autor.
- **README:** `README.md` em inglês (vitrine) e `README.pt-BR.md` em português (vitrine + guia completo de uso), com link de um para o outro. O app continua só em pt-BR; o README em inglês avisa isso.

Etapas:

1. **Repositório pronto para ser público** (feita em 08/12/2026). `LICENSE`, os dois READMEs, conferir o que está no Git (nada de `build/`, `dist/`, certificados).
2. **App 1.0** (feita em 08/12/2026). Versão 1.0 e copyright; nota de boas-vindas só na primeira vez (o que é a bolinha, arrastar, ⌃⌥N, ⌃⌥B); menu Ajuda com link para o repositório; conferir o visual no macOS 14 e 15 (revisado só no código: todo uso de API do macOS 26 tem alternativa com material desfocado; falta ver numa máquina com macOS 14/15).
3. **Aviso de versão nova** (feita em 08/12/2026). "Procurar Atualizações…" lê a última release pela API do GitHub e oferece abrir a página de download; checagem automática no máximo uma vez por dia, que dá para desligar nos Ajustes.
4. **Publicar** (feita em 08/12/2026: github.com/Samuel-Rodrigues/Bilhetes, release v1.0). Criar o repositório (e-mail dos commits decidido antes), subir o código, `scripts/distribuir.sh` gerar também as notas da release, criar a release `v1.0` com o zip, imagens/GIF no README.

## Recolher sozinho (decisões de 09/12/2026)

- **Sem o alfinete**, o Bilhetes se recolhe na bolinha única (com o número de notas) cerca de 1 s depois que o mouse sai do retângulo em volta de tudo (barra, bolinhas, cards e "+"; os vãos entre eles contam como dentro), e volta na hora em que o mouse passa sobre a bolinha (clicar também abre). **Com o alfinete**, fica sempre aberto e por cima.
- Não recolhe enquanto o app está em uso: escrevendo numa nota (espera clicar em outro app), menu aberto, arraste, botão do mouse apertado, Ajustes/Busca/Lixeira na frente. Depois de abrir por clique, menu ou ⌃⌥B/⌃⌥N, só recolhe depois que o mouse passar pelo app (ou depois de ir para outro app).
- **Aberto, o Bilhetes fica sempre por cima das outras janelas**, com ou sem alfinete (no nível normal, uma janela clicada dentro do retângulo cobria parte das notas sem o app recolher). O alfinete decide só se ele recolhe sozinho e se aparece em todas as mesas.
- **A bolinha única sempre flutua** por cima de todas as janelas, em todas as mesas e sobre apps em tela cheia, com ou sem alfinete (também a do botão amarelo).
- Ao recolher, bolinhas, cards e "+" voam para dentro da bolinha; ao abrir, saem dela e vêm para a frente das outras janelas. Na primeira vez, um balão explica o que aconteceu. O botão amarelo continua: minimizado por ele, só abre com clique.

## Questões em aberto (com o padrão que vou usar se você não mudar)

- **Nome:** Bilhetes.
- **Spaces (implementado na etapa 2):** nota fixada aparece em todas as mesas e sobre apps em tela cheia; nota solta fica só na mesa dela.
- **Bolinha:** cor + inicial da primeira palavra (alternativa: só a cor, ou um emoji escolhido por nota).
- **Excluir:** resolvido em 05/12/2026 com a Lixeira (ver acima).
