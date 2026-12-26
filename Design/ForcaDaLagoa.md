# Forca da Lagoa: regras

Um jogador escolhe a palavra e os outros tentam acertar, de 1 a 5 sapos. Os números ficam em
`LagoaParty/Models/HangmanModels.swift`; as regras, no `HangmanEngine`.

- Quem escolhe escreve a palavra secreta no próprio aparelho e, se quiser, uma dica curta.
  Também pode tocar em **Sortear**: o jogo escolhe uma palavra da lista, com dica.
- Vale de 3 a 16 letras, até 3 palavras, com acento, espaço e hífen. Número e sinal não valem.
- Os outros chutam uma letra de cada vez, na ordem da sala, começando por quem vem depois de
  quem escolheu. O chute é segredo: cada um tem a própria palavra em tracinhos, o próprio
  teclado e as próprias folhas. Quem chuta vê dos outros só quantas letras acharam ("3 de 7").
  Quem escolheu vê as letras de cada um, certas e erradas, e as folhas que restam. A tecla sem acento acha a letra com acento (A acha Ã, C acha Ç).
- Letra certa: +2 cada vez que ela aparece, e o mesmo jogador chuta de novo.
- Letra errada: uma folha da ponte de quem chutou afunda e a vez passa. Sem folhas, ele
  espera a próxima rodada e os outros continuam.
- Quem completa a palavra primeiro ganha +5 e a rodada acaba. Se as folhas de todos
  acabarem antes ("Tchibum!"), quem escolheu ganha +5.
- Depois, outro escolhe. Cada um escolhe uma vez (em dupla, duas). Sozinho são 5 rodadas,
  e o computador escolhe sem repetir palavra.

| Ritmo | Folhas de cada um (chances) | Palavras do computador |
|---|---|---|
| Calmaria | 8 | curtas (SAPO, LAGOA) |
| Brisa | 6 | médias (TARTARUGA, PIPOCA) |
| Correnteza | 5 | compridas (VAGA-LUME, ORNITORRINCO) |

Tempos: 60 s para escrever (depois disso o jogo sorteia) e 20 s para cada chute quando há mais
de um chutando (acabou, passa a vez, sem afundar folha). Se os outros já ficaram sem folhas, o tempo
esgotado afunda uma folha de quem sobrou, para a rodada não parar. Com um só chutando desde
o começo não há relógio.

## Entre aparelhos

A palavra fica só no anfitrião e no aparelho de quem escolheu. Cada um
recebe só as próprias letras no lugar, os próprios chutes e as próprias folhas, mais o
tamanho da palavra e quantas letras cada jogador achou. Só o aparelho de quem escolheu recebe
os chutes de todos. A palavra inteira vai para todos no fim da rodada.
O cliente só pede "escolhi esta palavra", "sorteia" ou "chuto esta letra": quem confere a
palavra, decide os pontos e passa a vez é o anfitrião.
