---
name: _local-bdr-policy-005-conversa-e-emojis
description: Define como os jogadores conversam e reagem na sala e durante as partidas (chat, emojis no sapo, teclado e avisos). Use ao mexer no chat, nos emojis rápidos, no teclado ou nos avisos de mensagem.
apply-to: Conversa e reações do Lagoa Party, na sala e em todos os jogos
valid-from: 2026-12-26
---

# _local-bdr-policy-005: Conversa e emojis

## Context and Problem Statement

Conversar faz parte da brincadeira, mas o chat aberto e o teclado tomam espaço da lagoa, principalmente no iPhone.

Question: Como conversar e reagir sem atrapalhar o jogo?

## Decision Outcome

**Conversa em balões, no estilo do iMessage, e emojis que o sapo "fala" mesmo com o chat fechado**

As regras de rede e segurança ficam em [_local-adr-policy-002](../../adrs/integration/002-partida-em-rede-local.md):

- `_local-adr-policy-002-partida-em-rede-local.07-quick-emojis-must-come-from-a-fixed-list`
- `_local-adr-policy-002-partida-em-rede-local.08-chat-identity-must-come-from-the-host`
- `_local-adr-policy-002-partida-em-rede-local.09-chat-signals-must-not-carry-text`
- `_local-adr-policy-002-partida-em-rede-local.10-device-notices-must-be-turned-on-by-an-adult`

### Details

- Todos os jogos devem dar acesso à conversa da sala.
- O emoji rápido deve aparecer num balão sobre o sapo de quem mandou, em todos os aparelhos, e deve poder ser enviado com o chat fechado. Quem não tem sapo visível deve falar de um canto, sem revelar esconderijo.
- Os botões de emoji não devem ocupar a lagoa. No iPhone, devem ficar na coluna do placar, embaixo dos nomes; onde não couberem, devem abrir por um botão.
- Nenhum botão da conversa deve aparecer cortado na borda do painel. No iPhone, a fileira que não cabe deve mostrar só botões inteiros, passar de lado e indicar que há mais.
- Toda tela com chat deve ter um jeito visível de fechar o teclado, e o campo de texto nunca deve ficar atrás dele.
- Com a conversa fechada, uma mensagem nova deve mostrar um aviso curto e o número de não lidas.
- O lembrete ao sair da sala é a única notificação do aparelho hoje. Mensagem com o app fechado depende da assinatura do Apple Developer Program e está fora do app até ela existir.

## References

- [PR 26](https://github.com/talessc74/Lagoa/pull/26) - fechar o teclado
- [PR 28](https://github.com/talessc74/Lagoa/pull/28) - emojis no sapo
- [PR 34](https://github.com/talessc74/Lagoa/pull/34) - conversa em balões e avisos
