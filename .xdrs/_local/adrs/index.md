# _local ADRs Index

Architectural and technical decisions for this project, created through ARGUS deliberation.

## Subjects

- `principles` — Cross-cutting architecture and policy foundations
- `application` — System and service design decisions
- `data` — Data architecture and information modeling
- `integration` — Communication between internal/external systems
- `platform` — Platform-level runtime and enabling capabilities
- `controls` — Architecture controls for risk, security, and compliance
- `operations` — Operational architecture decisions

## Policies

### platform

- [_local-adr-policy-001 - Aparelhos e sistema](platform/001-aparelhos-e-sistema.md) - Em quais aparelhos e versões o app deve rodar?

### integration

- [_local-adr-policy-002 - Partida em rede local](integration/002-partida-em-rede-local.md) - Quem decide as jogadas e como os aparelhos conversam?
- [_local-adr-policy-003 - Jogo pela internet](integration/003-jogo-pela-internet.md) - Como jogar a distância e quando ligar o Game Center?
