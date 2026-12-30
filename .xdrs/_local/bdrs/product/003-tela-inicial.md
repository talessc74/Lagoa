---
name: _local-bdr-policy-003-tela-inicial
description: Define o que aparece quando o app abre e onde ficam regras, perfil e salas. Use ao mudar a primeira tela, a navegação ou a escolha de jogos.
apply-to: Primeira tela e escolha de jogos do Lagoa Party
valid-from: 2026-12-23
---

# _local-bdr-policy-003: Tela inicial

## Context and Problem Statement

A primeira versão abria nas regras do jogo padrão e escondia os outros jogos. A criança precisa entender as opções sem depender de leitura.

Question: O que o app deve mostrar primeiro?

## Decision Outcome

**Uma tela de boas-vindas e, em seguida, a escolha dos jogos, com uma simulação animada de cada um**

O app abre em "Bem-vindo à Lagoa!". Um toque leva à lista de jogos. Nenhuma outra tela vem antes dela.

### Details

- As boas-vindas devem aparecer uma vez a cada abertura do app, nunca ao voltar de um jogo ou de uma sala.
- As boas-vindas devem ter só o título, a arte e um botão, sem regras nem ajustes. Tocar em qualquer lugar deve entrar, desde o primeiro instante.
- Quem abre o app por um convite de sala deve pular as boas-vindas.
- Com Reduzir Movimento ligado, a arte das boas-vindas deve ficar parada.
- Tocar num jogo deve mostrar a simulação dele. A partida só deve começar no botão de jogar.
- As regras devem ficar em "Como jogar", dentro de cada jogo, nunca na abertura.
- Nome, cor e enfeite do sapo, emojis rápidos, som, vibração e a área dos responsáveis devem ficar em "Seu sapo", na barra de cima, junto de "Criar sala" e "Entrar em sala".
- Na sala, qualquer jogador deve poder abrir a mesma escolha para trocar de jogo. A troca aparece para todos, e só o anfitrião começa a primeira partida.
- A sala deve ter uma lista de próximos jogos, que qualquer jogador muda na sala ou no fim de uma partida, sem sair da sala. Quando uma partida termina, o próximo da lista deve começar sozinho, com contagem na tela.
- Com jogos na lista de próximos, só o anfitrião deve poder abrir uma votação, para ninguém cortar a sequência. Os outros continuam somando jogos à lista e votando. Com a lista vazia, qualquer jogador deve poder abrir. Durante uma partida, ninguém abre. O mais votado vira o próximo; empate é sorteado.
- Quando o anfitrião sai da sala, o próximo jogador deve assumir o lugar dele, com o jogo escolhido, a lista e a conversa, conforme [_local-adr-policy-002](../../adrs/integration/002-partida-em-rede-local.md).
- Com Reduzir Movimento ligado, a simulação deve virar quadros parados.
- A versão do app deve aparecer na escolha dos jogos, conforme [_local-edr-policy-002](../../edrs/devops/002-versao-do-app.md).

## References

- [PR 9](https://github.com/talessc74/Lagoa/pull/9) - tela de escolha
- [PR 12](https://github.com/talessc74/Lagoa/pull/12) - escolha como primeira tela
- [PR 23](https://github.com/talessc74/Lagoa/pull/23) - boas-vindas
- [PR 25](https://github.com/talessc74/Lagoa/pull/25) - trocar de jogo, próximos e votação na sala
- [_local-bdr-policy-004 - Personalização do sapo](004-personalizacao-do-sapo.md)
