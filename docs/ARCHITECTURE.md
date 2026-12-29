# Arquitetura

## Camadas e a regra de dependência

```
Game (Sources/Game)              → usa a API pública do core; nada de UIKit
SGames2DHost (Sources/SGames2DHost) → UIView + CALayer + gestos, AVAudioSession,
                                     CoreMotion; implementa SGRenderSurface e
                                     alimenta SGTouchScreen/SGAccelerometer
SGames2D (Sources/SGames2D)      → core portável: Foundation, CoreGraphics,
                                   CoreText, ImageIO, AVFoundation (players), os
AppiOS (Sources/AppiOS)          → UIKit: AppDelegate + GameViewController, liga tudo
```

`tool/check_core_imports.sh` falha quando `Sources/SGames2D` ou `Sources/Game`
importam UIKit, AppKit, CoreMotion, Metal, GameController, SwiftUI ou usam
`AVAudioSession`, e quando qualquer um deles importa `SGames2DHost`. É o que
mantém o core compilável no macOS (`swift build`/`swift test`) e o que permite
hosts novos (tvOS, macOS unificado) sem tocar no motor. Espelha o
`tool/check_core_imports.dart` do motor Dart.

## Um quadro (Fase 2: passo fixo, uma só thread)

```
CADisplayLink (SGDisplayLinkDriver, thread principal, 60 ou 120 Hz)
  → engine.tick(dt real desde o último quadro)      dt limitado a 0,25 s (um passo,
                                                     no quadro seguinte à troca de cena)
    windowManager.applyPendingResolution()          tamanho novo da view, entre quadros
    loop.advance(dt) { step }                        0..maxUpdatesPerFrame passos de
                                                     fixedDeltaTime (1/60; o jogo usa 1/30)
      step(firstOfFrame):
        SGTimeManager.beginStep(fixedDeltaTime)      dt dos timers = o passo × timeScale
        touchScreen.beginFrame() | beginStep()       bordas promovidas SÓ no 1º passo;
                                                     passos seguintes as veem zeradas
        level.scheduler.update(dt)                   after/every da cena
        level.execute()                              lógica (pode trocar de cena → false:
                                                     os passos restantes do quadro caem)
        level.update()                               scroll das camadas, sprites, moveTo
    se rodou ≥ 1 passo e a cena é a mesma do início do quadro:
      clearBackBuffer → level.render() → presentFrame()   saveGState/restoreGState em par;
                                                          surface.present(CGImage) direto
    recordFrame(trabalho em ms, passos)              overlay SG_STATS: fps, passos, pico
```

Consequências:

- **A lógica anda o mesmo número de passos por segundo em qualquer tela.**
  Um quadro de 120 Hz alterna 0 e 1 passos (com passo de 1/60); um de 30 Hz
  roda 2. `LoopTests.testMesmaDistanciaEmQualquerTaxaDeQuadros` prova.
- **Um toque é visto exatamente uma vez**: as bordas ficam pendentes num
  quadro sem passo e são zeradas nos passos seguintes do mesmo quadro.
- **Sem passo, sem desenho**: a taxa de render segue a lógica (o CoreGraphics
  na CPU não rasteriza 120 quadros iguais). A interpolação entre passos, que
  usa `loop.alpha`, chega com o grafo de nós da Fase 4.
- **Salto de tempo limitado**: 10 s parado no depurador viram
  `maxUpdatesPerFrame` passos, não 600.

## Cenas e nós (Fase 4)

`SGSceneManager` guarda instâncias e fábricas por `SGSceneKey`, uma pilha
para push/pop (câmera salva por entrada) e um pedido pendente, aplicado no
início do próximo quadro quando a pré-carga terminou. A pré-carga decodifica
as imagens de `preloadImages()` em `DispatchQueue.global` e as entrega na
thread principal; o motor desenha a barra enquanto `scenes.isLoading`.

`SGNode` é a árvore: transformação relativa ao pai, `zIndex`, `velocity`,
behaviors. `update(dt)` grava a transformação do passo anterior; `render`
empilha a transformação interpolada por `renderer.interpolation`
(= `loop.alpha`) e desenha os filhos por `zIndex`. `SGSprite` é um nó com
`SGAnimationController`. Com interpolação, o motor desenha a cada quadro da
tela: lógica a 30 Hz, movimento a 60 ou 120 fps.

## Hosts (Fase 9)

```
SGGameHost (iOS/tvOS)        SGGameHostMac (macOS)
  SGSurfaceView (UIKit)        SGSurfaceViewMac (AppKit, flipped)
  toque/gestos → SGTouchScreen mouse → SGTouchScreen, teclado → SGInputState
  SGDisplayLinkDriver          SGDisplayLinkDriver (link da view; Timer no macOS 13)
  SGMotionDriver + SGTilt      —
  SGGameControllerDriver       SGGameControllerDriver
  SGUIKitHaptics               —
  SGAudioSession               —
  tvOS: safeAreaFraction 0.05, hasTouch = false
SGGameView (SwiftUI) → container → host no primeiro layout
```

Transições: `SGSceneManager` mantém `overlayAlpha`; `update(dt)` a avança,
`applyPending` espera a cobertura total, e o motor desenha o retângulo da
cor da transição depois do HUD.

## Metal (Fase 8)

```
SGMetalRenderer.begin        reset da SGRenderStack; scissor = área do design; quad de limpeza
drawX                        vértices em DESIGN (transformados na CPU) → batches por
                             (textura, scissor, profundidade de stencil)
pushClipRect alinhado        scissor (interseção); girado ou pushClipPolygon → stencil
                             (incrementa ao entrar, decrementa ao sair; teste "igual à profundidade")
end                          um passe: clear = tarjas, uniform design→NDC, um draw por batch,
                             present do drawable (ou espera, no alvo offscreen dos testes)
```

A rasterização na CPU do CoreGraphics escala com a área da tela; o Metal
escala com o número de vértices. O contrato é o mesmo, por isso os goldens
(gravador) valem para os dois backends, e `MetalTests` confere pixels num
alvo offscreen.

## Serviços (Fase 7)

```
SGEngineServices (injetado)      padrões
  assets: SGAssetService         SGImageAssetService   cache + refcount + preload + purge
  audio: SGAudioService          SGAVAudioService      handles por caminho + refcount + preload + fades,
                                                      sobre o SGAudioMixer
  storage: SGKeyValueStore       SGUserDefaultsStore   namespace
  haptics: SGHaptics             SGNoopHaptics (host: SGUIKitHaptics)
  clock: SGClock                 SGSystemClock
  sensors: SGSensorService       SGNoopSensors (host iOS: SGCoreMotionSensors)
```

Ciclo de vida dos assets: o gerenciador de cenas retém o manifesto
(`preloadImages`) ao entrar e libera ao sair; sons e músicas carregados por
`SGLevel.loadSound/loadMusic` são liberados em `free()`; o último dono a
soltar torna o handle mudo. Qualidade: `SGFrameStats` fecha uma janela por
segundo e `SGPerformanceGovernor.observe` decide o tier com histerese,
memória de upgrade falhado e o teto do aparelho (`thermalState`,
`isLowPowerModeEnabled`); `onQualityChanged` chega à cena corrente e às
empilhadas.

## Tiles (Fase 6)

`SGTileLayer` é um nó: `SGTileMap` (índices, wrap, `version`), `SGSpriteSheet`
(quadros da textura), `SGTileProjection` (Strategy). A projeção é dona de
tudo que é de célula: `cellToLocal`/`localToCell`, `pickCell` (ciente de
elevação), `normalizeScroll`, `render` só das células no `cullRect`,
`actorDepth`/`renderActors`. Ortho desenha cada bloco até onde o próximo
começa; iso empilha `elevationFillFrame` por nível e intercala atores por
faixa `coluna + linha`; top-down projeta telhados e paredes para longe do
ponto de fuga e ordena prédios e atores do mais distante ao mais próximo.
`sourceRect` aplica o inset de meio texel em cache. A matemática é a do
Dart: os goldens de tiles são compartilhados.

## Entrada (Fase 5)

```
host / fontes → SGInputState (onKeyDown/Up, onAxis, ponteiro)   a cada quadro
   SGGameControllerDriver.poll   GameController.framework
   SGTilt.poll                   acelerômetro → tiltX/tiltY
   SGVirtualStick/Button.update  multitoque → eixos/teclas
   SGSurfaceView                 dedos por id → SGTouchScreen.touches; 1º dedo = ponteiro
engine.step: 1º passo input.beginFrame() (snapshot com bordas), demais beginStep()
   ação "back" global → scenes.handleBack()
cena: actions (SGInputMap) sobre input (SGInputSnapshot)
   isDown/justPressed/strength/horizontal/vertical; SGFocusGroup para menus
```

## Render (Fase 3)

```
engine.render():
  renderer.begin(viewport, clearColor)   tarjas, clip e limpeza da área do design,
                                         transformação design→tela; cull = visibleRect
  renderer.pushCamera(camera)            T(centro)·S(zoom)·R(-rot)·T(-pos); cull no mundo
  level.render(renderer)                 camadas (iteram só o cullRect) e sprites
  renderer.pop()
  level.renderHud(renderer)              design, safeRect
  renderer.end()                         presentFrame
```

`SGRenderer` é o único caminho de desenho. `SGCoreGraphicsRenderer` espelha
cada push numa `SGRenderStack` (transformação acumulada + cull no espaço
local, a mesma matemática do `inverseCullBounds` do Dart) e cacheia por
(textura, retângulo) o quadro recortado e pré-invertido para o contexto
y-para-baixo. `SGRecordingRenderer` (módulo `SGames2DTesting`) usa a mesma
pilha e grava `kind(args) @transform` por chamada; `SGDrawList.serialize`
produz o texto dos goldens, idêntico ao `draw_list.dart`. O golden
`dart_scene_camera_hud.drawlist.txt` é uma cópia do repositório Dart e passa
byte a byte.

Viewport: `designSize` 1920x1080, políticas `fit`/`fill`/`stretch`/`expand`,
`visibleRect` (maior que o design em fill/expand), `safeRect` (fração de TV
e insets do aparelho). Câmera: posição, zoom, rotação, limites, `lookAt`,
`follow`, `save`/`restore`, estado anterior para interpolação (Fase 4).

## Threads

Não há mais thread do laço. O único lock do core é o do `SGAudioMixer`, entre
a thread principal e a de áudio, que soma as vozes; a saída abre e fecha numa
fila própria. Motor, cenas, superfície,
gestos, CoreMotion (fila principal) e a notificação de interrupção de áudio
rodam todos na thread principal; `SGSurfaceView.present` é chamado
diretamente por `presentFrame`. O `SGClock` injetável (`SGSystemClock`,
`SGManualClock`) mede só o trabalho do quadro; o dt vem do host.

## Ciclo de vida do app

`GameViewController` observa `willResignActive`/`didBecomeActive` e chama
`engine.pause()`/`resume()` e `motion.stop()`/`start()`. `SGAudioSession`
(host) configura a categoria `.ambient` e trata interrupções com
`SGSoundManager.pauseAll()/resumeAll()`, que aninham.

## Assets

`SGImageManager.loadImageOrPlaceholder` devolve um xadrez magenta/preto e
loga quando o arquivo não existe; `Resources.image/sound` (Game) logam e
devolvem um caminho inexistente. Um asset faltando aparece na tela em vez de
derrubar o app. Só o back buffer ainda usa `fatalError`.

## Testes

`swift test` roda headless no macOS: `SGEngine(offscreen: true)` +
`tick(dt)` ou `stepOnce()` (um passo fixo) + `currentImage()`/`savePNG`,
com `SGManualClock` no lugar do relógio. `Tests/SGames2DTests/SmokeTests`
monta as oito cenas da amostra e reproduz a troca de cena por toque;
`SampleTests` cobre o menu e as quatro modalidades com inclinação e toque simulados;
`CoreTests` cobre vetor, timer, animação e wrap com o relógio fixado por
`SGTimeManager.setCurrentFrameTime`. `SG_SMOKE_DIR=<pasta> swift test` salva
um PNG por cena.

## Estender

- Nova plataforma: implemente `SGRenderSurface` e alimente `SGTouchScreen`
  (ou o equivalente) num alvo host novo; o core não muda.
- Nova cena: subclasse de `SGLevel`, registrada em `GameEntry.registerScenes`
  na ordem do `enum Cena`.
- Nova projeção de tiles: subclasse de `SGTileProjection`.

## Plano

As fases seguintes estão em `../2D-Games-Swift-iOS/PLANO_DE_MELHORIA.md`
(cópia web: https://claude.ai/code/artifact/30f79a7e-2d2f-497b-9cda-fe3d0ce98d13).
