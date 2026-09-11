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

## Um quadro (estado atual, Fase 0)

```
Thread SGEngine.loop (run):
  waitWhilePaused()            host pediu pausa? bloqueia aqui, entre dois quadros;
                               áudio pausa/retoma pela própria thread do laço
  update() -> Bool
    windowManager.applyPendingResolution()   tamanho novo da view, entre quadros
    SGTimeManager.update()                   dt do quadro, limitado a 250 ms
    touchScreen.beginFrame()                 bordas (tap, long press...) promovidas
    level.execute()                          lógica da cena (pode trocar de cena)
    ── se trocou de cena: return false (nada foi desenhado) ──
    level.update()                           scroll das camadas, sprites, moveTo
    windowManager.clearBackBuffer()          saveGState + fundo + y-para-baixo
    level.render()                           camadas → sprites → textos
    return true
  if desenhou: windowManager.presentFrame()  makeImage + restoreGState → main thread
  sleepRemainder()                           dorme o resto dos 33 ms
Thread principal:
  SGSurfaceView.present(CGImage)             CALayer.contents, filtro nearest
  gestos UIKit → SGTouchScreen               escrita sob lock, lida por quadro
  SGMotionDriver → SGAccelerometer/Gyro      CoreMotion, escrita sob lock
```

O `saveGState` de `clearBackBuffer` e o `restoreGState` de `presentFrame` são
um par: por isso `update()` devolve se desenhou e o laço só apresenta nesse
caso. A Fase 2 troca esta thread por um `CADisplayLink` na thread principal
com laço de passo fixo.

## Threads

Só a thread do laço constrói e destrói cenas (a inicial inclusive, em `run()`),
então os caches estáticos `SGImageManager`, `SGSoundManager`, `SGTimeManager`
e o cache de fontes do `SGWindowManager` só são tocados por ela. As exceções
têm lock: `SGTouchScreen` e os sensores (escritos pela thread principal) e
`SGSoundManager` (a interrupção da sessão de áudio chega pela principal).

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
`stepOnce()` + `currentImage()`/`savePNG`. `Tests/SGames2DTests/SmokeTests`
monta as sete cenas do jogo e reproduz a troca de cena por toque;
`CoreTests` cobre vetor, timer, animação e wrap com o relógio fixado por
`SGTimeManager.setCurrentFrameTime`. `SG_SMOKE_DIR=<pasta> swift test` salva
um PNG por cena.

## Estender

- Nova plataforma: implemente `SGRenderSurface` e alimente `SGTouchScreen`
  (ou o equivalente) num alvo host novo; o core não muda.
- Nova cena: subclasse de `SGLevel`, registrada em `GameEntry.registerScenes`
  na ordem do `enum Cena`.
- Nova projeção de tiles: subclasse de `SGLayer` (Fase 6 unifica em
  `SGTileProjection`).

## Plano

As fases seguintes estão em `../2D-Games-Swift-iOS/PLANO_DE_MELHORIA.md`
(cópia web: https://claude.ai/code/artifact/30f79a7e-2d2f-497b-9cda-fe3d0ce98d13).
