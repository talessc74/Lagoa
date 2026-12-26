---
name: _local-edr-policy-004-testes-no-mac
description: Define como compilar e testar o app no Mac sem travá-lo quando há vários trabalhos ao mesmo tempo. Use antes de rodar xcodebuild, a suíte de testes ou um simulador.
apply-to: Pessoas e agentes que compilam ou testam o Lagoa Party no Mac do projeto
valid-from: 2026-12-26
---

# _local-edr-policy-004: Testes no Mac

## Context and Problem Statement

Um único Mac compila e testa tudo. Várias compilações juntas e dois simuladores ligados já o travaram, e os testes nem começaram.

Question: Como vários trabalhos usam o mesmo Mac sem travá-lo?

## Decision Outcome

**Uma fila: uma rodada de cada vez, com um só simulador**

Cada trabalho espera a sua vez, roda por inteiro e libera o Mac para o próximo.

### Details

- Só uma rodada de compilação ou teste deve usar o Mac por vez, com um só simulador ligado.
- A rodada inteira deve ficar num script chamado pela trava, que se solta sozinha no fim: `lockf -k /tmp/lagoa-fila.lock /bin/zsh SCRIPT.sh`.
- O `xcodebuild` deve usar `-jobs 4 -parallel-testing-enabled NO`.
- A trava não garante a ordem de chegada. Com vários trabalhos esperando, a ordem deve ser combinada antes.
- O que não depende do Xcode (motores, pacotes de rede, lint) deve ser testado fora do Mac quando possível.

## References

- [README](../../../../README.md) - comando da suíte de testes
