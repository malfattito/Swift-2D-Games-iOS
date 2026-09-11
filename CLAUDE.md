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
  `swift test` (headless: monta as sete cenas e testa o núcleo; `SG_SMOKE_DIR=x`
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
  y-down), `drawString` (CoreText, fonte cacheada), `presentFrame`, `savePNG`.
  Publica o quadro pronto via o protocolo `SGRenderSurface`.
- `Sources/SGames2DHost/` — o host Apple, módulo `SGames2DHost`:
  `SGSurface+iOS.swift` (`UIView` layer-hosting: mostra o quadro em `CALayer` com
  `magnificationFilter = .nearest` e reconhece os gestos UIKit, alimentando a
  `SGTouchScreen`), `SGAudioSession.swift` e `SGMotionDriver.swift` (CoreMotion →
  `engine.accelerometer`/`gyroscope`, que no core são só portadores de valor).
  Regra: host → core, nunca o contrário (`tool/check_core_imports.sh`).
  Veja `docs/ARCHITECTURE.md`.

## Sem resolução fixa no iOS: o back buffer é a tela
- **Não existe resolução de jogo** (não há mais 800x600). O back buffer nasce do
  tamanho da `SGSurfaceView` — a tela inteira, em **pontos** — então o quadro
  ocupa a tela toda: sem letterbox, sem barras, sem corte. Em pontos (e não em
  pixels nativos) porque o back buffer é desenhado na CPU; a `CALayer` amplia até
  a resolução nativa na GPU com filtro nearest (mantém o visual de pixel art).
- Como o back buffer tem o tamanho da view, **coordenada de toque = coordenada do
  back buffer**: `toBackBuffer` é identidade e não há fator de escala nos gestos.
- Fluxo: `GameViewController` só cria o motor no **primeiro `viewDidLayoutSubviews`**
  com área válida (é aí que os bounds já são os definitivos, em paisagem) e liga
  `surface.onResize` → `windowManager.requestResolution(w,h)`. A troca do back
  buffer é aplicada por `applyPendingResolution()` no início de `SGEngine.update()`,
  entre dois quadros, nunca no meio de um (a thread do laço é quem desenha).
- **Consequência para as cenas:** nenhuma cena pode usar coordenada fixa. Tudo é
  proporcional a `getResolutionWidth()/getResolutionHeight()`, inclusive os
  **zooms** dos sprites (`min(fração da largura, fração da altura)`) e o corpo
  das letras. Para centralizar texto use `SGWindowManager.stringWidth`.
  Atenção: `createSprite(img, 2, 1)` fatia em **2 linhas x 1 coluna** — os botões
  têm quadro 615x135 (largo e baixo), não 307x271.
- Entrada iOS-nativa (sem mouse/teclado): `SGTouchScreen` (posição, dedo
  pressionado, toque curto, toque de 2 dedos, toque longo, arrasto, pinça),
  `SGAccelerometer`, `SGGyroscope` (valores escritos pelo `SGMotionDriver` do
  host; sem driver leem zero).
- `SGEngine` expõe `touchScreen`/`accelerometer`/`gyroscope`; o `GameViewController`
  cria e liga a superfície + a entrada **antes** de `start()`, e inicia os sensores.
- **Ciclo de vida:** o `GameViewController` observa `willResignActive`/
  `didBecomeActive` e chama `engine.pause()`/`resume()` (o laço para entre dois
  quadros, o áudio pausa e retoma, os sensores param e voltam). A sessão de
  áudio é configurada por `SGAudioSession.configure()` (categoria `.ambient`:
  respeita o interruptor de silêncio; interrupções pausam e retomam o som).
- **Uma só thread, passo fixo (Fase 2):** não há thread do laço. O host chama
  `engine.tick(dt)` a cada quadro da tela (`SGDisplayLinkDriver`, CADisplayLink
  na thread principal); o motor converte o dt em passos de `fixedDeltaTime`
  (`SGGameLoop`, teto `maxUpdatesPerFrame`, salto máximo 0,25 s) e desenha uma
  vez se algum passo rodou. O jogo do avião fixa `engine.fixedDeltaTime =
  1/30` em `GameEntry` porque as cenas usam velocidades por quadro. Não há
  locks no core; tudo roda na thread principal. Nos testes, `stepOnce()` dá um
  passo e `SGManualClock` substitui o relógio.
- **Asset ausente não derruba o app:** `SGImageManager.loadImageOrPlaceholder`
  devolve um xadrez magenta/preto e loga o erro (`SGLog`, via `os.Logger`).
  `Resources.image/sound` logam e devolvem um caminho inexistente. Só o
  back buffer (`SGWindowManager.makeContext`) ainda usa `fatalError`.
- `tick()` só chama `clearBackBuffer`/`render`/`presentFrame` se rodou ao
  menos um passo e a cena não trocou (senão o `restoreGState` ficaria sem o
  `saveGState`). Bordas de toque são promovidas só no primeiro passo do quadro.
- Cada `SGLevel` tem um `scheduler` (`after`/`every`, tempo de jogo), avançado
  antes de `execute()` e limpo em `free()`.

## Convenções (herdadas do desktop)
- Tiles/sprites são **pré-invertidos** no fatiamento (o back buffer é y-down),
  então o laço quente desenha com um único `g.draw`. Ao mexer em desenho de
  tiles/sprites, mantenha essa invariante (`SGImage.flippedVertically`).
- Comentários e nomes de jogo em português, no estilo do porte.
- Não versione o `.xcodeproj` (gerado) nem `.claude/settings.local.json` (local).

## Controles do jogo (design iOS)
- Menu e telas auxiliares: **toque** (a mira segue o dedo; o toque seleciona/volta).
- O botão `btn_exit` do menu chama `SGEngine.quit()`, que no iOS **volta à
  abertura** (cena 0). Não use `exit(0)`: é motivo de rejeição na App Review e
  não dá chance de salvar nada. No desktop `quit()` para o laço.
- `CenaGame`: **acelerômetro** inclina para mover o avião; **tocar atira**; um
  toque reinicia no game over. Só o **botão de encerrar**
  (`btn_exit`, canto superior esquerdo) volta ao menu; o dedo sobre ele não atira,
  e o HUD de vidas fica à direita dele para não sobrepor. O botão, o HUD, a
  posição inicial do avião e o surgimento dos inimigos são todos proporcionais à
  tela; a `sensibilidade` do acelerômetro também (7,5% da largura por quadro).
- O mapeamento acelerômetro→movimento está em `CenaGame.trataEventos()` com uma
  constante `sensibilidade` e os fatores `sinalX`/`sinalY`; o horizontal está
  invertido (`sinalX = -1`) para acompanhar a inclinação. Os sinais podem precisar
  de novo ajuste conforme LandscapeLeft/Right (só dá para calibrar num aparelho
  real — o simulador não gera dados de acelerômetro).

## Push para o GitHub
Requer autenticação do usuário (keychain/PAT ou SSH); o ambiente do Claude não
tem credencial. Deixe o commit pronto e peça ao usuário para dar o push.
