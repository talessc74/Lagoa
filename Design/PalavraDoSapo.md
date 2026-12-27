# Palavra do Sapo: regras

Jogo de descobrir a palavra, de 1 a 5 sapos. Os números ficam em
`LagoaParty/Models/FrogWordModels.swift`; as regras, no `FrogWordEngine`.

- O jogo sorteia uma palavra e **todos procuram a mesma, ao mesmo tempo**, cada um na sua tela.
- Cada um tem 6 palpites. As letras do palpite ganham cor e forma:
  - verde e redonda: está na palavra, neste lugar;
  - amarela com setinhas: está na palavra, em outro lugar;
  - quadrada e apagada: não está. Letra repetida só conta quantas vezes aparece na palavra.
- Qualquer combinação de letras vale como palpite; o jogo não confere se a palavra existe.
  Palpite repetido ou com letra faltando não gasta chance.
- Acento não conta: A serve para Ã, C serve para Ç.
- Descobrir no 1º palpite vale 10 pontos, e cada palpite a mais tira 1. O primeiro que descobre
  ganha +3 (só com mais de um jogador).
- São 3 palavras por partida, sem repetir. Ganha quem somar mais pontos.

| Ritmo | Palavra | Dica |
|---|---|---|
| Calmaria | 4 letras | desde o começo |
| Brisa | 5 letras | depois do 2º palpite |
| Correnteza | 6 letras | depois do 3º palpite |

Na sala, o ritmo vem dos ajustes. Sozinho, o jogador escolhe 4, 5 ou 6 letras no alto da
tela, até o primeiro palpite da partida: a troca sorteia outra palavra na hora, e a dica segue a
tabela. A escolha fica guardada para a próxima vez e não muda o ritmo dos outros jogos.

Tempos: 180 s por palavra com mais de um jogador. Quando alguém descobre, os outros têm no
máximo 45 s. Sozinho não há relógio.

## Entre aparelhos

A palavra fica só no anfitrião até o fim da rodada, e a dica só vai quando o jogador pode vê-la.
Cada aparelho recebe os próprios palpites e, dos outros, apenas quantos já deram e se
descobriram. O cliente pede "este é meu palpite número N da rodada R"; pedido repetido ou
atrasado é ignorado, para não gastar chance.
