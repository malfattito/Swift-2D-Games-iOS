# 2D-Games-Swift-iOS

Porte para **iOS** do motor 2D **SGames2D** (Swift/Core Graphics), a partir do
[Swift-2D-Games-Desktop](../Swift-2D-Games-Desktop). O motor foi mantido
cross-platform: quase todo o código é compartilhado, e só a camada de host
(janela/view/entrada) é específica de plataforma.

## Estrutura

```
Sources/
  SGames2D/            Motor: core portável (sem UIKit/AppKit/CoreMotion/Metal)
    SGWindowManager.swift      Back buffer, drawString, present (SGRenderSurface)
    SGEngine.swift             Laço, cenas, pausa/retomada
    SGTouchScreen.swift        Entrada de toque/gestos (alimentada pelo host)
    SGAccelerometer.swift      Inclinação do aparelho (valor; alimentado pelo host)
    SGGyroscope.swift          Velocidade angular (valor; alimentado pelo host)
    SGLog.swift                Log do motor (os.Logger + stderr)
    ...                        Render/lógica/áudio/assets (CoreGraphics, CoreText,
                               ImageIO, AVFoundation)
  SGames2DHost/        Host Apple (#if os(iOS)/os(tvOS); compila vazio no macOS)
    SGSurface+iOS.swift        UIView + CALayer + gestos → SGTouchScreen
    SGAudioSession.swift       Sessão de áudio (silencioso, interrupções)
    SGMotionDriver.swift       CoreMotion → SGAccelerometer/SGGyroscope
  Game/                Jogo compartilhado: cenas, Resources, registro de cenas
    Cena*.swift, Cenas.swift, GameResources.swift, GameEntry.swift
    Resources/Images, Resources/Sounds
  AppiOS/              App iOS (UIKit) — só no alvo Xcode
    AppDelegate.swift          @main, cria a janela e o GameViewController
    GameViewController.swift   Liga motor + superfície + toque + sensores + ciclo de vida
  SGames2DTesting/     SGRecordingRenderer + listas de desenho (formato dos goldens Dart)
Tests/SGames2DTests/   Testes headless (swift test): cenas, motor, núcleo, goldens
tool/check_core_imports.sh  Falha se core/jogo importarem frameworks de plataforma
docs/ARCHITECTURE.md   Camadas, quadro, threads, testes
Package.swift          Compila e testa o código COMPARTILHADO (macOS host)
project.yml            XcodeGen: gera o app iOS (o SwiftPM não faz .app iOS)
```

## O que mudou em relação ao desktop

- `SGWindowManager` foi dividido em **núcleo portável** (só CoreGraphics/CoreText/
  ImageIO) + **host de plataforma** via `SGRenderSurface`. O blit já era por
  `CALayer` (GPU, `magnificationFilter = .nearest`), que existe igual no iOS.
- **Sem mouse/teclado**: o `SGInputManager` foi removido. No lugar entram classes
  iOS-nativas — **`SGTouchScreen`** (posição, arrasto, toque curto/longo, toque com
  dois dedos, pinça), **`SGAccelerometer`** e **`SGGyroscope`** (CoreMotion). O host
  iOS reconhece os gestos (UIKit) e os escreve na `SGTouchScreen` em coordenadas do
  back buffer; os sensores são lidos direto do motor (`engine.accelerometer`).
- **Menus por toque, jogo por inclinação**: o menu é navegado tocando os botões; no
  jogo o **acelerômetro** inclina para mover o avião e **tocar a tela atira**.
- Sem janela/tela cheia/menu (conceitos macOS): iOS é sempre tela cheia, paisagem.

## Build

**Apps (Xcode, XcodeGen):** `Games2D` (iOS), `Games2DTV` (Apple TV) e
`Games2DMac` (Mac) no mesmo projeto, sobre os mesmos módulos.

**App iOS (Xcode):**
```sh
xcodegen generate
open 2D-Games-Swift-iOS.xcodeproj
# selecione um simulador e rode (Cmd+R)
```
Ou por linha de comando:
```sh
xcodebuild -project 2D-Games-Swift-iOS.xcodeproj -scheme Games2D \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' build
```

**Código compartilhado (verificação no macOS):**
```sh
swift build
swift test                      # cenas headless + núcleo
tool/check_core_imports.sh      # regra de dependência
swiftlint lint --strict         # estilo (config em .swiftlint.yml)
```
O CI (`.github/workflows/ci.yml`) roda tudo isso e o build do app no simulador.

## A amostra: menu e quatro modalidades

Como o `example/` do motor Dart, o app é um menu com quatro jogos, todos
controlados pelo **acelerômetro** (inclinar o aparelho) e pelo **toque na
tela**. Um toque com **dois dedos** calibra a inclinação (a posição atual do
aparelho vira o "parado"). Controle físico e teclado (Mac) continuam valendo
pelo mesmo `SGInputMap`.

| Modalidade | Cena | Inclinar | Tocar |
|---|---|---|---|
| Shooter Vertical | `CenaGame` | move o avião | atira (segurar mantém o fogo) |
| Plataforma do Gato | `CenaGato` | corre | pula; soltar cedo encurta o pulo |
| Mundo Isométrico | `CenaIso` | anda célula a célula na direção inclinada | numa célula: o gato vai até ela por A* |
| Cidade Top-Down | `CenaTopDown` | vira o carro (para a frente acelera, para trás freia e dá ré) | segurar o dedo acelera |

- **Menu:** toque num item (o dedo sobre um item o foca; a mira segue o dedo).
  "Sair" volta à tela de abertura (um app iOS não se encerra sozinho).
- **Créditos e Controles:** um toque volta ao menu; a ação "voltar" (botão B,
  ESC) também.
- As cenas são escritas em unidades de design (1920x1080) e o viewport as leva
  a qualquer tela com letterbox (`fit`); o HUD fica dentro da zona segura.

Arte: shooter, gato (UnderCat) e sons do autor; cidade top-down "Junior" da
MakeMeDev; cubos isométricos `cubes_basic.png` CC0 de Screaming Brain Studios
(`Sources/Game/Resources/Images/isometric/LICENSE.txt`).

> Nota: os sinais do acelerômetro estão em `SGTilt` (`signX`/`signY`) e podem
> precisar de ajuste conforme a orientação real (LandscapeLeft/Right); o
> simulador não gera dados de acelerômetro.
