---
name: _local-adr-policy-003-jogo-pela-internet
description: Define que o jogo pela internet usa o Game Center e em que condição ele é ligado. Use ao trabalhar em partidas online, convites, camada de conexão ou configuração do Game Center.
apply-to: Partidas do Lagoa Party entre aparelhos fora da mesma rede local
valid-from: 2026-12-22
---

# _local-adr-policy-003: Jogo pela internet

## Context and Problem Statement

A rede local só alcança aparelhos próximos. O dono do projeto quer jogar também a distância, sem manter servidor.

Question: Qual serviço liga os aparelhos pela internet, e quando ele entra no ar?

## Decision Outcome

**Game Center, com partidas em tempo real, somado ao modo local**

O código pode ser preparado desde já, desligado. A função só é ligada quando houver uma assinatura do Apple Developer Program.

### Details

#### 01-online-play-must-use-game-center

O modo online deve usar partidas em tempo real do Game Center (GameKit), com até 5 jogadores, o mesmo limite da rede local. Esse número é escolha do jogo, não imposição da Apple. O online fica restrito a aparelhos Apple com conta no Game Center, o que foi aceito nesta decisão.

#### 02-local-mode-must-remain

O modo local de [_local-adr-policy-002](002-partida-em-rede-local.md) deve continuar funcionando sem internet e sem conta no Game Center.

#### 03-online-must-stay-off-until-activation

O modo online deve ficar desligado e invisível para quem joga até que todos os itens abaixo estejam prontos:

- assinatura do Apple Developer Program ativa;
- app registrado e Game Center configurado no App Store Connect;
- partida testada em dois aparelhos reais, com contas diferentes, fora da mesma rede.

O app deve continuar compilando e rodando sem a assinatura enquanto isso. Em 2026-12-25 o dono do projeto confirmou que ela ainda não existe e que esta parte espera.

#### 04-game-rules-must-not-depend-on-the-transport

Os motores dos jogos não devem conhecer o tipo de conexão, e as regras de [_local-adr-policy-002](002-partida-em-rede-local.md) devem valer também no online: nunca duas versões das regras de um jogo.

#### 05-only-invited-players-must-join

Só quem foi convidado deve entrar na partida online. O sorteio com desconhecidos (automatch) nunca deve ser oferecido.

#### 06-inviter-must-be-the-host

Quem convidou deve ser o anfitrião. Se o anfitrião sair, a sala deve fechar para todos.

#### 07-device-restrictions-must-be-respected

O app deve respeitar as restrições de jogo com outras pessoas e de comunicação definidas no aparelho: sem permissão para jogar, a sala online não deve abrir; sem permissão para conversar, o chat deve ficar escondido.

## Considered Options

* (CHOSEN) **Game Center** - Sem servidor próprio nem custo de servidor.
  * Reason: O grupo usa aparelhos Apple, e a sala do jogo já é de até 5 jogadores.
* (REJECTED) **Servidor próprio com salas por código** - Aceitaria outros sistemas e salas maiores.
  * Reason: Traz custo e manutenção contínuos.

## References

- [Jogar online](../../../../Design/JogoOnline.md) - passo a passo para ligar
- [PR 22](https://github.com/talessc74/Lagoa/pull/22) - código pronto, desligado
- [Finding multiple players for a game](https://developer.apple.com/documentation/gamekit/finding-multiple-players-for-a-game) - como o Game Center reúne os jogadores e como consultar o máximo permitido
