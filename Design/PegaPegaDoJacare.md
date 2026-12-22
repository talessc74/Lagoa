# Pega-pega do Jacaré — regras

Um jogador é o jacaré; os outros são sapos. Para 2 a 4 jogadores, ou 1 com
dois sapos do computador no treino. Tema, nomes, arte e sons são do Lagoa Party.

## Como se joga

- **Jacaré:** arrasta o dedo (ou toca) na água e ele nada até lá. Pega um sapo
  quando a cabeça encosta nele.
- **Sapo:** toca numa folha com o círculo tracejado para pular. No ar, ninguém
  pega. Um toque no meio do pulo fica guardado para o pouso.
- Quem é pego volta 2 s depois, na folha livre mais longe do jacaré, com uma
  bolha que protege por 2 s. O jacaré para 1,2 s para dar risada.

## Pontos

| O quê | Pontos |
|---|---|
| Sapo pousa numa folha com moeda | +10 |
| Jacaré pega um sapo | +30 |
| Sapo termina a rodada sem ser pego | +50 |

Ganha quem somar mais pontos no fim de todas as rodadas.

## Rodadas

O tempo da partida é dividido por igual, e todos são jacaré o mesmo número de
vezes. Cada rodada dura pelo menos 20 s. Quem começa de jacaré muda a cada
partida; no treino, começa o computador.

O ritmo muda a velocidade do jacaré: Calmaria 0,26, Brisa 0,34 e Correnteza
0,42 alturas da lagoa por segundo. No treino, muda também a esperteza do
computador. Os valores saíram de partidas simuladas entre computadores: na
Brisa, jacaré e sapo fazem por volta de 100 pontos a cada 30 s.

## Tom

Pega-pega de quintal: o jacaré é gordinho, tem só dois dentinhos e ri quando
pega alguém. Nada de mordida nem de sapo machucado.

## Rede

O anfitrião simula tudo e manda a lagoa inteira ~16 vezes por segundo
(`tagState`). Os outros aparelhos só pedem jogadas (`tagMove`). Quem sai da sala
some da lagoa; se era o jacaré, começa a rodada do próximo. Quem chega no meio
assiste até a partida seguinte.
