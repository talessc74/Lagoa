---
name: _local-adr-policy-001-aparelhos-e-sistema
description: Define em quais aparelhos e versão de sistema o Lagoa Party roda, em que orientação e sem barra de status. Use ao criar telas, escolher APIs da Apple ou mudar a configuração do projeto Xcode.
apply-to: App Lagoa Party (código em LagoaParty/ e projeto LagoaParty.xcodeproj)
valid-from: 2026-12-22
---

# _local-adr-policy-001: Aparelhos e sistema

## Context and Problem Statement

O jogo roda em iPad e em iPhones de idades diferentes. Cada versão antiga suportada limita as APIs disponíveis.

Question: Em quais aparelhos, versão de sistema e orientação o app deve funcionar?

## Decision Outcome

**iPhone e iPad, iOS 17 ou mais novo, só na horizontal**

O app é nativo em SwiftUI, com um único alvo para iPhone e iPad.

### Details

- A versão mínima deve ser iOS 17 (`IPHONEOS_DEPLOYMENT_TARGET = 17.0`). API mais nova só pode entrar com verificação de disponibilidade e alternativa para o iOS 17.
- As telas devem funcionar só em paisagem, nos dois aparelhos.
- Toda tela nova deve ser conferida em iPhone e iPad: no iPhone sobra pouca altura, e placar, avisos e botões não devem cobrir folhas onde se joga.
- A barra de status do sistema (hora e bateria) deve ficar oculta no app todo, em todas as telas e nos dois aparelhos, desde a abertura. A regra deve ficar só no `Info.plist` (`UIStatusBarHidden` ligado e `UIViewControllerBasedStatusBarAppearance` desligado), para que tela nova não precise de ajuste próprio.
- No fim da partida, os botões devem aparecer inteiros sem rolar a tela, também com a sala cheia.
- Android e web estão fora do escopo.

## References

- [PR 1](https://github.com/talessc74/Lagoa/pull/1) - projeto e versão mínima
- [PR 6](https://github.com/talessc74/Lagoa/pull/6) - arena no iPhone
- [PR 24](https://github.com/talessc74/Lagoa/pull/24) - botões do fim de partida
