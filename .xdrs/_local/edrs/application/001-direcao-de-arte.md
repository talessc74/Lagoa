---
name: _local-edr-policy-001-direcao-de-arte
description: Define a fonte única de cores, fontes, formas, movimento e ícone do Lagoa Party. Use ao desenhar telas, componentes, sapos, folhas ou o ícone.
apply-to: Toda interface e arte do Lagoa Party
valid-from: 2026-12-22
---

# _local-edr-policy-001: Direção de arte

## Context and Problem Statement

Vários jogos escritos em paralelo podem acabar cada um com uma aparência.

Question: De onde vêm as cores, as fontes e o estilo de cada tela?

## Decision Outcome

**Estilo de brinquedo quente, com o design system como fonte única**

Superfícies em creme e madeira, a lagoa como único grande campo frio, formas cheias e arredondadas.

### Details

- Os valores devem vir de [Design/DesignSystem.md](../../../../Design/DesignSystem.md). Se um valor mudar, o documento e `Theme.swift` devem mudar juntos.
- Títulos e placar devem usar Baloo 2; textos, chat e botões devem usar Nunito. As duas têm licença SIL Open Font License, guardada em `LagoaParty/Resources/Fonts/`.
- Texto creme pequeno sobre laranja deve usar `action.primaryStrong`; o laranja comum só tem contraste para texto grande.
- A área de toque deve ter no mínimo 44 x 44 pt.
- O ícone aprovado é o sapinho verde na vitória-régia. A fonte editável é `Design/AppIcon.svg`; uma troca exige nova aprovação do dono do projeto.

## References

- [_local-bdr-policy-001 - Identidade do jogo](../../bdrs/principles/001-identidade-do-jogo.md)
- [PR 4](https://github.com/talessc74/Lagoa/pull/4) - ícone e design system
