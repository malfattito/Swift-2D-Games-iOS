# Changelog

Formato inspirado no CHANGELOG do motor Dart (`dgames2d`). Versões seguem o
plano em `../2D-Games-Swift-iOS/PLANO_DE_MELHORIA.md`.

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
