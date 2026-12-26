# Sala para 8: plano

**Isto é um plano. Nada daqui está no app.** A sala hoje aceita 5 jogadores, contando o
anfitrião. Subir para 8 depende do sim do dono do projeto e troca a regra
`04-room-must-have-at-most-five-players` da ADR 002.

## Resumo

- 8 cabe na rede, mas é o **teto da Apple** para o Multipeer: 8 aparelhos por sala, contando
  o anfitrião ([MCSession](https://developer.apple.com/documentation/multipeerconnectivity/mcsession)).
  Não há folga nem caminho para 9 sem trocar de tecnologia.
- O que pesa é a tela do iPhone deitado, as cores dos sapos e a espera nos jogos de vez.
- Nem todo jogo ganha com 8. Quatro podem ficar em 5.
- São quatro etapas, e cada uma pode ser a última: dá para parar em qualquer uma.

## Limite por jogo

| Jogo | Hoje | No plano | O que muda |
|---|---|---|---|
| Quiz do Brejo | 5 | 8 | Placar compacto e lugar para 8 sapos nas folhas. Todos respondem juntos, ninguém espera |
| Pesca de Libélulas | 5 | 8 | Placar compacto; conferir se há libélulas para todos |
| Corrida da Lagoa | 5 | 8 | Raias mais finas no iPhone, ou a tela mostra só a sua raia e a posição dos outros |
| Disputa | 5 | 8 | A conta de folhas e vaga-lumes já cresce com os sapos; falta conferir o aperto na tela |
| Equipe | 5 | 8 | Igual à Disputa |
| Dança das Folhas | 5 | 8 | Desenho novo das folhas: 16 folhas em duas fileiras se sobrepõem |
| Jogo da Memória | 5 | 5 | Um joga por vez: com 8, são 7 vezes de espera |
| Pega-pega do Jacaré | 5 | 5 | Todos viram jacaré, por pelo menos 20 s cada: com 8, as vezes ficam curtas e a partida de 2 minutos passa de 2 min 40 s |
| Esconde-esconde de Vaga-lume | 5 | 5 | Cada um esconde uma vez, e os outros esperam até 20 s por rodada |
| Forca da Lagoa | 5 | 5 | Chutes em turnos de até 20 s: com 8, a espera entre dois chutes chega a 2 minutos |
| Batalha dos Sapos | 2 | 2 | É um duelo |

A Palavra do Sapo ainda não está no `main`. Todos jogam ao mesmo tempo nela, então ela deve
caber em 8; decidir quando ela entrar.

## Etapas

### 1. Prova na rede, antes de desenhar qualquer coisa

Subir o limite para 8 num branch de teste e ligar 8 aparelhos reais (iPhones e iPads
misturados) por uma partida de Quiz e uma de Disputa. Medir se alguém cai, quanto demora o
pulo entre tocar e aparecer, e quanto esquenta o aparelho do anfitrião, que manda uma foto da
partida para cada um dos outros 7.

**Passa se** ninguém cair em 10 minutos e o pulo continuar parecendo imediato.
**Se não passar**, o limite fica em 5, ou em 6 com nova medida.

### 2. Sala, cores, placar e pódio

- Três cores novas de sapo. Candidatas: vermelho `#B3261E`, azul-marinho `#2F4B9A` e branco
  `#F4EFE6`. O branco some sobre fundo creme e o vermelho fica perto da gravatinha.
- Com 8, cor sozinha não basta para quem não distingue bem as cores: cada sapo ganha também
  a inicial do nome no placar e na lagoa.
- Sala com 8 lugares em duas fileiras de 4.
- Placar do iPhone deitado: você sempre visível, o líder, e os outros em linhas finas.
- Pódio com 3 e lista do 4º ao 8º em duas colunas.
- Limite por jogo na sala: com 6 ou mais, os jogos de até 5 aparecem apagados, com o motivo
  ("até 5 sapos"), também na votação e na lista de próximos.

Fazer os desenhos dessas telas no iPhone menor e no iPad **antes** do código, para o dono do
projeto escolher.

### 3. Jogos em que todos jogam juntos e a tela é simples

Quiz do Brejo, Pesca de Libélulas e Corrida da Lagoa. A sala passa a aceitar 8, e os outros
jogos continuam em 5.

### 4. Jogos na lagoa cheia

Disputa, Equipe e Dança das Folhas. A Dança precisa de três fileiras de folhas ou de folhas
menores, sem ficar abaixo de um toque confortável para dedo pequeno.

## O que já foi medido

Partidas simuladas de Disputa no ritmo Brisa, com sapos do computador, 16 partidas de 2 minutos
em cada linha. "Sem saída" é a parte do tempo em que o sapo não tem folha livre ao alcance.

| Sapos | Folhas na lagoa | Sem saída | Vaga-lumes por sapo |
|---|---|---|---|
| 4 | 13,4 | 3,9% | 2,6 |
| 5, sem ajuste | 13,4 | 9,7% | não anotado |
| 5, como está no app | 16,6 | 1,4% | 2,8 |
| 8, sem ajuste | não anotado | 25% | não anotado |
| 8, com a mesma conta | 19,9 | 3,1% | 2,8 |

- Só subir o máximo de folhas não resolve: a lagoa enche por volta de 13 folhas porque elas
  balançam. Com mais de 4 sapos, o balanço diminui.
- Na Dança, cada folha tem 0,23 de diâmetro. Com 5 sapos (10 folhas) a menor distância entre
  elas é 0,238 e cabe. Com 6 sapos cai para 0,186 e com 8 para 0,127, e as folhas se sobrepõem.
- Nada foi medido com 8 aparelhos de verdade.

## Riscos

| Risco | Efeito | Como tratar |
|---|---|---|
| Rede no teto da Apple | Aparelho não entra ou cai no meio | Etapa 1 antes de tudo |
| Anfitrião sobrecarregado | A lagoa trava para todos | Medir na etapa 1; mandar menos fotos por segundo se precisar |
| iPhone deitado apertado | Placar cobre a lagoa ou o texto fica pequeno | Desenhos antes do código; conferir no iPhone menor |
| Cores parecidas | Criança confunde o próprio sapo | Inicial do nome junto da cor |
| Aparelho com versão antiga do app | Não conhece as cores novas nem a sala maior | Todos atualizam juntos; a sala mostra a versão de cada um |
| Uma sala, dois limites | Alguém fica de fora no meio da lista de jogos | O jogo só pode ser escolhido se couber todo mundo |

## Decisões que faltam

1. Vale a pena ter 8, se houver 8 aparelhos para jogar juntos?
2. Os jogos de até 5 ficam apagados na sala cheia, ou quem sobra assiste?
3. Quais são as três cores novas?
