---
name: _local-bdr-policy-002-catalogo-de-jogos
description: Define os 13 jogos do Lagoa Party, quantos jogam em cada um e o que um jogo novo precisa ter. Use ao criar, mudar ou retirar um jogo, ou ao mexer nas regras.
apply-to: Todos os jogos do Lagoa Party
valid-from: 2026-12-22
---

# _local-bdr-policy-002: Catálogo de jogos

## Context and Problem Statement

A mesma lagoa serve para várias brincadeiras. Sem uma lista combinada, regras e nomes se perdem entre versões.

Question: Quais jogos fazem parte do app, e o que um jogo novo precisa ter para entrar?

## Decision Outcome

**Treze jogos na mesma lagoa**

Todos usam sapos e folhas, e todos jogam na mesma sala, menos a Trilha do Sapo, por enquanto só para um. A quantidade de jogadores abaixo vale para a sala.

### Details

| Jogo | Jogadores | Sozinho | Objetivo |
|---|---|---|---|
| Disputa | 1 a 5 | Sim | Pegar mais vaga-lumes; os pulos só desempatam |
| Equipe | 2 a 5 | Não | Somar pontos num placar só |
| Batalha dos Sapos | 2 | Contra o computador | Achar os sapinhos escondidos do outro |
| Jogo da Memória | 1 a 5 | Sim | Achar mais pares |
| Quiz do Brejo | 1 a 5 | Sim | Pular na resposta certa |
| Dança das Folhas | 2 a 5 | Contra o computador | Não ficar sem folha quando a música para |
| Corrida da Lagoa | 2 a 5 | Contra o computador | Chegar primeiro à flor gigante |
| Trilha do Sapo | 1 | Sim | Ir o mais longe que quiser no percurso visto de lado, de flor gigante em flor gigante |
| Pega-pega do Jacaré | 2 a 5 | Contra o computador | Fugir do jacaré e juntar moedas; os papéis giram |
| Esconde-esconde de Vaga-lume | 1 a 5 | Contra o computador | Achar o vaga-lume pelo brilho |
| Pesca de Libélulas | 1 a 5 | Sim | Pegar libélulas com a língua |
| Palavra do Sapo | 1 a 5 | Sim | Descobrir a mesma palavra que todos, em poucos palpites |
| Forca da Lagoa | 1 a 5 | Contra o computador | Descobrir a palavra que outro escolheu, letra por letra |

Regras combinadas com o dono do projeto, que não devem mudar sem nova decisão:

- **Disputa e Equipe:** folha ocupada bloqueia outro sapo, exceto a flor gigante do modo Equipe, onde cabem dois. Folhas novas surgem durante a partida. O vaga-lume voa e pousa em folhas aleatórias, e só vale pontos pousado. Ele é o objetivo: pular sem mirar não deve render mais do que ir atrás dele.
- **Quiz do Brejo:** as folhas com as respostas só devem subir quando a pergunta já apareceu em todos os aparelhos. Quem demora demais deixa de segurar os outros. Nenhuma pergunta do banco deve voltar antes de todas as do mesmo ritmo saírem, contando o que cada um da sala já viu no próprio aparelho.
- **Esconde-esconde de Vaga-lume:** quanto menos saltos até achar o vaga-lume, mais pontos.
- **Palavra do Sapo:** todos jogam a mesma palavra, ao mesmo tempo. A dica e o "Como jogar" ficam como na versão `2740`: a dica aparece conforme o ritmo, no momento definido em [Palavra do Sapo](../../../../Design/PalavraDoSapo.md).
- **Jogo da Memória:** é individual, por turnos. Quem acerta joga de novo; quem erra passa a vez.
- **Forca da Lagoa:** um jogador inventa a palavra e os outros chutam em turnos. Quem está adivinhando não vê os chutes dos outros, só quantas letras cada um já acertou, sem saber quais. Quem inventou a palavra vê os chutes de todos.
- **Trilha do Sapo:** setas do lado esquerdo e botão de pulo do direito, com o mesmo visual de brinquedo dos outros jogos. O caminho deve ser novo em cada partida, e cada tela deve ser criada a partir de uma semente enquanto a anterior acaba, como no River Raid do Atari. A mesma semente deve dar sempre a mesma trilha, e todo trecho deve poder ser atravessado nos três ritmos. A flor gigante faz o papel da ponte: a trilha continua em outro trecho, um pouco mais difícil, até a pessoa parar. Enquanto for só para um, não deve aparecer na escolha, na lista de próximos nem na votação da sala.

Opção guardada para o futuro, fora do app:

- **Palavra do Sapo, explicações extras:** o [PR 45](https://github.com/talessc74/Lagoa/pull/45) explica melhor a dica e a letra amarela. Em 2026-12-26 o dono do projeto decidiu não juntá-lo, porque o app já tinha dica e "Como jogar". O PR deve ficar aberto, sem ir para o `main`, até nova decisão dele.

Um jogo novo deve ter:

- nome, frase curta, quantidade de jogadores, simulação animada e regras em "Como jogar";
- os três ritmos (Calmaria, Brisa e Correnteza), quando a dificuldade fizer sentido;
- funcionamento conforme [_local-adr-policy-002](../../adrs/integration/002-partida-em-rede-local.md), quando jogar em sala;
- uma linha na tabela acima.

Números finos (pontos, tempos, velocidades) ficam no código e nas regras de cada jogo, e podem ser ajustados sem mudar esta policy.

## References

- [Batalha dos Sapos](../../../../Design/BatalhaDosSapos.md), [Dança das Folhas](../../../../Design/DancaDasFolhas.md), [Corrida da Lagoa](../../../../Design/CorridaDaLagoa.md), [Pega-pega do Jacaré](../../../../Design/PegaPegaDoJacare.md), [Pesca de Libélulas](../../../../Design/PescaDeLibelulas.md), [Palavra do Sapo](../../../../Design/PalavraDoSapo.md), [Forca da Lagoa](../../../../Design/ForcaDaLagoa.md), [Trilha do Sapo](../../../../Design/TrilhaDoSapo.md) - regras detalhadas
- [PR 56](https://github.com/talessc74/Lagoa/pull/56) - Trilha do Sapo com caminho criado ao vivo
- [PR 25](https://github.com/talessc74/Lagoa/pull/25) - Quiz espera todos
- [PR 27](https://github.com/talessc74/Lagoa/pull/27) - vaga-lume vale mais que pular sem mirar
- [PR 30](https://github.com/talessc74/Lagoa/pull/30) - menos saltos, mais pontos
- [PR 39](https://github.com/talessc74/Lagoa/pull/39) - Forca com chutes em segredo
- [PR 40](https://github.com/talessc74/Lagoa/pull/40) - Palavra do Sapo
- [README](../../../../README.md) - regras dos demais jogos e passo a passo para somar um jogo
- [_local-bdr-policy-003 - Tela inicial](003-tela-inicial.md)
