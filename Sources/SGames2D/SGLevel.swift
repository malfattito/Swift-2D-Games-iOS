/***********************************************************************
*Name: SGLevel
*Description: represents a scene level
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import Foundation

// Cena. Uma subclasse implementa init()/execute() e pode sobrescrever render().
// O nivel guarda os sprites e os auto-renderiza/atualiza, como o JGLevel.
// Camadas (vetLayers) e textos (vetTexts) chegam nas Fases 2 e 3.
open class SGLevel
{
	//Class attributes
	public var vetSprites: [SGSprite] = []
	public var vetLayers: [SGLayer] = []
	public var vetTexts: [SGFont] = []
	public weak var gameManager: SGEngine?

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

	/***********************************************************
	*Name: render
	*Description: render this level
	*Parameters: None
	*Return: None
	************************************************************/
	open func render()
	{
		//Laco indexado, como no motor Java, para nao alocar um iterador por quadro
		//As camadas primeiro, para ficarem atras dos sprites
		for index in 0 ..< vetLayers.count
		{
			let layer = vetLayers[index]

			if layer.getAutoRender()
			{
				layer.render()
			}
		}

		for index in 0 ..< vetSprites.count
		{
			let sprite = vetSprites[index]

			if sprite.autoRender
			{
				sprite.render()
			}
		}

		//Os textos por ultimo: assim ficam sempre por cima da cena
		for index in 0 ..< vetTexts.count
		{
			let text = vetTexts[index]

			if text.autoRender
			{
				text.render()
			}
		}
	}

	/***********************************************************
	*Name: update
	*Description: updates the visual objects of the scene
	*Parameters: None
	*Return: None
	************************************************************/
	open func update()
	{
		for index in 0 ..< vetLayers.count
		{
			vetLayers[index].scrollLayer()
		}

		for index in 0 ..< vetSprites.count
		{
			vetSprites[index].updateSprite()
		}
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
		guard let manager = gameManager else
		{
			fatalError("SGLevel: cena sem gameManager ao criar camada")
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
		guard let manager = gameManager else
		{
			fatalError("SGLevel: cena sem gameManager ao criar camada")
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
		guard let manager = gameManager else
		{
			fatalError("SGLevel: cena sem gameManager ao criar camada")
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
		guard let manager = gameManager else
		{
			fatalError("SGLevel: cena sem gameManager ao criar camada")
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
		guard let manager = gameManager else
		{
			fatalError("SGLevel: cena sem gameManager ao criar fonte")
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
		guard let manager = gameManager else
		{
			fatalError("SGLevel: cena sem gameManager ao criar sprite")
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
		for sprite in vetSprites { _ = sprite }
		vetSprites.removeAll()

		for layer in vetLayers { layer.free() }
		vetLayers.removeAll()

		vetTexts.removeAll()
	}
}
