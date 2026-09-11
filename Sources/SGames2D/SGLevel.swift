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
			vetLayers[index].scrollLayer()
		}

		for index in 0 ..< vetSprites.count
		{
			vetSprites[index].update(dt)
		}

		root.update(dt)
	}

	/***********************************************************
	*Name: createOrthoLayer
	*Description: create an orthogonal tile layer from an indexed color image
	*Parameters: URL, URL, [SGColorIndex], SGVector2D, Bool
	*Return: SGOrthoLayer
	************************************************************/
	@discardableResult
	public func createOrthoLayer(_ tileImage: URL, _ layerImage: URL, _ colors: [SGColorIndex],
	                             _ blockSize: SGVector2D, _ autoRender: Bool) -> SGOrthoLayer
	{
		//Sem motor (cena nao registrada por addLevel) o objeto nasce orfao: nao
		//desenha nada, mas a cena continua de pe. O log aponta o erro.
		let manager = gameManager
		if manager == nil
		{
			SGLog.error("SGLevel: cena sem gameManager ao criar camada; registre a cena com addLevel antes de initScene")
		}

		let layer = SGOrthoLayer(manager, blockSize)
		return buildColorLayer(layer, tileImage, layerImage, colors, autoRender)
	}

	/***********************************************************
	*Name: createIsoLayer
	*Description: create an isometric tile layer from an indexed color image
	*Parameters: URL, URL, [SGColorIndex], SGVector2D, Bool
	*Return: SGIsoLayer
	************************************************************/
	@discardableResult
	public func createIsoLayer(_ tileImage: URL, _ layerImage: URL, _ colors: [SGColorIndex],
	                           _ blockSize: SGVector2D, _ autoRender: Bool) -> SGIsoLayer
	{
		//Sem motor (cena nao registrada por addLevel) o objeto nasce orfao: nao
		//desenha nada, mas a cena continua de pe. O log aponta o erro.
		let manager = gameManager
		if manager == nil
		{
			SGLog.error("SGLevel: cena sem gameManager ao criar camada; registre a cena com addLevel antes de initScene")
		}

		let layer = SGIsoLayer(manager, blockSize)
		return buildColorLayer(layer, tileImage, layerImage, colors, autoRender)
	}

	/***********************************************************
	*Name: createTopDownLayer
	*Description: create a top view layer with perspective (GTA-1 style) from an
	*             indexed color image. Fill the heights with createHeightMap or
	*             setHeightByCell afterwards.
	*Parameters: URL, URL, [SGColorIndex], SGVector2D, Bool
	*Return: SGTopDownLayer
	************************************************************/
	@discardableResult
	public func createTopDownLayer(_ tileImage: URL, _ layerImage: URL, _ colors: [SGColorIndex],
	                               _ blockSize: SGVector2D, _ autoRender: Bool) -> SGTopDownLayer
	{
		//Sem motor (cena nao registrada por addLevel) o objeto nasce orfao: nao
		//desenha nada, mas a cena continua de pe. O log aponta o erro.
		let manager = gameManager
		if manager == nil
		{
			SGLog.error("SGLevel: cena sem gameManager ao criar camada; registre a cena com addLevel antes de initScene")
		}

		let layer = SGTopDownLayer(manager, blockSize)
		return buildColorLayer(layer, tileImage, layerImage, colors, autoRender)
	}

	/***********************************************************
	*Name: createTopDownLayer (empty map)
	*Description: create a top view layer with an empty floor of a given size in
	*             cells, to be filled by the game with setFrameIndex and the
	*             heights with setHeightByCell
	*Parameters: URL, SGVector2D, SGVector2D, Bool
	*Return: SGTopDownLayer
	************************************************************/
	@discardableResult
	public func createTopDownLayer(_ tileImage: URL, _ layerSize: SGVector2D,
	                               _ blockSize: SGVector2D, _ autoRender: Bool) -> SGTopDownLayer
	{
		//Sem motor (cena nao registrada por addLevel) o objeto nasce orfao: nao
		//desenha nada, mas a cena continua de pe. O log aponta o erro.
		let manager = gameManager
		if manager == nil
		{
			SGLog.error("SGLevel: cena sem gameManager ao criar camada; registre a cena com addLevel antes de initScene")
		}

		let layer = SGTopDownLayer(manager, blockSize)
		layer.setTileImage(tileImage)
		layer.createEmptyMap(layerSize)
		layer.setAutoRender(autoRender)
		vetLayers.append(layer)

		return layer
	}

	//Finaliza uma camada construida a partir de uma imagem de cores, seja qual
	//for a projecao, e a registra no nivel
	@discardableResult
	private func buildColorLayer<T: SGLayer>(_ layer: T, _ tileImage: URL, _ layerImage: URL,
	                                         _ colors: [SGColorIndex], _ autoRender: Bool) -> T
	{
		layer.setTileImage(tileImage)
		layer.setColorIndex(colors)
		layer.createLayer(layerImage)
		layer.setAutoRender(autoRender)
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

		for layer in vetLayers { layer.free() }
		vetLayers.removeAll()

		vetTexts.removeAll()
	}
}
