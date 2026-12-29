# Changelog

Formato inspirado no CHANGELOG do motor Dart (`dgames2d`). Versões seguem o
plano em `../2D-Games-Swift-iOS/PLANO_DE_MELHORIA.md`.

## 2.2.1 — Imagens maiores que o limite da GPU

- O `SGMetalRenderer` divide em páginas a imagem que passa do maior lado de
  textura da placa (16384 pixels; 8192 nas mais antigas), e sobe cada página
  na primeira vez que ela é usada (`SGPagedTexture`). Quem desenha não muda
  nada: vale para sprites, camadas e paredes, e um quadro que atravessa um
  corte sai inteiro. A folha da MakeMeDev, 768x24480, passa a funcionar.
- Testes: duas expressões que a máquina da CI não compilava a tempo.

## 2.2.0 — Paridade com os motores Dart e Java

- **Som pelo misturador do motor** (`SGAudioMixer`): uma saída só do
  `AVAudioEngine`, aberta fora da thread do jogo, e as vozes somadas na thread
  de áudio. `play()`, `loop()` e `stop()` só mexem numa lista; antes, com um
  `AVAudioPlayer` por cópia, uma rajada de tiros segurava o quadro por até
  60 ms. Laços emendam a última amostra na primeira; parar e mudar de volume
  têm rampa, sem estalo.
- `SGVoice` (`playVoice`/`loopVoice`): uma cópia com volume, lado e tom
  próprios, para som posicional. `SGSoundEffect` ganha `setRate`, `isPlaying`,
  `duration`.
- `loadMusic(_:gapless:)`: trilha curta sem buraco na emenda, tocada da
  memória. `SGMusic.resume()`. Volumes gerais `effectsVolume` e `musicVolume`.
- `preloadSounds()` e `preloadGaplessMusic()` no manifesto da cena:
  decodificados fora da thread principal junto com as imagens. Na troca, a
  cena nova segura seus assets antes de a velha soltar os dela.
- **Sensores** (`engine.sensors`): o contrato do motor Dart, com leituras
  congeladas por quadro, permissão, atitude e bússola. No iOS,
  `SGCoreMotionSensors`; nos testes, `SGFakeSensors`. Sem localização nem
  batimento cardíaco, de propósito.
- **Câmera que se antecipa**: `follow(_:smoothing:velocity:lead:)` com
  `SGCamera.steadyLead`; a cidade top-down usa.
- `SGTileLayer.groundPainter`: pintura sobre o chão e sob prédios e atores.
- `SGObb` (caixa girada, com o menor deslocamento que separa),
  `SGParallaxBehavior`, `SGPatrolBehavior`.
- `SGSprite`: `tint`, `flipX`/`flipY`, `collideCircle`, `orientedBounds`,
  `collides(with:)` contra uma camada. `SGTextStyle.letterSpacing`.
  `SGInputSnapshot.text` e `anyKeyJustPressed`.
- O primeiro intervalo de uma cena vale no máximo um passo: a carga dela não
  adianta mais as animações.
- macOS 14 em diante: o `SGDisplayLinkDriver` segue a tela da view; o `Timer`
  fica para o macOS 13.
- CI: três erros do SwiftLint corrigidos; o passo de tvOS usa `--sdk` e
  `--triple`, e o pacote declara tvOS 15.
- **Compatibilidade**: `SGRenderer.drawImage` ganhou `tint`, e
  `SGAudioService` ganhou requisitos; quem implementa esses protocolos precisa
  acrescentá-los. Quem só os usa não muda nada.

## 2.1.0 — Amostra: menu e quatro modalidades (acelerômetro + toque)

- O app vira a amostra do `example/` do motor Dart: menu de texto
  (`ItemDeMenu` focável, mira que segue o dedo) e quatro jogos, todos
  controlados por **inclinar** o aparelho e **tocar** a tela; **dois dedos**
  calibram a inclinação (`trataCalibracao()`).
- **Plataforma do Gato** (`CenaGato`, `GatoAtores`): nível do
  `horizontal/lay_level.bmp` auto-tilado, céu em parallax, cachorros em
  patrulha, hidrantes que esguicham, peixes, água que mata, checkpoints,
  vidas, pontos e faixas de fim de jogo; `SGPlatformerBody` com pulo curto ao
  soltar.
- **Mundo Isométrico** (`CenaIso`): cidade de cubos CC0 gerada com semente
  fixa (`GeradorDeterministico`), gato e marcador de alvo como atores da
  camada, rota por `SGGridPathfinder` ao tocar numa célula, andar direto pela
  inclinação.
- **Cidade Top-Down** (`CenaTopDown`, `CidadeTiles`): a cidade "Junior" da
  MakeMeDev de um mapa de chão e um de alturas (96 px, parede por telhado,
  mar infinito por wrap), carro com aceleração, freio, ré, direção
  proporcional à velocidade e deslize nos obstáculos; segurar o dedo acelera.
- `CenaGame` e `CenaControles` ganham a calibração e as dicas de controle.
- `Resources.image(_:_:folder:)` para subpastas de imagens.
- `SampleTests` (8 testes com acelerômetro e toque simulados); goldens do
  menu e dos controles regenerados. 132 testes.

## 2.0.0 — Fase 9: Apple TV, Mac, SwiftUI e transições

- `SGSceneTransition.fade(duration:color:)` em `switchTo`/`push`: escurece na
  primeira metade (a cena velha segue), troca com a tela coberta depois da
  pré-carga, revela na segunda. O motor desenha a cobertura no HUD. O menu
  entra no jogo em fade.
- `SGGameHost` (iOS/tvOS): a ligação inteira num objeto reutilizável (motor,
  viewport e zona segura, Metal ou CoreGraphics, display link, sensores,
  controles, háptica, sessão de áudio, ciclo de vida, aviso de memória). O
  `GameViewController` vira um invólucro fino.
- **tvOS**: `SGSurfaceView` compila para tvOS (sem pinça); no host, zona
  segura de 5% e `hasTouch = false`; Siri Remote pelo `GameController`
  (direcional + selecionar = foco e confirmar no menu). Alvo `Games2DTV`.
- **macOS**: `SGSurfaceViewMac` (NSView y-para-baixo, CALayer ou CAMetalLayer,
  mouse como ponteiro, teclado em `SGInputKey`: setas, WASD, espaço, enter,
  ESC, tab), `SGGameHostMac` (loop por Timer a 60 Hz, controles físicos,
  pausa ao esconder o app) e o app `Games2DMac` em `Sources/AppMac`. Absorve
  o que o repositório desktop fazia.
- `SGGameView` (SwiftUI, `UIViewRepresentable`/`NSViewRepresentable`) e os
  containers que sobem o host no primeiro layout com tamanho válido.
- `project.yml` com bibliotecas por plataforma (iOS, tvOS, macOS) e três apps.
- `PlatformTests`: fade (linha do tempo, cobertura desenhada, sem transição),
  superfície Mac (teclas e mouse), host Mac sem janela. 124 testes.

## 1.9.0 — Fase 8: backend Metal

- `SGMetalRenderer` (módulo host) implementa `SGRenderer` na GPU: vértices em
  espaço de design transformados na CPU pela mesma `SGRenderStack`, batching
  de desenhos consecutivos com a mesma textura, scissor e profundidade de
  clip, um passe de render por quadro com apresentação do drawable da
  `CAMetalLayer`. Clip retangular alinhado vira scissor; polígono e
  retângulo girado vão pelo stencil (aninhados por profundidade). Texto
  rasterizado pelo CoreText em textura na escala do dispositivo (cache LRU).
  Formas com textura branca 1x1; círculos e traços triangulados. Filtro
  nearest para pixel art. Shaders compilados em tempo de execução.
- Modo offscreen (`useOffscreenTarget`, `readOffscreenPixels`) para os testes
  conferirem pixels sem tela.
- `SGSurfaceView.enableMetal(device:)` acrescenta a `CAMetalLayer`;
  `GameViewController` escolhe Metal quando há GPU (`SG_RENDERER=cg` força o
  CoreGraphics). O renderer CoreGraphics continua para headless e fallback.
- `MetalTests` (limpeza e tarjas, retângulo, imagem nearest e cull, scissor e
  stencil, câmera, texto, batching, o motor inteiro); pulam sem GPU. 119
  testes no total.

## 1.8.0 — Fase 7: serviços injetados, persistência e governador de qualidade

- `SGEngineServices` injetado em `SGEngine(services:)`: `assets`, `audio`,
  `storage`, `haptics`, `clock`, com padrões funcionais; as cenas acessam por
  `assets`/`audio`/`storage`/`quality`.
- `SGAssetService` / `SGImageAssetService`: cache por URL com contagem de
  referências, `preload` fora da thread principal com progresso,
  `purgeUnreferenced` (o host chama no aviso de memória), placeholder. O
  gerenciador de cenas segura o manifesto (`preloadImages`) enquanto a cena
  vive e solta ao sair. `SGImageManager` vira fachada estática.
- `SGAudioService` / `SGAVAudioService`: um handle por caminho com refcount;
  no último `release` os players são descartados e o handle vira mudo
  (`isValid`); `masterVolume`; `pauseAll/resumeAll` aninhados; fade de música
  (`SGMusic.fade(to:duration:thenStop:)`) avançado pelo motor a cada passo.
  `SGLevel.loadSound/loadMusic` contam a referência e `free()` solta.
  `SGSoundManager` vira fachada estática.
- `SGKeyValueStore`: `SGMemoryKeyValueStore` e `SGUserDefaultsStore` com
  namespace. O jogo persiste o recorde e o mostra no HUD.
- `SGFrameStats` (fps, média, pico por janela de 1 s) e
  `SGPerformanceGovernor` (`high`/`medium`/`low` com `SGQualitySettings`:
  orçamento de partículas, efeitos, escala do passo; histerese de 3 s para
  cair e 20 s para subir; memória de upgrade falhado; **teto pelo estado
  térmico e pelo modo de baixo consumo do aparelho**). O motor observa a
  cada janela fechada (não durante carga) e propaga `onQualityChanged` à cena
  corrente e às empilhadas; o jogo ajusta as faíscas.
- Overlay de estatísticas mostra o tier.
- `ServicesTests`; 113 testes no total.

## 1.7.0 — Fase 6: tiles unificados, colisão, física, IA, partículas, eventos

- `SGTileMap` (grade com wrap, `version`, `maxValue`, `fillRect`, `transposed`),
  `SGSpriteSheet`, `SGColorIndexedMapLoader`, `SGCell`, `SGCellOccupant`.
- `SGTileProjection` como Strategy: `SGOrthoProjection` (culling `floor`/
  `ceil-1`, blocos até onde o próximo começa, `normalizeScroll`),
  `SGIsoProjection` (losango 2:1, elevação com blocos empilhados, atores por
  faixa), `SGTopDownProjection` (perspectiva por andar, paredes como
  paralelogramos num clip por prédio, faces internas puladas, prédios e atores
  do mais distante ao mais próximo). Portes fiéis do Dart.
- `SGTileLayer: SGNode` substitui `SGLayer`/`SGOrthoLayer`/`SGIsoLayer`/
  `SGTopDownLayer` (typealiases mantidos): `scroll` com wrap por eixo, `zoom`,
  `opacity`, `actors`, `elevation`, `seamInset` de meio texel em cache,
  `cellsOverlapping`/`overlapsBox`/`isBlockedAt`, scroll interpolado entre
  passos. A API herdada (`offset`, `setSpeed` por passo, `setFrameIndexByCell`,
  `setHeightByCell`, `setWallFrameIndex`, `setActors`, `setCameraTarget`…) e as
  fábricas `createOrthoLayer/IsoLayer/TopDownLayer` continuam.
- **Os três goldens de tiles do repositório Dart passam byte a byte**
  (`ortho_layer_wrapped`, `iso_layer_elevation_actor`,
  `topdown_layer_buildings_actors`), além do `scene_camera_hud`.
- `SGNode`: uma folha desenha sem empilhar (o sprite vira um único
  `drawImage` com posição, escala e rotação; texto e formas só transladados
  desenham deslocados) e um nó identidade não empilha, como no Dart.
  `SGSprite.frame`, `init(image:)`, `setSpriteImage(_ image:)`, `bounds`.
- `SGAabb` (com MTV), `SGCircle`, `SGUniformGrid` (`query(into:)` sem alocar).
- `SGRigidBody` (arrasto independente da taxa, `maxSpeed`, força/impulso) e
  `SGPlatformerBody` (gravidade, pulo, parede, varredura de células sem
  tunelamento, `onLanded`/`onWall`).
- `SGGridPathfinder` (A*, 4 ou 8 direções, sem cortar canto, teto de expansões,
  arrays reaproveitados), `SGObjectPool`, `SGParticleEmitter` (estado escalar,
  pilha de índices livres, rampa de cores, `budget`, `SGRandom` com semente),
  `SGEventBus` tipado, `SGTiledMapLoader` (camadas de tile e de objetos, JSON).
- Jogo: colisão tiro × inimigo por grade uniforme; faíscas de partículas na
  explosão.
- `TileTests` e `PhysicsTests`; goldens de menu/controles regravados (sprites
  como chamadas únicas).

## 1.6.0 — Fase 5: entrada por ações, sensores e controles

- `SGInputKey`/`SGInputAxis`, `SGInputState` (escrito pelos hosts) e
  `SGInputSnapshot` (imutável, congelado no primeiro passo do quadro; passos
  seguintes sem bordas; teclas seguradas ao entrar numa cena suprimidas até
  soltar). `SGInputSource` é quem alimenta o estado a cada quadro.
- `SGInputAction` e `SGInputMap`: ações ligadas a teclas e a eixos com sinal;
  `standard()` liga direcional, stick, teclado, remoto e botões virtuais às
  mesmas ações; `bindTilt()` liga a inclinação; `strength`, `isDown`,
  `justPressed`, `horizontal`, `vertical`.
- `SGFocusGroup` para menus por direcional (atraso e repetição, `confirm`
  ativa, o ponteiro foca ao mover ou pressionar). `SGSprite` é `SGFocusable`.
- `SGTilt` (sensibilidade, zona morta, suavização, `calibrate`, sinais de
  orientação) escreve `tiltX`/`tiltY`; `SGShakeDetector`.
- `SGVirtualStick` e `SGVirtualButton`: controles na tela, desenhados no HUD,
  lidos do multitoque (`SGTouchScreen.touches`, por id).
- `SGHaptics` (protocolo, `SGNoopHaptics`); host `SGUIKitHaptics`.
- Host: `SGGameControllerDriver` (GameController.framework: MFi, PlayStation,
  Xbox, Siri Remote; zona morta; capacidades); multitoque na `SGSurfaceView`.
- Motor: `input`, `inputMap`, `inputSources`, `haptics`, `snapshot`; ação
  "voltar" global (`onBack` da cena ou `pop`). `SGLevel.input/actions/
  isDown/justPressed`.
- Jogo: o avião move por `horizontal()/vertical()` (inclinação, stick virtual
  ou controle, pelo mesmo mapa) e atira por `fire` ou toque livre; stick e
  botão de tiro virtuais no HUD (escondidos com controle físico); háptica no
  impacto e na explosão; menu navegável por direcional com foco; B/ESC voltam.
- `InputTests` (bordas por passo, supressão, mapa, voltar, foco, inclinação,
  sacudida, controles virtuais, ponteiro); 76 testes no total.

## 1.5.0 — Fase 4: cenas por chave, grafo de nós, animação e tween

- `SGSceneKey` e `SGSceneManager` (`engine.scenes`): registro por instância
  ou fábrica, `switchTo` enfileirado e aplicado no início do quadro seguinte,
  `push`/`pop` com pausa da cena de baixo e câmera salva/restaurada,
  `handleBack`, `switchCount`. Ciclo de vida em `SGLevel`: `preloadImages`,
  `initScene`, `onEnter`, `onExit`, `onPause`, `onResume`, `onBack`.
- Pré-carga assíncrona: as imagens da cena de destino são decodificadas fora
  da thread principal enquanto a cena atual segue rodando; o motor desenha a
  barra de carregamento (`scenes.isLoading`, `loadProgress`). `CenaGame`
  declara suas imagens.
- `SGNode`: transformação (posição, rotação, escala), `zIndex` estável,
  filhos, `velocity` por segundo, `SGBehavior` anexável, `worldTransform`,
  estado do passo anterior para **interpolação de render** e
  `snapTransform()` (reaparecer não desliza). `SGRectangleNode`,
  `SGCircleNode`, `SGTextNode`. `SGLevel.root` desenhado após camadas e
  sprites; `SGLevel.step` = agendador, tweens, lógica, sprites e nós.
- `SGSprite` é um `SGNode`: `position`/`zoom`/`angle` são a transformação;
  ganha `anchor`, `opacity` e um `SGAnimationController` (`animation`) com
  nomes, `play(restart:)`, `onComplete` e `isFinished`; a API por índice
  continua.
- Interpolação de render ligada por padrão (`engine.interpolatesFrames`): o
  motor desenha a cada quadro da tela com `loop.alpha`, e as camadas de tiles
  interpolam o scroll (`snapOffset` para teleporte). Com lógica a 30 Hz o
  jogo passa a mover a 60 fps na tela.
- `SGTween`, `SGEasing` (linear, quad, cubic, sine, back, bounce, elastic),
  `SGTweenManager` por cena (`tweens.value`, `tweens.vector`, atraso,
  inserção durante o callback).
- `Cena.key`; `irParaCena` pede a troca ao gerenciador; `GameEntry` registra
  por chave. `SGEngine.addLevel/setCurrentLevel/start(at:)` continuam
  valendo pela ordem de registro.
- `SceneTests` (gerenciador, pré-carga com run loop, pilha, nós, tweens,
  animação); 64 testes no total.

## 1.4.0 — Fase 3: contrato de render, viewport e câmera

- Protocolo `SGRenderer` (begin/end, pushCamera, pushTransform, pushAffine,
  pushClipRect/Polygon, pop, cullRect, drawImage, drawImageRect,
  drawImageParallelogram, drawRect/Circle/Line/Polygon, drawText, measureText).
  Nenhuma classe toca mais o `CGContext`.
- `SGCoreGraphicsRenderer`: o back buffer atrás do protocolo, com
  `SGRenderStack` (transformação + cull local), cache de quadros recortados e
  invertidos, cull de imagens/formas/texto, texto por `SGText` (CTLine em
  cache). `SGWindowManager` perde `drawString`/`stringWidth`/`backgroundColor`.
- `SGViewport` (designSize 1920x1080, fit/fill/stretch/expand, visibleRect,
  safeRect por fração e por `safeInsets` do aparelho, design↔tela) e
  `SGCamera` (posição, zoom, rotação, bounds, lookAt/follow/reset,
  save/restore, estado anterior para interpolação). O motor tem `viewport`,
  `camera`, `renderer` e `clearColor`; `render()` faz mundo sob a câmera e
  `renderHud` em design.
- `SGColor`, `SGPaint`, `SGTextStyle` (presets hud/menu/title/caption),
  operadores de `SGVector2D`, `CGAffineTransform.compose/inverseCullBounds`.
- Sprites e camadas desenham pelo renderer: `SGSprite.frameRect`,
  `SGLayer.tileRect`, camadas iteram só o `cullRect` (a área visível no
  espaço da camada); top-down usa `pushClipPolygon` + `drawImageParallelogram`.
  `SGFont` vira objeto de texto do HUD.
- Host: `SGSurfaceView` converte toques para design pelo viewport e reporta a
  área segura (`onSafeAreaChange`); `GameViewController` liga os dois.
- Cenas reescritas em coordenadas de design: abertura, menu, créditos,
  controles em 1920x1080; jogo com mundo 960x540 e câmera 2x, HUD no
  safeRect; iso e top-down enquadrados pela câmera. Nenhuma cena lê o tamanho
  da tela.
- Módulo `SGames2DTesting`: `SGRecordingRenderer`, `SGDrawCall`,
  `SGDrawListFormat`, `SGDrawList` no formato textual do Dart; `expectDrawList`
  com `UPDATE_GOLDENS=1`. O golden `scene_camera_hud` do repositório Dart passa
  byte a byte no Swift; goldens próprios para menu e controles.
- `RenderTests`: viewport (iPhone, iPad, expand, zona segura), câmera, cull da
  pilha, formato de números, goldens, cull do CoreGraphics.

## 1.3.0 — Fase 2: laço de passo fixo numa só thread

- `SGEngine` sem thread própria: o host chama `tick(dt)` por quadro da tela.
  `SGGameLoop` (acumulador, `fixedDeltaTime` padrão 1/60, `maxUpdatesPerFrame`
  5, `alpha`) converte o tempo real em passos fixos; salto máximo de 0,25 s.
  Desenha uma vez por quadro com passo; uma cena recém-trocada interrompe
  os passos restantes e só aparece no quadro seguinte.
- `SGDisplayLinkDriver` (host): `CADisplayLink` na thread principal com
  `preferredFrameRateRange` 30…120; para e retoma com o app.
- Bordas de toque por passo: `SGTouchScreen.beginFrame()` no primeiro passo
  do quadro, `beginStep()` nos seguintes; um toque é visto uma vez a 30, 60
  ou 120 Hz.
- `SGClock` (`SGSystemClock`, `SGManualClock`); `SGTimeManager` deixa de ler
  o relógio: `beginStep` fixa o dt dos timers no passo × `timeScale`, e expõe
  `elapsed`, `stepCount`, `frameCount`, `getDeltaTime()`. `SGTimer` acumula
  em ms com fração (1/60 s = 16,67 ms; truncar a 16 atrasaria 4%) e ganha
  `getProgress()`.
- `SGScheduler` (`after`, `every`, cancelamento de dentro do callback, catch-up)
  em cada `SGLevel`, avançado antes de `execute()` e limpo em `free()`.
- Locks removidos do core (`SGTouchScreen`, sensores, `SGWindowManager`,
  `SGSoundManager`); `presentFrame` entrega à superfície diretamente.
- `GameEntry` fixa `fixedDeltaTime = 1/30` para o jogo do avião, calibrado por
  quadro de 33 ms; sobe para 1/60 quando as cenas usarem velocidades por
  segundo (Fase 4).
- Overlay `SG_STATS` mostra fps, passos por segundo e pico contra o passo.
- `LoopTests`: acumulador, teto, troca de cena, mesma distância a 30/60/120 Hz,
  toque visto uma vez, pausa, tempo de jogo, agendador. 30 testes no total.

## 1.2.0 — Fase 1: fundação de engenharia

- Pacote em três camadas com regra de dependência: `SGames2D` (core portável),
  `SGames2DHost` (`SGSurfaceView`, `SGAudioSession`, `SGMotionDriver`) e `Game`.
  `SGAccelerometer`/`SGGyroscope` viram portadores de valor no core; o
  CoreMotion sai para `SGMotionDriver` no host. `project.yml` ganha o alvo do
  host; `GameViewController` importa `SGames2DHost`.
- `tool/check_core_imports.sh`: falha se core ou jogo importarem UIKit,
  AppKit, CoreMotion, Metal, GameController, SwiftUI, AVKit, WatchKit,
  CoreHaptics, usarem `AVAudioSession` ou importarem o host.
- `.github/workflows/ci.yml` (macOS): regra de dependência, SwiftLint estrito,
  `swift build`, `swift test`, XcodeGen + build do app no simulador.
- `.swiftlint.yml` com o estilo do porte (Allman, tabs, cabeçalhos Java);
  11 achados reais corrigidos (vírgulas, `= nil` redundante).
- `Tests/SGames2DTests/CoreTests`: `SGVector2D`, `SGTimer`, `SGAnimation`,
  `SGLayer.wrap`, sensores; `SGTimeManager.setCurrentFrameTime` (interno)
  fixa o dt nos testes. 15 testes no total.
- `docs/ARCHITECTURE.md`: camadas, fluxo de um quadro, threads, ciclo de
  vida, assets, testes.

## 1.1.0 — Fase 0: estabilização

Correções no que estava no ar, sem mudança de arquitetura.

- `SGEngine.update()` devolve se desenhou e `run()` só apresenta o quadro nesse
  caso: a troca de cena deixava um `restoreGState` sem `saveGState` (erro do
  CoreGraphics no console e um quadro repetido a cada menu → jogo → menu).
- A cena inicial passa a ser montada pela thread do laço (`run()`), não pela
  principal em `start(at:)`: os caches estáticos de imagem, som, tempo e fonte
  deixam de ser tocados por duas threads.
- `SGEngine.pause()`/`resume()`: o `GameViewController` pausa o laço, o áudio e
  os sensores quando o app perde o foco e retoma quando volta. Toques feitos
  durante a pausa são descartados; o relógio recomeça sem salto.
- `SGAudioSession.configure()` (novo): sessão `.ambient`, respeita o interruptor
  de silêncio; interrupções (ligação, outro app) pausam e retomam o som.
  `SGSoundManager.pauseAll()/resumeAll()` aninhados, com lock.
- `SGEngine.quit()` no iOS volta à primeira cena em vez de `exit(0)`.
- Assets ausentes não derrubam mais o app: `SGImageManager.loadImageOrPlaceholder`
  desenha um xadrez magenta/preto e loga; `Resources.image/sound` logam e
  devolvem um caminho inexistente; mapa de cores ausente vira uma grade 8x8 do
  quadro 0; mapa de alturas ausente ou de tamanho errado é ignorado. 16 dos 18
  `fatalError` removidos (ficam o back buffer e o `init(coder:)`).
- `SGLevel.createSprite/createOrthoLayer/...` sem `gameManager` criam objetos
  órfãos (que não desenham) e logam, em vez de encerrar o processo.
- `SGAnimation` com lista vazia não indexa `-1` nem divide por zero; `SGSprite`
  ignora e loga animações sem quadros.
- `SGTouchScreen`: a posição do toque passa pelo mesmo duplo buffer do evento.
- `SGOrthoLayer`: o primeiro bloco visível é calculado para offsets negativos
  (`firstVisibleBlock`); o índice do mapa é checado antes de ler.
- `SGTopDownLayer.setCameraTarget(_:)`: segue um sprite (o `setCameraCenter`
  recebe uma cópia congelada da posição, por `SGVector2D` ser struct).
- `SGSprite.contains(_:)`: teste ponto-em-caixa usado pelo menu e pelo botão
  de encerrar do jogo (antes duplicado nas duas cenas). A paleta do mapa em
  `CenaGame` passa a vir de `coresDoMapa()`. A colisão tiro × inimigo só
  percorre sprites visíveis.
- `SGLog` sobre `os.Logger` + stderr; o arquivo `sgames2d.log` relativo ao
  diretório corrente (não gravável no iOS) foi removido.
- `GenAssets.swift` removido do alvo iOS (só era acionado pelo `main.swift`
  do desktop).
