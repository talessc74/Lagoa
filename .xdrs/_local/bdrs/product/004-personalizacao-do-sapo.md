---
name: _local-bdr-policy-004-personalizacao-do-sapo
description: Define o que cada pessoa pode personalizar no próprio sapo (nome, cor, enfeite e emojis rápidos) e como isso aparece para os outros. Use ao mexer em "Seu sapo", no desenho do sapo ou nos dados do jogador.
apply-to: Perfil do jogador e desenho do sapo no Lagoa Party
valid-from: 2026-12-26
---

# _local-bdr-policy-004: Personalização do sapo

## Context and Problem Statement

Quem joga quer um sapo com a sua cara e precisa se reconhecer no meio dos outros.

Question: O que cada pessoa pode mudar no próprio sapo, e onde isso aparece?

## Decision Outcome

**Nome, cor, enfeite e emojis rápidos, escolhidos em "Seu sapo"**

A escolha é de cada pessoa, fica guardada no aparelho e pode ser trocada quando ela quiser.

### Details

- Deve haver três opções de enfeite: Menina (lacinho na cabeça), Menino (gravata borboleta) e sem enfeite. Sem escolha, o sapo deve ficar sem enfeite.
- O lacinho deve ficar de lado na cabeça, inclinado acima de um olho, sem cobri-lo. Mudar essa posição exige nova aprovação do dono do projeto.
- O enfeite deve combinar com qualquer cor de sapo e aparecer para todos da sala onde o sapo da pessoa é desenhado. A gravata pode sumir quando só a cabeça está fora da água.
- Cada pessoa deve poder trocar os seis emojis do acesso rápido por outros do catálogo do app. Quem não escolhe usa a lista padrão.
- Cores e desenho dos enfeites devem seguir [_local-edr-policy-001](../../edrs/application/001-direcao-de-arte.md).

## References

- [PR 28](https://github.com/talessc74/Lagoa/pull/28) - emojis rápidos e favoritos
- [PR 29](https://github.com/talessc74/Lagoa/pull/29) - enfeites
- [_local-bdr-policy-005 - Conversa e emojis](005-conversa-e-emojis.md)
