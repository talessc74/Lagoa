# Lagoa

App da Lagoa, desenvolvido sob a governança **ARGUS + XDRS**.

## Governança

A governança vem do pacote npm [`argus-xdrs-governance`](https://github.com/talessc74/Governan-a-e-xdrs)
e está instalada na raiz do repositório:

- `CLAUDE.md` e `AGENTS.md` — instruções lidas pelo agente antes de qualquer ação
- `.seeds/` — o orquestrador ARGUS (`ARGUS.md`) e as 30 seeds
- `.xdrs/_core/` — padrões do framework XDRS (externo, não editar)
- `.xdrs/_local/` — policies próprias do Lagoa, criadas pela Galera de Governança
- `.filedist.lock` — lista dos arquivos externos, que não devem ser editados aqui

Comandos:

```bash
npm install                    # instala o pacote de governança
npm run governance:install     # (re)escreve os arquivos de governança na raiz
npm run governance:check       # confere se os arquivos gerenciados estão em sincronia
npm run xdrs:lint              # valida as policies XDRS
```

Para atualizar a governança, suba a versão de `argus-xdrs-governance` no `package.json`,
rode `npm install` e depois `npm run governance:install`.

## App (Lagoa Party)

Projeto SwiftUI em `LagoaParty.xcodeproj` (iOS 17+, Xcode 16+, só paisagem).
O plano de construção completo está no blueprint do projeto; hoje o app cobre a
**Etapa 1** (modelos de dados e rede local com chat) e a **Etapa 2** (motor do jogo
e lagoa, em modo local).

```
LagoaParty/
  App/        LagoaPartyApp.swift, Info.plist (rede local + _lagoagame._tcp)
  Models/     GameModels.swift
  Services/   MultipeerManager.swift, GameEngine.swift
  Views/      LobbyView.swift, GameArenaView.swift
              Components/ChatSidebarView.swift, PondCanvasView.swift, TopHUDView.swift
LagoaPartyTests/  testes dos pacotes de rede e do motor do jogo
```

Como testar o chat em 2 aparelhos:

1. Abra `LagoaParty.xcodeproj`, escolha seu time em *Signing & Capabilities* e rode em dois aparelhos reais na mesma rede Wi-Fi.
2. Na primeira vez, aceite o pedido de **Rede Local** em cada aparelho.
3. Em um aparelho toque em **Criar sala**; no outro, **Entrar em sala** e escolha a sala.
4. Troque mensagens (texto ou botões rápidos). Se a mensagem chegou nos dois lados, a rede está pronta.

Como testar o jogo sozinho (Etapa 2): na tela inicial, toque em **Disputa** e **Jogar**.
Regras desta etapa:

- Toque numa folha dentro do círculo tracejado para pular. Folha longe demais ou
  **ocupada por outro sapo** não gasta o pulo (o sapo só treme).
- **O vaga-lume é o objetivo: +100.** Pouso vale 1 ponto, +1 se o toque foi no centro
  da folha, e serve para desempatar. Pulos em menos de 3,5 s sobem o combo (até x10), que
  muda o som e vale o destaque Maior combo, mas não os pontos.
  Voltar para a folha de onde acabou de sair não pontua.
- **Folhas novas surgem durante a partida**; as amarelas rachadas afundam 1,2 s
  depois do pouso (0,9 s na reta final). Quem cai na água perde o combo e volta
  numa folha livre depois de 1 s.
- Fases: Calmaria (1º terço), Correnteza (folhas balançam de lado) e Reta final
  (2 vaga-lumes ao mesmo tempo).

Testes: `xcodebuild test -scheme LagoaParty -destination 'platform=iOS Simulator,name=iPhone 16'`.

### Boas-vindas

Ao abrir, o app mostra "Bem-vindo à Lagoa!" (`LagoaParty/Views/Welcome/`), com o sapo na cor
de quem joga. Um toque em qualquer lugar leva à escolha dos jogos. Aparece uma vez por
abertura; quem abre por um convite vai direto para a sala.

### Tela de escolha dos jogos

Vem logo depois das boas-vindas: a lista de jogos com uma simulação animada de cada um
(`LagoaParty/Views/GamePicker/`). A barra de cima abre **Seu sapo** (nome, cor, enfeite, som e
vibração) e tem **Criar sala** e **Entrar em sala**. As regras de cada jogo ficam no botão
**Como jogar**. Na sala, qualquer jogador abre a mesma tela em **Trocar jogo**; o jogo escolhido
aparece para todos, e quem começa a partida é o anfitrião.

**Próximos** é a lista de jogos da sala. Aparece na sala e embaixo do pódio, e qualquer jogador
soma ou tira jogos. Acabou uma partida, o primeiro da lista começa sozinho em 10 segundos.
**Votação** abre uma tela para todos por 20 segundos: o mais votado vira o próximo, e empate é
sorteado. Com jogos na lista, só o anfitrião abre votação; com a lista vazia, qualquer um. As regras ficam no `MatchController`, em "Sala: jogo escolhido, próximos e votação".

Quando o anfitrião toca em **Sair da sala**, o próximo jogador da lista assume, com o jogo
escolhido, a lista e a conversa. Se a conexão dele só caiu, a sala espera por ele, como antes.

Para pôr um jogo novo:

1. Crie o `case` em `GameMode`. A ordem dos cases é a ordem na tela.
2. Crie a simulação: um `GamePreviewScene` com 2 a 4 passos (frase curta e duração) e uma
   função `draw` que desenha a cena a partir do tempo, com o `PreviewBrush`.
3. Descreva o jogo em `GameCatalog.swift` (nome, frase, quantos jogam, emblema e
   regras do **Como jogar**). Sem isso o
   app não compila.
4. Ligue o início do jogo em `LobbyView.startPractice(of:)` e em `MatchController.startMatch`.
   Jogo que ainda não joga em sala entra em `GameMode.isSoloOnly`.

`GamePickerTests` confere sozinho os textos e os tempos de todo jogo do catálogo.

### Quiz do Brejo

A pergunta aparece, as folhas com as respostas sobem e cada sapinho dá um pulo só. Quem
acerta primeiro ganha 40 pontos, depois 30, 20 e 10 (o quinto também ganha 10). Folha errada afunda. O ritmo escolhido
na sala muda as perguntas: Calmaria (3 folhas, 20 s), Brisa (4 folhas, 15 s) e Correnteza
(4 folhas, 10 s). O host manda para cada aparelho só o que ele pode ver: a resposta certa e
a folha dos outros aparecem juntas, no fim da pergunta.

As folhas só sobem depois que a pergunta apareceu em todos os aparelhos: cada um avisa o host
(`quizReady`), e só então o tempo de leitura corre. Quem não avisa em 6 segundos deixa de
segurar os outros até dar sinal de novo.

As perguntas ficam em `LagoaParty/Resources/perguntas.json`. Para somar uma, copie uma linha:

```json
{"nivel": "calmaria", "tema": "bichos", "pergunta": "Qual bicho faz \"miau\"?", "certa": "🐱 Gato", "erradas": ["🐶 Cachorro", "🐷 Porco", "🐔 Galinha"]}
```

- `nivel`: `calmaria`, `brisa` ou `correnteza`. `tema`: `bichos`, `cores`, `contas`, `natureza`,
  `palavras`, `corpo`, `mundo`, `cotidiano` ou `historias`.
- Pergunta com até 70 letras e resposta com até 18, para caber na placa e na folha.
- Três respostas erradas. A ordem das folhas é sorteada pelo jogo.
- Uma figura (emoji) e um espaço no começo da resposta aparecem grandes na folha.
- Texto escrito para o app, sem copiar de livro ou site. Fábula, lenda e adivinha só da tradição
  popular ou em domínio público, sem personagem de filme.
- Contas simples ("Quanto é 3 + 2?") não precisam entrar: o jogo monta na hora, uma em cada
  quatro perguntas da partida (`QuizSums`).

Para ninguém decorar, o aparelho guarda as perguntas que já mostrou (`QuizHistory`), mesmo
trocando de jogo ou fechando o app. O sorteio dá preferência às que nunca saíram e depois às vistas
há mais tempo: nenhuma pergunta do banco volta antes de todas as do ritmo saírem. Na sala, cada
convidado conta ao host o que já viu (`seen`, no aviso da primeira pergunta), e o host troca as
repetidas. Até saber, ele abre a partida com uma continha.

`QuizGameTests` confere o arquivo todo. No app, uma linha com erro fica de fora e as outras
continuam valendo.

### Emojis rápidos

Na sala, seis emojis (😂 😮 😢 👍 👏 ❤️) aparecem num balão sobre o sapo de quem mandou, por
3 segundos, em todos os aparelhos. Funcionam com o chat fechado: no iPhone ficam embaixo dos
nomes, na coluna do placar (Disputa, Equipe, Quiz e Libélulas); no Pega-pega e na Dança, o botão
**Emojis** abre os seis na própria coluna do chat; na Batalha e na Corrida, um botão no alto; no
painel de conversa, a fileira de cima.
Os seis são escolhidos por cada pessoa num catálogo de 30, em **Seu sapo** ou no lápis do painel
de conversa; sem escolha, valem 😂 😮 😢 👍 👏 ❤️. Quem não
tem sapo visível na tela (só assiste, saiu da dança, é o vaga-lume) fala de um canto. O emoji
viaja como mensagem do chat com `reaction`, então segue as mesmas regras e a mesma restrição
do aparelho. A lista fica em `Models/QuickEmoji.swift`; os balões, em `Views/Components/EmojiTalk.swift`.

### Conversa da sala

Balões no estilo de mensagens, em todos os jogos. Quem é quem vem do id do jogador, então dois
irmãos podem usar o mesmo nome.

- **Balões**: seguidos da mesma pessoa ficam juntos, com o nome uma vez e o biquinho no último. A
  hora só aparece depois de 3 minutos de silêncio (`Models/ChatModels.swift`, `ChatLayout`).
- **Não enviada**: aparece no próprio balão; um toque manda de novo. Mais de 5 mensagens em
  4 segundos esperam um pouquinho.
- **Digitando, entregue e visto**: viajam em `ChatSignal`, sem texto. O "visto" quer dizer que a
  mensagem apareceu na tela com o app aberto, não que alguém leu.
- **Reações e figurinhas**: tocar num balão abre ❤️ 😂 😮 💪 🎉; o sapinho ao lado do campo de texto
  abre as figurinhas, desenhadas em `ChatStickerView.swift`.
- **Aviso de mensagem nova**: com a conversa fechada, um balão por 3,5 segundos e o número de novas
  no botão. Batalha e Corrida ganharam o botão **Conversa** no alto.

**Voltar para a sala.** O iOS corta a rede local quando o app sai da tela. Quem volta entra sozinho
na mesma sala, com a conversa de antes; se a sala fechou, o app diz isso. Se foi o anfitrião que
saiu, os convidados esperam por ele até 2 minutos. No meio de uma partida, quem caiu assiste até a
próxima.

**Área dos responsáveis** (em **Seu sapo**, depois de uma conta): liga o lembrete "Você saiu da lagoa.
Toque para voltar", escolhe o horário de silêncio (20h às 8h) e desliga o "visto". A permissão de
notificações só é pedida ali. Mensagem com o app fechado precisaria de push, que pede a conta paga
da Apple.

### Dança das Folhas

Dança das cadeiras na lagoa, para 2 a 5 jogadores ou sozinho contra três sapos do
computador. Regras em `Design/DancaDasFolhas.md`; motor em `Services/LeafDanceEngine.swift`.

### Esconde-esconde de Vaga-lume

Regras no `HideSeekEngine`; lagoa, brilho e foto de rede no `HideSeekModels`.

- Um jogador escolhe uma folha; os outros pulam ao mesmo tempo, só em folhas vizinhas.
- O brilho em volta do sapo pisca mais forte e mais rápido perto do vaga-lume.
- Quem pousa primeiro na folha certa ganha a rodada. Quanto menos saltos, mais pontos: 10 no
  primeiro salto e 1 a menos por salto extra, nunca menos de 1.
- Se passarem 45 s, quem se escondeu ganha 5 pontos. Os valores ficam em `HideSeekScoring`.
- Cada um se esconde uma vez (em dupla, duas). Sozinho são 5 rodadas e o computador esconde.
- O esconderijo fica no host. `snapshot(for:)` monta uma foto por jogador, só com o brilho dele.

### Palavra do Sapo

Todos tentam descobrir a mesma palavra, ao mesmo tempo, cada um com 6 palpites. Letra verde está
no lugar, amarela está em outro lugar, apagada não está. Descobrir no primeiro palpite vale 10, e
cada palpite a mais tira 1; o primeiro que descobre ganha +3. O ritmo muda o tamanho da palavra
(4, 5 ou 6 letras); sozinho, escolhe-se o tamanho no alto da tela, antes do primeiro palpite.
Regras em `Design/PalavraDoSapo.md`; motor em `Services/FrogWordEngine.swift`;
palavras em `FrogWordList`. A palavra e as letras de cada um ficam só no host e com o dono.

### Forca da Lagoa

Um escolhe a palavra no próprio aparelho e os outros chutam as letras, um de cada vez e em
segredo: quem chuta vê dos outros só quantas letras acharam, e quem escolheu vê tudo. Letra certa vale +2 por vez que aparece e
joga de novo; letra errada afunda uma folha de quem chutou e passa a vez. Quem completa a palavra
primeiro ganha +5; se as folhas de todos acabarem, quem escolheu ganha +5.
Sozinho, o computador escolhe. Regras em `Design/ForcaDaLagoa.md`; motor em
`Services/HangmanEngine.swift`. A palavra fica só no host e no aparelho de quem escolheu.

### Trilha do Sapo

Percurso visto de lado, para um jogador: setas à esquerda, pulo à direita, vales, lagoas e a flor
gigante no fim. O caminho é novo em cada partida, montado por `TrailMaker` a partir de uma semente.
Ainda não aparece na sala (`GameMode.isSoloOnly`). Regras e mapa dos arquivos em
`Design/TrilhaDoSapo.md`.

### Jogar online

Pronto no código e desligado, até existir a conta paga da Apple. O que falta fazer, os
limites e como funciona estão em `Design/JogoOnline.md`.

### Versão na tela inicial

O topo da tela inicial, embaixo do título, mostra `versão` e os 4 primeiros caracteres do commit do build
(compare com `git log -1`). A fase de build "Gravar commit" roda `scripts/gravar-commit.sh`,
que grava `GitCommit.txt` dentro do app. Na cópia do iCloud, feita com `git archive`, o
commit vem de `scripts/commit-exportado.txt`. Em outra cópia sem git aparece `----`.
Mudanças ainda sem commit não mudam esse código.
