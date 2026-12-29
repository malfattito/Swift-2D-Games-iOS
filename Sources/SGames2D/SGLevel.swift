/***********************************************************************
*Name: SGLevel
*Description: represents a scene level
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import Foundation

// Cena. Uma subclasse implementa init()/execute() e pode sobrescrever render().
// O nivel guarda os sprites e os auto-renderiza/atualiza, como o JGLevel.
// As cenas desenham em unidades de DESIGN (1920x1080 por padrao), sob a camera
// do motor; o viewport leva isso a tela. render() e o mundo, renderHud() o HUD.
open class SGLevel
{
	//Class attributes
	public var vetSprites: [SGSprite] = []
	public var vetLayers: [SGLayer] = []
	public var vetTexts: [SGFont] = []
	public weak var gameManager: SGEngine?

	//Agendador da cena: after/every em tempo de jogo, avancado a cada passo
	//fixo antes de execute(); limpo em free()
	public let scheduler = SGScheduler()

	//Tweens da cena e a raiz da arvore de nos (Fase 4), ambos avancados por
	//passo e a raiz desenhada depois das camadas e dos sprites soltos
	public let tweens = SGTweenManager()
	public let root = SGNode(name: "root")

	public init() {}

	public func setGameManager(_ manager: SGEngine)
	{
		gameManager = manager
	}

	/***********************************************************
	*Name: execute / init
	*Description: scene logic and activation hooks, overridden by subclasses
	************************************************************/
	open func execute() {}
	open func initScene() {}

	// ---- ciclo de vida (Fase 4) --------------------------------------------------

	//Imagens a decodificar fora da thread principal antes de entrar; a cena
	//anterior segue rodando e o motor mostra a barra de carregamento
	open func preloadImages() -> [URL] { return [] }
	//E os sons (e as trilhas sem emenda), decodificados na mesma espera e
	//seguros enquanto a cena vive. Uma musica comum toca direto do arquivo e
	//nao precisa disto.
	open func preloadSounds() -> [URL] { return [] }
	open func preloadGaplessMusic() -> [URL] { return [] }

	//Depois de initScene, a cada entrada
	open func onEnter() {}
	//Antes de free, ao sair
	open func onExit() {}
	//Coberta por um push, ou app em segundo plano
	open func onPause() {}
	//De volta ao topo, ou app de volta
	open func onResume() {}
	//A acao "voltar": true consome; false deixa o gerenciador desempilhar
	open func onBack() -> Bool { return false }
	//O governador mudou o tier (particulas, efeitos)
	open func onQualityChanged(_ settings: SGQualitySettings) {}

	// ---- servicos (Fase 7) ------------------------------------------------------

	public var assets: SGAssetService? { return gameManager?.services.assets }
	public var audio: SGAudioService? { return gameManager?.services.audio }
	public var storage: SGKeyValueStore? { return gameManager?.services.storage }
	public var quality: SGQualitySettings { return gameManager?.quality ?? SGPerformanceProfile.high.settings }

	//Sons e musicas da cena, com uma referencia que free() solta
	private var ownedSounds: [URL] = []
	private var ownedMusics: [URL] = []

	public func loadSound(_ url: URL?, voices: Int = SGSoundEffect.VOICES) -> SGSoundEffect
	{
		let service = audio ?? SGAVAudioService.default
		if let url = url { ownedSounds.append(url) }
		return service.loadSound(url, voices: voices)
	}

	public func loadMusic(_ url: URL?, gapless: Bool = false) -> SGMusic?
	{
		let service = audio ?? SGAVAudioService.default
		if let url = url { ownedMusics.append(url) }
		return service.loadMusic(url, gapless: gapless)
	}

	//Um passo fixo da cena, na ordem: agendador, tweens, logica, sprites e nos
	public func step(_ dt: TimeInterval)
	{
		scheduler.update(dt)
		tweens.update(dt)
		execute()
		update()
	}

	/***********************************************************
	*Name: render
	*Description: render this level
	*Parameters: None
	*Return: None
	************************************************************/
	//O mundo, sob a camera: camadas primeiro, depois os sprites
	open func render(_ renderer: SGRenderer)
	{
		//Laco indexado, como no motor Java, para nao alocar um iterador por quadro
		for index in 0 ..< vetLayers.count
		{
			let layer = vetLayers[index]

			if layer.getAutoRender()
			{
				layer.render(renderer)
			}
		}

		for index in 0 ..< vetSprites.count
		{
			let sprite = vetSprites[index]

			if sprite.autoRender
			{
				sprite.render(renderer)
			}
		}

		//A raiz vazia (cenas que so usam vetSprites) nao empilha nada
		if !root.children.isEmpty
		{
			root.render(renderer)
		}
	}

	//O HUD, em unidades de design, sem camera: os textos por padrao
	open func renderHud(_ renderer: SGRenderer)
	{
		for index in 0 ..< vetTexts.count
		{
			let text = vetTexts[index]

			if text.autoRender
			{
				text.render(renderer)
			}
		}
	}

	//Atalhos para a cena
	public var viewport: SGViewport? { return gameManager?.viewport }
	public var camera: SGCamera? { return gameManager?.camera }
	public var input: SGInputSnapshot { return gameManager?.snapshot ?? .empty }
	public var actions: SGInputMap { return gameManager?.inputMap ?? SGInputMap() }

	public func isDown(_ action: SGInputAction) -> Bool { return actions.isDown(action, input) }
	public func justPressed(_ action: SGInputAction) -> Bool { return actions.justPressed(action, input) }

	public func setBackgroundColor(_ color: SGColor)
	{
		gameManager?.clearColor = color
	}

	/***********************************************************
	*Name: update
	*Description: updates the visual objects of the scene
	*Parameters: None
	*Return: None
	************************************************************/
	open func update()
	{
		let dt = SGTimeManager.getDeltaTime()

		for index in 0 ..< vetLayers.count
		{
			vetLayers[index].update(dt)
		}

		for index in 0 ..< vetSprites.count
		{
			vetSprites[index].update(dt)
		}

		root.update(dt)
	}

	/***********************************************************
	*Name: createOrthoLayer / createIsoLayer / createTopDownLayer
	*Description: the Java-era factories: a tile layer from a tileset image,
	*             a colour-indexed map image, its palette and the block size,
	*             registered in the level. Since Fase 6 all three build the
	*             same SGTileLayer with a different projection.
	************************************************************/
	@discardableResult
	public func createOrthoLayer(_ tileImage: URL, _ layerImage: URL, _ colors: [SGColorIndex],
	                             _ blockSize: SGVector2D, _ autoRender: Bool) -> SGTileLayer
	{
		return buildColorLayer(SGOrthoProjection(), tileImage, layerImage, colors, blockSize, autoRender)
	}

	@discardableResult
	public func createIsoLayer(_ tileImage: URL, _ layerImage: URL, _ colors: [SGColorIndex],
	                           _ blockSize: SGVector2D, _ autoRender: Bool) -> SGTileLayer
	{
		return buildColorLayer(SGIsoProjection(), tileImage, layerImage, colors, blockSize, autoRender)
	}

	@discardableResult
	public func createTopDownLayer(_ tileImage: URL, _ layerImage: URL, _ colors: [SGColorIndex],
	                               _ blockSize: SGVector2D, _ autoRender: Bool) -> SGTileLayer
	{
		return buildColorLayer(SGTopDownProjection(), tileImage, layerImage, colors, blockSize, autoRender)
	}

	//Top-down com mapa vazio, montado pela cena com setFrameIndexByCell
	@discardableResult
	public func createTopDownLayer(_ tileImage: URL, _ layerSize: SGVector2D,
	                               _ blockSize: SGVector2D, _ autoRender: Bool) -> SGTileLayer
	{
		let map = SGTileMap(columns: Int(layerSize.x), rows: Int(layerSize.y))
		let layer = makeLayer(map, SGTopDownProjection(), tileImage, blockSize, autoRender)
		return layer
	}

	private func buildColorLayer(_ projection: SGTileProjection, _ tileImage: URL, _ layerImage: URL,
	                             _ colors: [SGColorIndex], _ blockSize: SGVector2D, _ autoRender: Bool) -> SGTileLayer
	{
		let map: SGTileMap
		if let image = SGImageManager.loadImage(layerImage), let loaded = SGColorIndexedMapLoader(colors).load(image)
		{
			map = loaded
		}
		else
		{
			//Mapa ausente: uma grade 8x8 do quadro 0, para o problema ficar visivel
			SGLog.error("SGLevel: nao foi possivel carregar o mapa de cores \(layerImage.path); usando mapa 8x8 do quadro 0")
			map = SGTileMap(columns: 8, rows: 8, fill: 0)
		}
		return makeLayer(map, projection, tileImage, blockSize, autoRender)
	}

	private func makeLayer(_ map: SGTileMap, _ projection: SGTileProjection, _ tileImage: URL,
	                       _ blockSize: SGVector2D, _ autoRender: Bool) -> SGTileLayer
	{
		if gameManager == nil
		{
			SGLog.error("SGLevel: cena sem gameManager ao criar camada; registre a cena antes de initScene")
		}

		let bw = max(1, blockSize.x)
		let bh = max(1, blockSize.y)
		//Tileset ausente vira um xadrez magenta de 4x4 blocos
		let image = SGImageManager.loadImageOrPlaceholder(tileImage, width: 4 * Int(bw), height: 4 * Int(bh))
		let sheet = SGSpriteSheet(image, blockWidth: bw, blockHeight: bh)
		//As camadas do Java nao davam a volta no mapa (so o ortho rolava
		//infinito); as cenas atuais dependem disso no jogo do aviao
		let layer = SGTileLayer(map: map, tileset: sheet, projection: projection, wrap: projection is SGOrthoProjection)
		layer.gameManager = gameManager
		layer.autoRender = autoRender
		layer.snapScroll()
		vetLayers.append(layer)
		return layer
	}

	/***********************************************************
	*Name: createFont
	*Description: create a text object of the level, rendered over everything
	*             else
	*Parameters: String, Int, Int
	*Return: SGFont
	************************************************************/
	@discardableResult
	public func createFont(_ family: String, _ style: Int, _ size: Int) -> SGFont
	{
		//Sem motor (cena nao registrada por addLevel) o objeto nasce orfao: nao
		//desenha nada, mas a cena continua de pe. O log aponta o erro.
		let manager = gameManager
		if manager == nil
		{
			SGLog.error("SGLevel: cena sem gameManager ao criar fonte; registre a cena com addLevel antes de initScene")
		}

		let text = SGFont(manager, family, style, size)
		vetTexts.append(text)

		return text
	}

	/***********************************************************
	*Name: createSprite
	*Description: create a visual object registered in the level
	*Parameters: URL, Int, Int
	*Return: SGSprite
	************************************************************/
	@discardableResult
	public func createSprite(_ url: URL, _ lines: Int, _ columns: Int) -> SGSprite
	{
		//Sem motor (cena nao registrada por addLevel) o objeto nasce orfao: nao
		//desenha nada, mas a cena continua de pe. O log aponta o erro.
		let manager = gameManager
		if manager == nil
		{
			SGLog.error("SGLevel: cena sem gameManager ao criar sprite; registre a cena com addLevel antes de initScene")
		}

		let sprite = SGSprite(manager, lines, columns)
		sprite.setSpriteImage(url)
		sprite.autoRender = true
		vetSprites.append(sprite)

		return sprite
	}

	/***********************************************************
	*Name: free
	*Description: drop the scene objects
	************************************************************/
	open func free()
	{
		scheduler.cancelAll()
		tweens.cancelAll()
		root.clearChildren()
		vetSprites.removeAll()

		//Solta as referencias de audio desta passagem pela cena
		let service = audio ?? SGAVAudioService.default
		for url in ownedSounds { service.releaseSound(url) }
		for url in ownedMusics { service.releaseMusic(url) }
		ownedSounds.removeAll()
		ownedMusics.removeAll()

		for layer in vetLayers { layer.free() }
		vetLayers.removeAll()

		vetTexts.removeAll()
	}
}
