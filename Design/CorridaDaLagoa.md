# Corrida da Lagoa

Corrida de pulos da margem até a flor gigante. De 2 a 4 sapos em rede, ou uma
criança sozinha contra três sapos do computador (Pipoca, Bolota e Pingo).

## Regras

- Cada sapo tem a sua raia, com duas fileiras de folhas. A pista é igual para todos.
- Toque numa folha à frente para pular. Só dá para pular nas que estão acesas.
- **Folha comum:** firme.
- **Folha rachada:** afunda pouco depois do pouso. Quem cai volta para a última folha
  que não afunda. Nunca há duas rachadas na mesma coluna, então sempre existe outro caminho.
- **Correnteza:** as folhas vão e vêm. Pule quando uma chegar perto; tocar cedo demais só
  faz a tela tremer, sem castigo.
- **Flor-de-lótus:** o próximo pulo alcança duas colunas.
- Tocar durante o pulo já marca a próxima folha.
- Quem chega primeiro ganha. A corrida acaba quando todas as pessoas chegam, ou 12 s
  depois do primeiro.

| Ritmo | Folhas | Trechos de correnteza | Rachada afunda em |
|---|---|---|---|
| Calmaria | 16 | 2 | 1,8 s |
| Brisa | 20 | 3 | 1,4 s |
| Correnteza | 26 | 4 | 1,1 s |

## Rede

O anfitrião decide tudo. O cliente pede o pulo (`raceJump`) e recebe a foto da corrida
(`raceState`) a cada mudança e a cada meio segundo, para acertar o relógio das folhas que
balançam. Para compensar o atraso da rede, o anfitrião aceita pulos do cliente com uma
pequena folga no alcance.

## Onde está

- `Models/RaceModels.swift`: pista e regras puras
- `Services/RaceEngine.swift`, `RaceBot.swift`, `RaceFeedback.swift`
- `Views/RaceArenaView.swift`, `Views/Components/RaceTrackView.swift`
- `Views/GamePicker/RacePreview.swift`: simulação da tela de escolha
