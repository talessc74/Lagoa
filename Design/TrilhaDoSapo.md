# Trilha do Sapo

Percurso visto de lado: o sapinho anda, pula vales, atravessa lagoas de folha em folha e
chega à flor gigante. O caminho é novo em cada partida. Para um jogador. A corrida em sala fica para depois.

## Regras

- Setas do lado esquerdo para andar; o botão laranja do lado direito pula. Segurar faz ir
  mais alto.
- **Vale e lagoa:** quem cai volta numa bolha para a última margem firme. Não há vidas, e os
  vaga-lumes já pegos continuam valendo.
- **Folha rachada:** desce se o sapo demorar em cima dela e sobe de novo depois.
- **Flor-de-lótus:** mola para subir o barranco.
- **Caracol:** de lado, empurra, mas nunca para fora da margem; por cima, a casca faz quicar.
- **Vaga-lumes:** são 20, todos opcionais.
- Não há relógio na tela. O tempo só aparece no fim.

| Ritmo | Folha rachada espera | Folhas da lagoa | Caracóis |
|---|---|---|---|
| Calmaria | 1,1 s | balançam pouco | parados |
| Brisa | 0,6 s | balançam | andam |
| Correnteza | 0,35 s | balançam mais | andam mais rápido |

## Caminho novo a cada partida

`TrailMaker` monta a trilha com uma semente de 16 bits, sorteada no começo de cada partida e em
"Recomeçar" e "De novo". São 65.536 trilhas possíveis, e a mesma semente dá sempre a mesma.

- São 10 telas. Cada uma tem a própria semente, tirada da semente da partida e do número dela, e
  sorteia as suas medidas com uma recorrência de números inteiros (LCG).
- Há cinco tipos: **obstáculo** (morro com tronco ou caracol), **vale**, **lagoa** (3 a 5 folhas),
  **folhas altas** sobre um vale largo e **barranco** com flor-de-lótus. Cada metade da trilha traz
  um de cada, embaralhados, e a primeira tela é sempre um obstáculo em terra.
- Cada tela tem 2 vaga-lumes, 20 no total.
- O ritmo não muda o caminho, só o que se mexe nele.
- As medidas cabem no pulo: em terra plana ele alcança uns 108, e o vale mais largo tem 86.
  Quem aumentar uma faixa de sorteio precisa conferir as trilhas de novo.

`TrailLevel.first` é uma trilha desenhada à mão. Ela aparece na simulação da tela de escolha e
serve de base aos testes da física.

## Controles e câmera

- Os botões têm o mesmo tamanho no iPhone e no iPad; no iPad ficam mais altos, perto de onde
  a mão segura.
- A área que aceita o toque é a metade da tela, não o desenho. O lado em que o dedo encostou
  decide o que ele faz, então ele pode escorregar de uma seta para a outra.
- O pulo ainda vale 0,1 s depois da beirada, e um toque até 0,13 s adiantado vale ao pousar.
- A câmera segue a altura do último chão, não a do pulo. Assim os botões ficam sobre a terra e
  a água, sem cobrir as folhas.

## Onde está

- `Models/TrailModels.swift`: fase, física e câmera, só contas
- `Models/TrailMaker.swift`: gerador das trilhas
- `Models/TrailControls.swift`: lugar dos botões e leitura dos dedos
- `Services/TrailEngine.swift`: relógio, pausa e fim
- `Views/TrailArenaView.swift`, `Views/Components/TrailSceneView.swift`
- `Views/GamePicker/TrailPreview.swift`: simulação, gravada pelo próprio jogo

`TrailMakerTests` percorre sozinho uma amostra de trilhas sorteadas até a flor, nos três ritmos, e
falha se alguma ficar impossível.
