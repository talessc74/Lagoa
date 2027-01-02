# Trilha do Sapo

Percurso visto de lado: o sapinho anda, pula vales, atravessa lagoas de folha em folha e
chega à flor gigante. Uma fase, para um jogador. A corrida em sala fica para depois.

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
- `Models/TrailControls.swift`: lugar dos botões e leitura dos dedos
- `Services/TrailEngine.swift`: relógio, pausa e fim
- `Views/TrailArenaView.swift`, `Views/Components/TrailSceneView.swift`
- `Views/GamePicker/TrailPreview.swift`: simulação, gravada pelo próprio jogo

Para mudar a fase, edite `TrailLevel.first`. `TrailRunTests` procura sozinho um caminho até a
flor nos três ritmos e falha se a fase ficar impossível.
