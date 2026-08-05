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
- **Código compartilhado (verificação rápida no macOS host):** `swift build`.
  O `Package.swift` compila o motor + as cenas para o host macOS; o app UIKit
  (`Sources/AppiOS`) só existe no alvo Xcode. Código iOS-específico fica sob
  `#if os(iOS)` (ex.: `SGSurface+iOS.swift`), então o `swift build` o ignora.
- **Rodar no simulador:** `xcrun simctl` (boot/install/launch). Neste ambiente o
  CoreSimulator costuma falhar ao subir (`launchd_sim may have crashed`) — é
  infra, não código. Para ver rodando, abra no Xcode e ⌘R.

## Arquitetura (o que é específico de plataforma)
- `SGWindowManager.swift` — núcleo **portável**: back buffer (`CGBitmapContext`
  y-down), `drawString` (CoreText, fonte cacheada), `presentFrame`, `savePNG`.
  Publica o quadro pronto via o protocolo `SGRenderSurface`.
- `SGSurface+iOS.swift` (`#if os(iOS)`) — `UIView` layer-hosting: mostra o quadro
  em `CALayer` (escala na GPU, `magnificationFilter = .nearest`, letterbox por
  `contentsGravity`) e reconhece os gestos (UIKit), alimentando a `SGTouchScreen`.
- Entrada iOS-nativa (sem mouse/teclado): `SGTouchScreen` (posição, dedo
  pressionado, toque curto, toque de 2 dedos, toque longo, arrasto, pinça),
  `SGAccelerometer`, `SGGyroscope` (CoreMotion; no-op fora do iOS).
- `SGEngine` expõe `touchScreen`/`accelerometer`/`gyroscope`; o `GameViewController`
  cria e liga a superfície + a entrada **antes** de `start()`, e inicia os sensores.

## Convenções (herdadas do desktop)
- Tiles/sprites são **pré-invertidos** no fatiamento (o back buffer é y-down),
  então o laço quente desenha com um único `g.draw`. Ao mexer em desenho de
  tiles/sprites, mantenha essa invariante (`SGImage.flippedVertically`).
- Comentários e nomes de jogo em português, no estilo do porte.
- Não versione o `.xcodeproj` (gerado) nem `.claude/settings.local.json` (local).

## Controles do jogo (design iOS)
- Menu e telas auxiliares: **toque** (a mira segue o dedo; o toque seleciona/volta).
- O botão `btn_exit` do menu encerra o **aplicativo** (`SGEngine.quit()`: para o
  laço e, no iOS, os sensores e o processo — `finish()` sozinho só congelaria o
  último quadro, já que o iOS não fecha o app ao fim do laço).
- `CenaGame`: **acelerômetro** inclina para mover o avião; **tocar atira**; um
  toque reinicia no game over. Só o **botão de encerrar**
  (`btn_exit`, canto superior esquerdo) volta ao menu; o dedo sobre ele não atira,
  e o HUD de vidas foi deslocado para a direita para não sobrepor.
- O mapeamento acelerômetro→movimento está em `CenaGame.trataEventos()` com uma
  constante `sensibilidade` e os fatores `sinalX`/`sinalY`; o horizontal está
  invertido (`sinalX = -1`) para acompanhar a inclinação. Os sinais podem precisar
  de novo ajuste conforme LandscapeLeft/Right (só dá para calibrar num aparelho
  real — o simulador não gera dados de acelerômetro).

## Push para o GitHub
Requer autenticação do usuário (keychain/PAT ou SSH); o ambiente do Claude não
tem credencial. Deixe o commit pronto e peça ao usuário para dar o push.
