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
  → engine.tick(dt real desde o último quadro)      dt limitado a 0,25 s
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

## Threads

Não há mais thread do laço nem locks no core. Motor, cenas, superfície,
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
