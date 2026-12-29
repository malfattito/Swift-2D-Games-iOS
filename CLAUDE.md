# CLAUDE.md — 2D-Games-Swift-iOS

Porte **iOS** do motor 2D **SGames2D** (Swift/Core Graphics), derivado do repo
desktop `../Swift-2D-Games-Desktop`. O motor é cross-platform: quase todo o código
é compartilhado; só o host (view/entrada) é específico de plataforma.

## Como buildar e verificar
- **App iOS (o alvo real):**
  ```sh
  xcodegen generate
  xcodebuild -project 2D-Games-Swift-iOS.xcodeproj -scheme Games2D \
    -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
    CODE_SIGNING_ALLOWED=NO build
  ```
  O `.xcodeproj` é **gerado** pelo XcodeGen a partir do `project.yml` (está no
  `.gitignore`). Sempre rode `xcodegen generate` após mudar arquivos/estrutura.
- **Código compartilhado (verificação rápida no macOS host):** `swift build` e
  `swift test` (headless: monta as oito cenas e testa o núcleo; `SG_SMOKE_DIR=x`
  salva um PNG por cena). O app UIKit (`Sources/AppiOS`) só existe no alvo Xcode.
- **Antes de commitar:** `tool/check_core_imports.sh` (o core `Sources/SGames2D`
  e o jogo `Sources/Game` não podem importar UIKit/AppKit/CoreMotion/Metal nem
  usar `AVAudioSession`; isso vive em `Sources/SGames2DHost`) e
  `swiftlint lint --strict`. O CI roda os dois mais build, testes e o app.
- Se a pasta do repo for renomeada, apague `.build/` (o cache guarda caminhos
  absolutos e o `swift build` falha com "PCH was compiled with module cache path").
- **Rodar no simulador:** `xcrun simctl` (boot/install/launch). Neste ambiente o
  CoreSimulator costuma falhar ao subir (`launchd_sim may have crashed`) — é
  infra, não código. Para ver rodando, abra no Xcode e ⌘R.

## Arquitetura (o que é específico de plataforma)
- `SGWindowManager.swift` — núcleo **portável**: back buffer (`CGBitmapContext`
  y-down), `presentFrame`, `savePNG`. Publica o quadro pronto via o protocolo
  `SGRenderSurface`. Só o `SGCoreGraphicsRenderer` desenha nele.
- `Sources/SGames2DHost/` — o host Apple, módulo `SGames2DHost`:
  `SGSurface+iOS.swift` (`UIView` layer-hosting: mostra o quadro em `CALayer` com
  `magnificationFilter = .nearest` e reconhece os gestos UIKit, alimentando a
  `SGTouchScreen`), `SGAudioSession.swift` e `SGMotionDriver.swift` (CoreMotion →
  `engine.accelerometer`/`gyroscope`, que no core são só portadores de valor).
  Regra: host → core, nunca o contrário (`tool/check_core_imports.sh`).
  Veja `docs/ARCHITECTURE.md`.

## Laço, threads e ciclo de vida (Fases 0 a 2)
- **Uma só thread, passo fixo:** não há thread do laço. O host chama
  `engine.tick(dt)` a cada quadro da tela (`SGDisplayLinkDriver`, CADisplayLink
  na thread principal); o motor converte o dt em passos de `fixedDeltaTime`
  (`SGGameLoop`, teto `maxUpdatesPerFrame`, salto máximo 0,25 s). O jogo do
  avião fixa `engine.fixedDeltaTime = 1/30` em `GameEntry` porque as cenas usam
  velocidades por quadro. Não há locks no core. Nos testes, `stepOnce()` dá um
  passo e `SGManualClock` substitui o relógio.
- **Bordas de toque por passo:** `SGTouchScreen.beginFrame()` no primeiro passo
  do quadro, `beginStep()` nos seguintes; um toque é visto uma vez a 30, 60 ou
  120 Hz. A posição do toque passa pelo mesmo duplo buffer.
- **Ciclo de vida do app:** o `GameViewController` observa
  `willResignActive`/`didBecomeActive` e chama `engine.pause()`/`resume()`, para
  e retoma o display link e o `SGMotionDriver`. `SGAudioSession.configure()`
  (host) põe a sessão em `.ambient` (respeita o interruptor de silêncio) e
  trata interrupções com `SGSoundManager.pauseAll()/resumeAll()`, que aninham.
- **Asset ausente não derruba o app:** `SGImageManager.loadImageOrPlaceholder`
  devolve um xadrez magenta/preto e loga (`SGLog`, `os.Logger`);
  `Resources.image/sound` logam e devolvem um caminho inexistente. Só o back
  buffer ainda usa `fatalError`. `SGEngine.quit()` no iOS volta à primeira cena
  (nunca `exit(0)`).
- **Cenas (Fase 4):** `engine.scenes` (`SGSceneManager`) registra por
  `SGSceneKey` (`Cena.key`); `switchTo` é enfileirado e aplicado no início do
  quadro seguinte, depois da pré-carga (`preloadImages()`, decodificada fora da
  thread principal com barra de carregamento); `push`/`pop` pausam e retomam a
  cena de baixo e restauram a câmera. Ciclo: `initScene` → `onEnter` → … →
  `onExit` → `free`. `setCurrentLevel(índice)` e `start(at:)` seguem valendo
  pela ordem de registro. Nos testes, `awaitLoading(engine)` roda o run loop
  até a pré-carga acabar.
- **Nós (Fase 4):** `SGSprite` é um `SGNode` (transformação, `zIndex`, filhos,
  `velocity`, `SGBehavior`); `SGLevel.root` é a árvore da cena. O render
  interpola entre o passo anterior e o atual (`interpolatesFrames`, ligado):
  o motor desenha a cada quadro da tela com `loop.alpha`; um nó que reaparece
  ou teleporta chama `snapTransform()` (automático ao ficar visível); as camadas
  interpolam o scroll (`snapOffset()` depois de pôr o offset à mão).
- Cada `SGLevel` tem `scheduler` (`after`/`every`), `tweens`
  (`SGTween`/`SGEasing`) e `root`, avançados por `step(dt)` antes de
  `execute()`/`update()` e limpos em `free()`.
- **Entrada por ações (Fase 5):** as cenas leem `input` (snapshot) pelo
  `actions` (`SGInputMap`): `isDown(.fire)`, `actions.horizontal(input)`. Quem
  escreve em `engine.input` são as fontes (`engine.inputSources`: `SGTilt`,
  `SGGameControllerDriver`) e os controles virtuais (`SGVirtualStick`,
  `SGVirtualButton`, lidos do multitoque `touchScreen.touches`). As bordas
  valem só no primeiro passo do quadro; teclas seguradas ao trocar de cena são
  suprimidas. B/ESC/back é a ação `back` global (`onBack` da cena ou `pop`).
  `engine.haptics` (host: `SGUIKitHaptics`). O jogo não lê mais o acelerômetro
  diretamente: `SGTilt` o transforma nos eixos `tiltX`/`tiltY`.
- **Tiles (Fase 6):** uma só `SGTileLayer` (nó) com `SGTileMap` +
  `SGSpriteSheet` + `SGTileProjection` (`SGOrthoProjection`, `SGIsoProjection`,
  `SGTopDownProjection`). `SGLayer`/`SGOrthoLayer`/`SGIsoLayer`/`SGTopDownLayer`
  são typealiases e a API herdada continua. Os quatro goldens do repositório
  Dart passam byte a byte (`TileTests`, `RenderTests`); ao mexer em projeções
  ou no `SGNode.render`, rode-os. Regra do render de nó: folha desenha sem
  empilhar, nó identidade não empilha.
- Colisão e física: `SGAabb`, `SGCircle`, `SGUniformGrid`, `SGRigidBody`,
  `SGPlatformerBody`; IA: `SGGridPathfinder`; `SGParticleEmitter`,
  `SGObjectPool`, `SGEventBus`, `SGTiledMapLoader`.
- **Plataformas (Fase 9):** os apps são `Games2D` (iOS), `Games2DTV` (tvOS)
  e `Games2DMac` (macOS) no `project.yml`, sobre os mesmos módulos. A ligação
  do motor ao host vive em `SGGameHost` (iOS/tvOS) e `SGGameHostMac`;
  `SGGameView` embute em SwiftUI. Builds: `-scheme Games2DTV -sdk
  appletvsimulator`, `-scheme Games2DMac` (macOS). Transição de cena:
  `irParaCena(.game, transition: .fade(duration: 0.6))`.
- **Metal (Fase 8):** `SGMetalRenderer` (host) é o renderer padrão no app
  quando há GPU; `SG_RENDERER=cg` no ambiente força o CoreGraphics. Os dois
  implementam `SGRenderer` com a mesma `SGRenderStack`, então cull, goldens e
  listas de desenho são idênticos. Clips: scissor para retângulo alinhado,
  stencil para o resto. Texto vira textura na escala do dispositivo. Testes
  em `MetalTests` renderizam offscreen e leem pixels (pulam sem GPU). O
  `swift test` headless continua no CoreGraphics. Imagem maior que o limite da
  GPU vira páginas (`SGPagedTexture`): desenhe sempre por `appendImage`, nunca
  por uma textura guardada, ou a folha grande não aparece.
- **Serviços (Fase 7):** `engine.services` (`SGEngineServices`: `assets`,
  `audio`, `storage`, `haptics`, `clock`, `sensors`) é injetado em `SGEngine(services:)`.
  Nas cenas use `loadSound`/`loadMusic` (referência solta em `free()`),
  `storage` para persistir, `quality`/`onQualityChanged` para o tier.
  `SGImageManager` e `SGSoundManager` são só fachadas dos serviços padrão:
  código novo não deve usá-los. O gerenciador de cenas segura o manifesto de
  imagens da cena e solta ao sair; `purgeUnreferenced` descarta o resto no
  aviso de memória. O governador cai por orçamento estourado (3 s), sobe
  devagar (20 s), não repete um upgrade que falhou, e é limitado pelo estado
  térmico e pelo modo de baixo consumo (`ProcessInfo`).

- **Som:** tudo que é efeito passa pelo `SGAudioMixer`, que soma as vozes na
  thread de áudio e tem uma saída só, aberta numa fila própria. **Não crie
  `AVAudioPlayer` para efeito**: começar um custa até 60 ms na thread do jogo.
  `render()` não aloca nem toca em objeto, e o lock dele é curto: nada lento
  entra ali. `SGAudioMixer(usesDevice: false)` ouve sem placa (`AudioTests`);
  `SG_AUDIO=off` desliga a saída. Música comum toca do arquivo pelo
  `SGMusic`; `gapless: true` é para laços curtos, ~10 MB por minuto, e pede
  WAV ou CAF, porque o MP3 traz silêncio nas pontas.
- **Sensores:** `engine.sensors` (`SGSensorState`) é o contrato do motor Dart,
  em unidades e sinais do Android. `SGTilt` e `SGShakeDetector` continuam
  lendo `engine.accelerometer`, em g. Pressão e passos só aparecem se o
  Info.plist tiver `NSMotionUsageDescription`. Nada disso foi conferido num
  aparelho: o simulador não tem sensores.
- **Paridade:** um recurso novo no motor Dart ou no Java pede a pergunta se
  cabe aqui. Ficaram de fora, medidos: descartar paredes antes do clip (o
  Swift já não as visita) e recortá-las na CPU (menos desenhos, mesmo tempo).

## Resolução de design 1920x1080 (Fase 3)
- As cenas são escritas em **unidades de design**, 1920x1080 por padrão
  (`SGEngine(designSize:policy:)`), como no motor Dart. O `SGViewport` leva o
  design à tela com a política `fit` (barras quando a proporção difere; há
  `fill`, `stretch`, `expand`). `viewport.safeRect` é a zona segura do HUD:
  fração (TV) e a área segura do aparelho (notch, indicador), vinda do host em
  pontos. Nada na cena lê o tamanho da tela.
- **O back buffer continua do tamanho da view em pontos** (rasterização na
  CPU); a escala design→tela é uma transformação do renderer, não uma troca de
  buffer. `requestResolution` → `applyPendingResolution` → `viewport.resize`.
- **Toques chegam em unidades de design**: a `SGSurfaceView` converte por
  `viewport.screenToDesign` (e os deltas de arrasto pela escala).
- **Mundo e HUD**: `SGLevel.render(renderer)` desenha sob a `camera` do motor
  (posição, zoom, rotação, limites; `lookAt`/`follow`); `renderHud(renderer)`
  desenha em design, sem câmera. O jogo do avião usa mundo de 960x540 com
  `camera.zoom = 2`; o top-down enquadra a cidade com zoom 1,6.
- **Todo desenho passa pelo protocolo `SGRenderer`** (`begin/end`, `pushCamera`,
  `pushTransform`, `pushClipRect/Polygon`, `pop`, `cullRect`, `drawImage`,
  `drawImageRect`, `drawImageParallelogram`, formas, `drawText`). Ninguém toca o
  `CGContext`: `SGCoreGraphicsRenderer` é a implementação do back buffer (cache
  de quadros recortados e invertidos, cull por `cullRect`); `SGRecordingRenderer`
  (módulo `SGames2DTesting`) grava a lista de desenho no **mesmo formato textual
  dos goldens do Dart**. `RenderTests.testGoldenSceneCameraHudDoMotorDart`
  reproduz um golden do repositório Dart byte a byte.
- Goldens em `Tests/SGames2DTests/goldens/*.drawlist.txt`; `UPDATE_GOLDENS=1
  swift test` reescreve.

## Convenções (herdadas do desktop)
- O back buffer é y-down; o `SGCoreGraphicsRenderer` recorta e pré-inverte cada
  quadro uma vez (cache por textura e retângulo). Ninguém mais fatia imagens.
- Comentários e nomes de jogo em português, no estilo do porte.
- Não versione o `.xcodeproj` (gerado) nem `.claude/settings.local.json` (local).

## A amostra (menu + quatro modalidades)
- Espelha o `example/` do motor Dart: `CenaMenu` (itens de texto `ItemDeMenu`
  com `SGFocusGroup`), `CenaGame` (shooter vertical), `CenaGato` (plataforma
  horizontal: `GatoAtores.swift`, mapa `Images/horizontal/lay_level.bmp`,
  `SGPlatformerBody`), `CenaIso` (cidade de cubos gerada com semente fixa,
  `SGGridPathfinder`, gato e marcador como atores da camada) e `CenaTopDown`
  (cidade "Junior" de `CidadeTiles`, carro com aceleração/freio/direção,
  `isBlockedAt` + água bloqueiam).
- Controles de todas as modalidades: **inclinar** (`SGTilt` → eixos `tiltX/Y`
  → `actions.horizontal/vertical`) e **tocar** (`touchScreen.tapped()` para
  toques; `input.pointer.justPressed/justReleased` para pressionar/soltar, como
  o pulo do gato e o acelerador do carro). **Dois dedos** chamam
  `trataCalibracao()` (extensão de `SGLevel` em `Cenas.swift`), que calibra o
  `SGTilt` registrado em `inputSources`. As dicas de HUD vêm de
  `dicaDeControle(_:)`.
- `Resources.image(nome, ext, folder:)` procura em `Images/<folder>`; as pastas
  são copiadas inteiras (`.copy` no SwiftPM, folder reference no Xcode), então
  as subpastas `horizontal/`, `isometric/` e `topdown/` chegam ao bundle.
- "Sair" chama `SGEngine.quit()`, que no iOS **volta à abertura** (cena 0).
  Não use `exit(0)`: é motivo de rejeição na App Review.
- Os sinais do acelerômetro (`SGTilt.signX/signY`) só se calibram num aparelho
  real (o simulador não gera dados de acelerômetro). As cenas novas usam
  velocidades por segundo (`SGTimeManager.getDeltaTime()`); só o shooter e a
  abertura ainda movem por passo.
- `SampleTests` simula a inclinação escrevendo em `engine.accelerometer` com um
  `SGTilt` em `inputSources`, e o toque pela `SGTouchScreen`.

## Push para o GitHub
Requer autenticação do usuário (keychain/PAT ou SSH); o ambiente do Claude não
tem credencial. Deixe o commit pronto e peça ao usuário para dar o push.
