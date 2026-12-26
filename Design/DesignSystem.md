# Lagoa Party — Bases do Design System

Versão 0.1 (21/12/2026). Fonte visual: mockup aprovado das telas Lobby, Arena e Pódio.
Direção de arte própria: quente, aconchegante, com cara de brinquedo. Nenhum
personagem, logo ou arte de outra obra.

## Princípios

1. **Brinquedo, não interface.** Formas cheias e arredondadas, volume suave
   (um brilho no alto à esquerda, sombra macia embaixo), contorno escuro fino
   só onde ajuda a leitura.
2. **Quente por fora, fresco no centro.** Superfícies em creme e madeira; a
   lagoa (teal) é o único grande campo frio, para o jogo saltar aos olhos.
3. **Legível a um braço de distância.** Partidas são em grupo, com o iPad na
   mesa: tipos grandes, alvos de toque grandes, contraste alto.

## Tokens

### Cores

| Token | Hex | Uso |
|---|---|---|
| `surface.cream` | `#FFF4E2` | Fundo das telas, cartões |
| `text.primary` | `#3A2416` | Texto, pupilas, contornos de destaque |
| `surface.wood` | `#A86B43` | Molduras, placas, HUD |
| `action.primary` | `#C9511C` | Botão principal (texto creme por cima, ≥ 18 pt bold) |
| `action.primaryStrong` | `#B8481A` | Laranja para texto creme pequeno, estado pressionado |
| `pond.water` | `#2E837C` | Água da lagoa |
| `pond.waterLight` | `#5CC2B4` | Reflexo/luz na água |
| `pond.waterDeep` | `#1D5F5B` | Bordas e sombra da água |
| `pad.light` | `#C2E77F` | Vitória-régia (centro) |
| `pad.base` | `#7DBF4E` | Vitória-régia (borda interna) |
| `pad.rim` | `#5E9A38` | Vitória-régia (aro) |
| `accent.blush` | `#F28C7A` | Bochechas, detalhes fofos |
| `accent.lotus` | `#F7A7B4` | Flor da lagoa |
| `glow.sun` | `#FFD9A0` | Luz quente (só como brilho translúcido) |

Cores dos sapos (jogadores) — diferem também em luminosidade, não só no matiz:

| Token | Hex |
|---|---|
| `frog.green` | `#3FA34D` |
| `frog.blue` | `#2BA6C4` |
| `frog.yellow` | `#F2B429` |
| `frog.purple` | `#9B5DE5` |
| `frog.pink` | `#FFB3CF` |

Enfeites do sapo, escolhidos em "Seu sapo" e iguais em todas as cores
(`AccessoryDrawing`): lacinho rosa na lateral da cabeça, inclinado acima de um olho, sem cobri-lo (Menina) e gravata borboleta vermelha de
bolinhas embaixo da boca (Menino). Sem escolha, o sapo fica sem enfeite. Na água, com
só a cabeça de fora, a gravata não aparece.

| Token | Hex | Uso |
|---|---|---|
| `accessory.ribbon` | `#F0568C` | Alças do lacinho |
| `accessory.ribbonDark` | `#C93A6E` | Nó e pontas do lacinho |
| `accessory.tie` | `#D8392B` | Gravata |
| `accessory.tieDark` | `#A82519` | Nó da gravata |

Contraste (WCAG): `text.primary` sobre `surface.cream` ≈ 13.4:1. Texto creme
sobre `action.primary` ≈ 4.1:1: passa só para texto grande (≥ 18 pt bold),
então botões laranja usam rótulo de 18 pt bold ou mais. Para texto creme menor
sobre laranja, usar `action.primaryStrong` `#B8481A` (≈ 4.8:1).

### Tipografia

| Token | Fonte | Uso |
|---|---|---|
| `font.display` | Baloo 2, ExtraBold | Títulos, placar, nomes de tela |
| `font.body` | Nunito, Semibold/Bold | Texto corrido, chat, botões |

Escala (pt): 13 · 15 · 17 · 22 · 28 · 36 · 48. Corpo mínimo 15 no iPhone.

### Forma

| Token | Valor | Uso |
|---|---|---|
| `radius.sm` | 10 | Chips, campos |
| `radius.md` | 16 | Botões |
| `radius.lg` | 24 | Cartões, painéis |
| `radius.pill` | 999 | Botões principais grandes, badges |
| `border.toy` | 3 pt, cor do objeto escurecida ~35% | Contorno estilo brinquedo |
| `shadow.toy` | y 4, blur 0, `text.primary` 25% | Sombra "dura" de brinquedo para botões |
| `shadow.soft` | y 8, blur 16, `text.primary` 15% | Cartões flutuando |

### Espaço

Base 4 pt: 4 · 8 · 12 · 16 · 24 · 32 · 48. Alvo de toque mínimo 44×44 pt.

### Movimento

| Token | Valor | Uso |
|---|---|---|
| `motion.hop` | spring(response 0.35, damping 0.6) | Pulo do sapo, botões |
| `motion.settle` | easeOut 0.25 s | Painéis entrando |
| Reduzir Movimento | trocar pulos por fade de 0.15 s | Acessibilidade |

## Ícone do app

- Arquivo: `LagoaParty/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`
  (1024×1024, RGB sem transparência, sem cantos arredondados: o iOS aplica a máscara).
- Fonte editável: `Design/AppIcon.svg`.
- Conteúdo: sapinho verde (`frog.green`) sentado numa vitória-régia, água
  teal com reflexo quente no canto superior direito e uma flor de lótus.
- Testado em 40, 60, 120 e 180 px: olhos e sorriso continuam legíveis.
