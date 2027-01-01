---
name: _local-adr-policy-002-partida-em-rede-local
description: Define como os aparelhos conversam na mesma sala e quem decide o resultado das jogadas. Use ao criar ou mudar pacotes de rede, motores de jogo, sala ou chat.
apply-to: Rede e motores de todos os jogos do Lagoa Party
valid-from: 2026-12-22
---

# _local-adr-policy-002: Partida em rede local

## Context and Problem Statement

Até 5 aparelhos próximos jogam a mesma partida. Se cada um calculasse o próprio resultado, os placares divergiriam e seria fácil trapacear.

Question: Como os aparelhos se conectam e quem decide o que aconteceu na partida?

## Decision Outcome

**Multipeer Connectivity, com o anfitrião no comando**

O aparelho que cria a sala (anfitrião) roda o motor do jogo. Os outros (clientes) enviam pedidos e desenham o estado recebido.

### Details

#### 01-host-must-decide-every-result

Tempo, pontos, folhas, sorteios e capturas devem ser decididos só no anfitrião. O cliente deve enviar pedidos ("quero pular aqui"), nunca resultados.

#### 02-clients-must-talk-only-to-the-host

O cliente deve trocar pacotes só com o anfitrião, que retransmite o chat com o remetente conferido. Todo pacote novo deve ser classificado em `NetworkPacket.isAccepted`, que recusa os que vêm do lado errado. A única exceção é a apresentação do novo anfitrião, na regra 20.

#### 03-secrets-must-stay-on-the-host

Informação escondida (sapinhos do adversário, figuras viradas, resposta certa, esconderijo do vaga-lume, palavra secreta e chutes dos outros) nunca deve ir para um aparelho antes da hora de aparecer nele. Quando cada jogador vê algo diferente, o anfitrião deve montar uma foto por jogador.

#### 04-room-must-have-at-most-five-players

A sala deve ter no máximo 5 jogadores: o anfitrião e 4 clientes. Cada jogo pode exigir menos. O número deve vir só de `MultipeerManager.maxPlayers`, e deve haver uma cor de sapo para cada lugar.

Passar de 5 exige nova decisão do dono do projeto e os passos de [Sala para 8](../../../../Design/SalaPara8.md). O teto da Apple para esta rede é 8 aparelhos, contando o anfitrião.

#### 05-sessions-must-be-encrypted-and-bounded

A sessão deve exigir criptografia, e pacotes acima do limite de `NetworkPacket.maxPayloadBytes` devem ser descartados.

#### 06-only-one-game-must-be-open

Trocar de jogo na sala deve fechar o anterior em todos os aparelhos.

#### 07-quick-emojis-must-come-from-a-fixed-list

Os emojis rápidos, que aparecem num balão sobre o sapo, devem vir da lista fixa `QuickEmoji`, sem texto livre junto. O anfitrião deve preencher de quem é o sapo e limitar a frequência. Onde o chat não é permitido, os emojis também não devem ser enviados nem mostrados.

#### 08-chat-identity-must-come-from-the-host

Quem fala na conversa deve ser reconhecido pelo id do jogador, nunca pelo nome. O anfitrião deve preencher id, nome, cor e hora de toda mensagem de cliente, e segurar quem manda mensagens demais em poucos segundos.

#### 09-chat-signals-must-not-carry-text

"Digitando", "entregue", "visto" e reações no balão devem viajar em `ChatSignal`, sem texto. "Entregue" e "visto" devem chegar só ao autor da mensagem. Reações e figurinhas devem vir de listas fixas do app, sem opção negativa.

#### 10-device-notices-must-be-turned-on-by-an-adult

O lembrete ao sair da sala deve começar desligado. A permissão de notificações deve ser pedida só na área dos responsáveis, depois da conta. O aviso não deve levar nome nem mensagem, e deve respeitar o horário de silêncio.

#### 11-new-network-fields-must-be-optional

Campo novo em `PlayerState` ou em pacote que já existe deve ser opcional. Aparelho com versão anterior do app descarta o pacote inteiro quando falta um campo obrigatório.

#### 12-room-must-survive-a-short-absence

O iOS corta a rede local quando o app sai da tela. Quem volta deve entrar sozinho na mesma sala, com a conversa de antes, ou ser avisado de que ela fechou. Se quem saiu foi o anfitrião, os convidados devem esperar por ele por um tempo limitado. Quem caiu no meio de uma partida deve continuar nela se voltar dentro do prazo da regra 16; depois disso, deve assistir até a próxima.

#### 13-room-must-not-be-announced-during-a-match

O anfitrião deve parar de anunciar a sala enquanto houver uma partida aberta e voltar a anunciar quando ela fechar. Se alguém cair no meio, ou ficar calado como na regra 22, o anúncio deve voltar por tempo limitado, para cumprir a regra 12. O convidado deve parar de procurar salas assim que entra. A Apple avisa que essa descoberta disputa o rádio com o Wi-Fi da casa. Quem chega no meio de uma partida só encontra a sala depois dela.

#### 14-continuous-photos-must-fit-in-one-wifi-packet

Foto enviada várias vezes por segundo deve ir sem garantia de entrega e, com a sala cheia, ter até 1350 bytes em pelo menos 95% dos envios. `ConnectionLoadTests` mede isso, e jogo novo com envio contínuo deve entrar no teste. O formato compacto (`CompactPacket`) deve ir só para aparelho que avisou no `hello` que sabe ler. Os outros devem receber JSON.

#### 15-client-clock-must-follow-the-host-smoothly

O cliente deve corrigir aos poucos a diferença pequena entre o relógio dele e o da foto, com `MirrorClock` ou regra equivalente do motor. Copiar o relógio de cada foto faz o sapo ir e voltar.

#### 16-seat-must-be-held-after-a-signal-drop

Quando um convidado perde o sinal no meio de uma partida, o anfitrião deve guardar o lugar, os pontos e a vez dele por 30 segundos (`MultipeerManager.seatHold`). O lugar deve voltar só para o mesmo aparelho com o mesmo id de jogador, contar no limite da regra 04 e ser solto quando a partida fecha. O anfitrião não distingue queda de saída, então quem sai de propósito também deixa o lugar guardado por esse tempo.

#### 17-guest-must-retry-with-a-new-connection

A entrada na sala deve ter prazo e ser repetida até 3 vezes, cada uma com uma `MCSession` nova, antes de mostrar erro. Quem está voltando depois de uma queda deve usar um prazo menor, porque o lugar dele expira. Sem rede em comum, o Multipeer pode recusar o primeiro convite ou ficar preso em "conectando" sem avisar.

#### 18-screen-must-stay-on-in-the-room

A tela não deve apagar sozinha enquanto o aparelho está na sala, entrando ou esperando para voltar. Com a tela apagada, o iOS corta a rede local.

#### 19-idle-connection-must-be-kept-alive

Cada aparelho conectado na rede local deve mandar uma batida (`KeepAlive`) por segundo, sem garantia de entrega, e responder na hora às que recebe. A resposta mede a ida e volta. Sem um Wi-Fi em comum, o iOS derruba a conexão direta que fica parada. O convidado deve esperar alguns segundos depois de entrar antes de parar a procura da regra 13.

#### 20-room-must-pass-to-the-next-player-when-the-host-leaves

O anfitrião que sai de propósito deve avisar quem assume: o próximo jogador da lista. Quem assume deve manter a mesma sessão, o jogo escolhido, a lista de próximos e a conversa, e voltar a anunciar a sala. Os outros devem aceitar como novo anfitrião só quem o antigo indicou. Partida ou votação aberta acaba na troca. Se ninguém se apresentar em 5 segundos, a sala deve fechar como numa queda. Queda sem aviso não passa a sala: vale a espera da regra 12. Vale só para a rede local.

#### 21-guest-game-must-stay-open-after-a-signal-drop

Quando o convidado perde o sinal com um jogo aberto, o jogo deve continuar na tela, parado e sem aceitar toques, por até 40 segundos (`MultipeerManager.matchHold`), com um aviso e a opção de sair. Se a conexão voltar, a primeira foto do anfitrião acerta o jogo. Passado o prazo, o jogo fecha e vale a espera da regra 12. Não vale quando o anfitrião avisou que ia sair (regra 20).

#### 22-silence-must-be-treated-as-a-drop

O Multipeer pode demorar a avisar que a conexão caiu. Com 4 batidas seguidas sem ouvir um convidado, o anfitrião deve anunciar a sala, sem tirar ninguém. Com 8 batidas sem ouvir o anfitrião, o convidado deve largar a conexão e voltar por uma nova. Só conta o silêncio de aparelho que já respondeu a uma batida, para não derrubar versões anteriores do app.

#### 23-connection-diary-must-stay-on-the-device

O app deve anotar no aparelho entradas, quedas, voltas e sinal fraco (`ConnectionDiary`), com limite de linhas e sem nomes, mensagens ou endereços. O diário só deve sair do aparelho quando um adulto o compartilha, na área dos responsáveis.

## References

- [PR 3](https://github.com/talessc74/Lagoa/pull/3) - anfitrião no comando
- [PR 19](https://github.com/talessc74/Lagoa/pull/19) - um jogo por vez
- [PR 29](https://github.com/talessc74/Lagoa/pull/29) - campo opcional na rede
- [PR 34](https://github.com/talessc74/Lagoa/pull/34) - conversa e volta para a sala
- [PR 42](https://github.com/talessc74/Lagoa/pull/42) - sala para 5
- [MCSession](https://developer.apple.com/documentation/multipeerconnectivity/mcsession) - teto de 8 aparelhos
- [Apple Developer Forums](https://developer.apple.com/forums/thread/8114) - parar a descoberta depois de conectar
- [Apple Developer Forums](https://developer.apple.com/forums/thread/691072) - conexão direta parada cai; batida por segundo evita
- [Apple Developer Forums](https://developer.apple.com/forums/thread/811978) - conexão presa em "conectando" fora de uma rede Wi-Fi
- [Apple Developer Forums](https://developer.apple.com/forums/thread/803339) - convite que falha e passa ao repetir
- [TN3213](https://developer.apple.com/documentation/technotes/tn3213-moving-from-multipeer-connectivity-to-network-framework) - Multipeer descontinuado no Xcode 27; caminho para o Network framework
- [_local-adr-policy-003 - Jogo pela internet](003-jogo-pela-internet.md)
