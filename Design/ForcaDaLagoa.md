# Forca da Lagoa: regras

Um jogador escolhe a palavra e os outros tentam acertar, de 1 a 4 sapos. Os números ficam em
`LagoaParty/Models/HangmanModels.swift`; as regras, no `HangmanEngine`.

- Quem escolhe escreve a palavra secreta no próprio aparelho e, se quiser, uma dica curta.
  Também pode tocar em **Sortear**: o jogo escolhe uma palavra da lista, com dica.
- Vale de 3 a 16 letras, até 3 palavras, com acento, espaço e hífen. Número e sinal não valem.
- Os outros chutam uma letra de cada vez, na ordem da sala, começando por quem vem depois de
  quem escolheu. A tecla sem acento acha a letra com acento (A acha Ã, C acha Ç).
- Letra certa: +2 cada vez que ela aparece, e o mesmo jogador chuta de novo.
- Letra errada: uma folha da ponte afunda e a vez passa.
- Quem acha a última letra ganha +5. Se as folhas acabarem antes, o sapo cai na água
  ("Tchibum!") e quem escolheu ganha +5.
- Depois, outro escolhe. Cada um escolhe uma vez (em dupla, duas). Sozinho são 5 rodadas,
  e o computador escolhe sem repetir palavra.

| Ritmo | Folhas (chances) | Palavras do computador |
|---|---|---|
| Calmaria | 8 | curtas (SAPO, LAGOA) |
| Brisa | 6 | médias (TARTARUGA, PIPOCA) |
| Correnteza | 5 | compridas (VAGA-LUME, ORNITORRINCO) |

Tempos: 60 s para escrever (depois disso o jogo sorteia) e 20 s para cada chute quando há mais
de um chutando (acabou, passa a vez, sem afundar folha). Chutando sozinho não há relógio.

## Entre aparelhos

A palavra fica só no anfitrião e no aparelho de quem escolheu. Os outros recebem só as letras
já achadas no lugar (e o tamanho da palavra). A palavra inteira vai para todos no fim da rodada.
O cliente só pede "escolhi esta palavra", "sorteia" ou "chuto esta letra": quem confere a
palavra, decide os pontos e passa a vez é o anfitrião.
