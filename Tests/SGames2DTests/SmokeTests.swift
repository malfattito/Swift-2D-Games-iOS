//Teste de fumaca headless: sobe o motor sem superficie, registra as cenas do
//jogo e percorre todas elas, quadro a quadro, como o laco faria. Pega o que
//so aparecia rodando: troca de cena com back buffer desbalanceado, asset
//ausente, animacao vazia. Com SG_SMOKE_DIR definido, salva um PNG por cena.

import XCTest
@testable import Game
@testable import SGames2D

final class SmokeTests: XCTestCase
{
	private func makeEngine() -> SGEngine
	{
		let engine = SGEngine(width: 800, height: 600, offscreen: true)
		registerScenes(engine)
		return engine
	}

	//Cada cena registrada e montada, roda alguns quadros e produz um quadro
	func testTodasAsCenasRodamHeadless()
	{
		let engine = makeEngine()
		let saveDir = ProcessInfo.processInfo.environment["SG_SMOKE_DIR"]

		for cena in [Cena.abertura, .menu, .game, .creditos, .controles, .iso, .topdown]
		{
			engine.setCurrentLevel(cena.rawValue)
			awaitLoading(engine)   //a cena do jogo pre-carrega as imagens
			engine.stepOnce()
			XCTAssertTrue(engine.scenes.currentKey == cena.key, "cena \(cena) nao entrou")

			for _ in 0 ..< 4
			{
				engine.stepOnce()
			}

			let image = engine.windowManager?.currentImage()
			XCTAssertNotNil(image, "cena \(cena) nao produziu quadro")
			XCTAssertEqual(image?.width, 800)
			XCTAssertEqual(image?.height, 600)

			if let dir = saveDir
			{
				let url = URL(fileURLWithPath: dir).appendingPathComponent("cena_\(cena).png")
				XCTAssertTrue(engine.windowManager?.savePNG(to: url) ?? false)
			}
		}
	}

	//A troca de cena acontece DENTRO do quadro (a cena pede a troca em execute):
	//o quadro em que a troca ocorre nao e apresentado, e o seguinte ja e o novo
	func testTrocaDeCenaNoMeioDoQuadroNaoQuebraOBackBuffer()
	{
		let engine = makeEngine()
		engine.setCurrentLevel(Cena.menu.rawValue)
		engine.stepOnce()

		//Um toque no botao "jogar" do menu no proximo quadro (o sprite 0 e o
		//titulo; os botoes vem em seguida, na ordem de names)
		guard let menu = engine.currentLevel as? CenaMenu, menu.vetSprites.count > 1 else
		{
			return XCTFail("menu sem botoes")
		}
		let botao = menu.vetSprites[1]

		engine.touchScreen.onTap(botao.position.x, botao.position.y)
		engine.stepOnce()   //execute() do menu pede CenaGame; o menu termina o quadro
		XCTAssertTrue(engine.currentLevel is CenaMenu)
		XCTAssertTrue(engine.scenes.hasPending)

		awaitLoading(engine)   //as imagens do jogo decodificam fora da thread

		//A troca tem um fade de 0,6 s: acontece com a tela coberta, na metade
		var passos = 0
		while !(engine.currentLevel is CenaGame) && passos < 60
		{
			engine.stepOnce()
			passos += 1
		}
		XCTAssertTrue(engine.currentLevel is CenaGame)
		XCTAssertGreaterThan(passos, 1, "nao troca antes de cobrir a tela")

		//Varios quadros do jogo depois, o back buffer continua valido
		for _ in 0 ..< 10 { engine.stepOnce() }
		XCTAssertNotNil(engine.windowManager?.currentImage())
	}

	//Asset ausente vira placeholder, nao crash
	func testImagemAusenteViraPlaceholder()
	{
		let url = URL(fileURLWithPath: "/dev/null/nao-existe.png")
		let image = SGImageManager.loadImageOrPlaceholder(url, width: 64, height: 32)
		XCTAssertEqual(image.imageWidth, 64)
		XCTAssertEqual(image.imageHeight, 32)

		let engine = makeEngine()
		let sprite = SGSprite(engine, 2, 3)
		sprite.setSpriteImage(url)
		XCTAssertEqual(sprite.frameWidth, 32)
		XCTAssertEqual(sprite.frameHeight, 32)
	}

	//Animacao sem quadros nao indexa -1 nem divide por zero
	func testAnimacaoVaziaNaoQuebra()
	{
		let animation = SGAnimation([])
		animation.setFPS(30)
		animation.update()
		XCTAssertEqual(animation.getCurrentFrameIndex(), 0)

		let engine = makeEngine()
		let sprite = SGSprite(engine, 1, 1)
		sprite.addAnimation(10, true)   //lista vazia: ignorada com aviso
		XCTAssertTrue(sprite.vetAnim.isEmpty)
	}

	//A posicao do toque so muda junto com o evento, em beginFrame
	func testPosicaoDoToqueEDuploBufferizada()
	{
		let touch = SGTouchScreen()
		touch.onTap(10, 20)
		touch.beginFrame()
		XCTAssertTrue(touch.tapped())
		XCTAssertEqual(touch.getTapPosition().x, 10)

		//Um toque novo no meio do quadro nao move o toque que a cena esta lendo
		touch.onTap(300, 400)
		XCTAssertEqual(touch.getTapPosition().x, 10)

		touch.beginFrame()
		XCTAssertEqual(touch.getTapPosition().x, 300)
	}
}
