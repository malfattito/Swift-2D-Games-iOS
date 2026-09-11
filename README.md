# 2D-Games-Swift-iOS

Porte para **iOS** do motor 2D **SGames2D** (Swift/Core Graphics), a partir do
[Swift-2D-Games-Desktop](../Swift-2D-Games-Desktop). O motor foi mantido
cross-platform: quase todo o código é compartilhado, e só a camada de host
(janela/view/entrada) é específica de plataforma.

## Estrutura

```
Sources/
  SGames2D/            Motor (cross-platform)
    SGWindowManager.swift      Núcleo portável: back buffer, drawString, present
    SGSurface+iOS.swift        Host iOS (#if os(iOS)): UIView + CALayer + gestos
    SGTouchScreen.swift        Entrada de toque/gestos (portável, alimentada pelo host)
    SGAccelerometer.swift      Inclinação do aparelho (CoreMotion; no-op fora do iOS)
    SGGyroscope.swift          Velocidade angular (CoreMotion; no-op fora do iOS)
    SGAudioSession.swift       Sessao de audio iOS/tvOS (silencioso, interrupcoes)
    SGLog.swift                Log do motor (os.Logger + stderr)
    ...                        Render/lógica/áudio/assets (CoreGraphics, CoreText,
                               ImageIO, AVFoundation) — já portáveis
  Game/                Jogo compartilhado: cenas, Resources, registro de cenas
    Cena*.swift, Cenas.swift, GameResources.swift, GameEntry.swift
    Resources/Images, Resources/Sounds
  AppiOS/              App iOS (UIKit) — só no alvo Xcode
    AppDelegate.swift          @main, cria a janela e o GameViewController
    GameViewController.swift   Liga motor + superfície + toque, inicia sensores
Package.swift          Compila o código COMPARTILHADO (macOS host) p/ verificação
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
```

## Controles (iOS)

- **Menu / seleção:** toque na tela (a mira segue o dedo, o toque seleciona).
  O botão de sair volta à tela de abertura (um app iOS não se encerra sozinho).
- **Jogo:** incline o aparelho para mover o avião; **toque na tela para atirar**.
  **Dois dedos** voltam ao menu; no game over, **um toque** reinicia.
- **Demais telas (créditos, controles, iso, top-down):** um toque volta ao menu.

> Nota: em `CenaGame` os sinais do acelerômetro (`sensibilidade`/eixos) podem
> precisar de ajuste conforme a orientação real do aparelho (LandscapeLeft/Right);
> o mapeamento está isolado em `trataEventos()` com uma constante de sensibilidade.
