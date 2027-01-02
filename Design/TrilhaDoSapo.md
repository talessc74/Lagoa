# Trilha do Sapo

Percurso visto de lado: o sapinho anda, pula vales, atravessa lagoas de folha em folha e
chega à flor gigante. Dali a trilha continua, sempre por um caminho novo. Para um jogador. A corrida em sala fica para depois.

## Regras

- Setas do lado esquerdo para andar; o botão laranja do lado direito pula. Segurar faz ir
  mais alto.
- **Vale e lagoa:** quem cai volta numa bolha para a última margem firme. Não há vidas, e os
  vaga-lumes já pegos continuam valendo.
- **Folha rachada:** desce se o sapo demorar em cima dela e sobe de novo depois.
- **Flor-de-lótus:** mola para subir o barranco.
- **Caracol:** de lado, empurra, mas nunca para fora da margem; por cima, a casca faz quicar.
- **Vaga-lumes:** são 20 por trecho, todos opcionais.
- **Flor gigante:** passou por ela, começa outro trecho, um pouco mais difícil. A partida acaba
  em Pausa, "Terminar", que mostra flores, vaga-lumes, tempo e tombos.
- Não há relógio na tela. O tempo só aparece no fim.

| Ritmo | Folha rachada espera | Folhas da lagoa | Caracóis |
|---|---|---|---|
| Calmaria | 1,1 s | balançam pouco | parados |
| Brisa | 0,6 s | balançam | andam |
| Correnteza | 0,35 s | balançam mais | andam mais rápido |

## Trilha criada ao vivo

A ideia vem de River Raid (Atari, 1982), de Carol Shaw. O cartucho tinha 4 KB, e o rio não cabia
nele: cada bloco de 32 linhas era calculado logo antes de aparecer.

| River Raid | Trilha do Sapo |
|---|---|
| Semente de 16 bits, igual em toda partida | Semente de 16 bits, sorteada em cada partida |
| Guarda só as peças de transição do rio | Guarda só cinco tipos de tela |
| O bloco nasce antes de rolar para a tela | A tela nasce 1.000 unidades à frente do sapo |
| Seção de 32 blocos, com uma ponte no fim | Trecho de 10 telas, com uma flor gigante no fim |
| Seções retas e com ilhas se alternam | Cada metade do trecho traz os cinco tipos, embaralhados |
| O sorteio não muda; o rio pode estreitar mais | O sorteio não muda; os vãos podem abrir mais |
| Quem perde volta ao começo da seção | Quem cai volta à última margem |

Como funciona:

- `TrailRun` pede a próxima tela a `TrailMaker` quando o fim do que existe chega perto. Depois de
  cada flor, o que ficou longe atrás é esquecido: a memória não cresce com a distância.
- A semente do trecho seguinte sai da atual por um registrador de deslocamento. São 65.535
  trechos antes de repetir. Cada tela tira a sua semente da do trecho e do seu número.
- Os tipos de tela são **obstáculo** (morro com tronco ou caracol), **vale**, **lagoa** (3 a 5
  folhas), **folhas altas** sobre um vale largo e **barranco** com flor-de-lótus.
- O aperto cresce até o fim do terceiro trecho: vãos mais largos, mais troncos, caracóis e folhas
  rachadas. O ritmo escolhido não muda o caminho, só o que se mexe nele.
- As medidas cabem no pulo: em terra plana ele alcança uns 108, e o vale mais largo tem 86.
  Quem aumentar uma faixa de sorteio precisa conferir os trechos de novo.

Fontes: [entrevista de Carol Shaw](https://www.vintagecomputing.com/index.php/archives/800) e
[análise do cartucho](https://plicerin.github.io/riverraid-rom-port/).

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

`TrailMakerTests` percorre sozinho uma amostra de trechos até a flor, nos três ritmos, e falha se
algum ficar impossível.
