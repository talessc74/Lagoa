---
name: _local-edr-policy-002-versao-do-app
description: Define como o app mostra qual versão do código está rodando. Use ao mexer no build, na tela inicial ou ao conferir se um aparelho está atualizado.
apply-to: Build e tela inicial do Lagoa Party
valid-from: 2026-12-22
---

# _local-edr-policy-002: Versão do app

## Context and Problem Statement

O app é instalado pelo Xcode em vários aparelhos, e uma cópia antiga parece igual à nova.

Question: Como saber, olhando o aparelho, qual versão está rodando?

## Decision Outcome

**Os 4 primeiros caracteres do commit na tela inicial**

O build grava o commit dentro do app, e a tela inicial mostra `versão` seguida do código.

### Details

- O código deve ser gravado a cada build por `scripts/gravar-commit.sh`, nunca escrito à mão.
- O valor deve bater com o começo do hash em `git log -1`.
- Sem git, o build deve usar `scripts/commit-exportado.txt`, preenchido pelo `git archive`. Sem os dois, deve mostrar `----` e não falhar.
- Mudança sem commit não altera o código. Para comparar versões, faça o commit antes do build.

## References

- [PR 11](https://github.com/talessc74/Lagoa/pull/11)
