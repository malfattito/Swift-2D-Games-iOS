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
    SGSurface+iOS.swift        Host iOS (#if os(iOS)): UIView + CALayer + toque
    ...                        Render/lógica/áudio/assets (CoreGraphics, CoreText,
                               ImageIO, AVFoundation) — já portáveis
  Game/                Jogo compartilhado: cenas, Resources, registro de cenas
    Cena*.swift, Cenas.swift, GameResources.swift, GameEntry.swift
    Resources/Images, Resources/Sounds
  AppiOS/              App iOS (UIKit) — só no alvo Xcode
    AppDelegate.swift          @main, cria a janela e o GameViewController
    GameViewController.swift   Liga motor + superfície + input, sobe o laço
    GameControlsView.swift     D-pad + tiro + voltar, na tela
Package.swift          Compila o código COMPARTILHADO (macOS host) p/ verificação
project.yml            XcodeGen: gera o app iOS (o SwiftPM não faz .app iOS)
```

## O que mudou em relação ao desktop

- `SGWindowManager` foi dividido em **núcleo portável** (só CoreGraphics/CoreText/
  ImageIO) + **host de plataforma** via `SGRenderSurface`. O blit já era por
  `CALayer` (GPU, `magnificationFilter = .nearest`), que existe igual no iOS.
- Entrada por **toque** alimenta o mesmo `SGInputManager`: a posição do toque vira o
  "mouse" do motor (a posição do toque move o menu e clica), e os controles na
  tela geram os mesmos
  `keyCodes` de hardware (`KEY_LEFT`, `KEY_SPACE`, ...) que as cenas já esperam.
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

- **Menu / seleção:** toque na tela (a mira segue o dedo, o toque clica).
- **Jogo:** D-pad (inferior esquerdo) move, botão redondo (inferior direito)
  atira; no game over, o mesmo botão reinicia. **ESC** (superior esquerdo) volta
  ao menu.
