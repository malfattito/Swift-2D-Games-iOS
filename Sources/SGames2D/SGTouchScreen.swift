/***********************************************************************
*Name: SGTouchScreen
*Description: touch input for the iOS engine, in place of a mouse/keyboard. Holds
*             the current touch state (position, whether a finger is down) and,
*             frame-buffered like the old input manager, the discrete gestures of
*             the frame: short tap, two-finger tap, long press, drag (with delta)
*             and pinch (scale factor). The platform surface recognises the
*             gestures (UIKit) and writes them here in back buffer coordinates;
*             the engine promotes the pending events once per frame in beginFrame
*             so every object sees the same events during the whole frame.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

//Um dedo na tela, em unidades de design
public struct SGTouch: Equatable
{
	public let id: Int
	public var position: SGVector2D
	public let startPosition: SGVector2D
}

public final class SGTouchScreen
{
	//Todos os dedos na tela (para stick + botao ao mesmo tempo); o estado
	//continuo abaixo segue sendo o do primeiro dedo, como sempre foi
	public private(set) var touches: [SGTouch] = []

	//Estado continuo
	private var touching = false
	private var position = SGVector2D()
	private var dragging = false

	//Estado de borda: buffer pendente (preenchido pela interface) e do quadro
	//(lido pela cena), promovido em beginFrame
	private var tapPending = 0
	private var tapFrame = 0
	private var tapPositionPending = SGVector2D()
	private var tapPositionFrame = SGVector2D()

	private var twoFingerPending = 0
	private var twoFingerFrame = 0

	private var longPressPending = 0
	private var longPressFrame = 0
	private var longPressPosition = SGVector2D()

	//Arrasto acumulado no quadro e a pinca como fator multiplicativo do quadro
	private var dragDeltaPending = SGVector2D()
	private var dragDeltaFrame = SGVector2D()
	private var pinchPending = 1.0
	private var pinchFrame = 1.0

	public init() {}

	/*******************************************
	* Name: beginFrame
	* Description: promotes the pending edge events into the frame buffer the
	*              scene reads, and empties the pending one
	*******************************************/
	public func beginFrame()
	{
		tapFrame = tapPending; tapPending = 0
		tapPositionFrame = tapPositionPending
		twoFingerFrame = twoFingerPending; twoFingerPending = 0
		longPressFrame = longPressPending; longPressPending = 0
		dragDeltaFrame = dragDeltaPending; dragDeltaPending = SGVector2D()
		pinchFrame = pinchPending; pinchPending = 1.0
	}

	//Passos seguintes do MESMO quadro: o estado continuo (dedo, posicao,
	//arrasto) segue valido, mas as bordas ja foram vistas no primeiro passo
	public func beginStep()
	{
		tapFrame = 0
		twoFingerFrame = 0
		longPressFrame = 0
		dragDeltaFrame = SGVector2D()
		pinchFrame = 1.0
	}

	public func reset()
	{
		touches.removeAll()
		touching = false
		dragging = false
		position = SGVector2D()
		tapPending = 0; tapFrame = 0
		tapPositionPending = SGVector2D(); tapPositionFrame = SGVector2D()
		twoFingerPending = 0; twoFingerFrame = 0
		longPressPending = 0; longPressFrame = 0
		dragDeltaPending = SGVector2D(); dragDeltaFrame = SGVector2D()
		pinchPending = 1.0; pinchFrame = 1.0
	}

	// ---- leitura pela cena --------------------------------------------------

	public func isTouching() -> Bool
	{
		return touching
	}

	public func getPosition() -> SGVector2D
	{
		return position
	}

	public func tapped() -> Bool
	{
		return tapFrame > 0
	}

	public func getTapPosition() -> SGVector2D
	{
		return tapPositionFrame
	}

	public func twoFingerTapped() -> Bool
	{
		return twoFingerFrame > 0
	}

	public func longPressed() -> Bool
	{
		return longPressFrame > 0
	}

	public func getLongPressPosition() -> SGVector2D
	{
		return longPressPosition
	}

	public func isDragging() -> Bool
	{
		return dragging
	}

	//Deslocamento do arrasto neste quadro (em coordenadas do back buffer)
	public func getDragDelta() -> SGVector2D
	{
		return dragDeltaFrame
	}

	//Fator de escala da pinca neste quadro (1.0 = sem pinca)
	public func getPinchScale() -> Double
	{
		return pinchFrame
	}

	public func touch(_ id: Int) -> SGTouch?
	{
		return touches.first { $0.id == id }
	}

	// ---- multitoque (escrita pela superficie) --------------------------------

	public func onTouchBegan(id: Int, _ x: Double, _ y: Double)
	{
		let p = SGVector2D(x, y)
		if let index = touches.firstIndex(where: { $0.id == id })
		{
			touches[index].position = p
		}
		else
		{
			touches.append(SGTouch(id: id, position: p, startPosition: p))
		}
	}

	public func onTouchMoved(id: Int, _ x: Double, _ y: Double)
	{
		guard let index = touches.firstIndex(where: { $0.id == id }) else { return }
		touches[index].position = SGVector2D(x, y)
	}

	public func onTouchEnded(id: Int)
	{
		touches.removeAll { $0.id == id }
	}

	// ---- escrita pela superficie (thread principal) -------------------------

	public func onTouchDown(_ x: Double, _ y: Double)
	{
		touching = true; position.setXY(x, y)
	}

	public func onTouchMoved(_ x: Double, _ y: Double)
	{
		position.setXY(x, y)
	}

	public func onTouchUp()
	{
		touching = false; dragging = false
	}

	public func onTap(_ x: Double, _ y: Double)
	{
		//A posicao do toque so chega a cena junto com o evento, em beginFrame:
		//um toque novo no meio do quadro nao move o toque que a cena esta lendo
		tapPending += 1; tapPositionPending.setXY(x, y); position.setXY(x, y)
	}

	public func onTwoFingerTap()
	{
		twoFingerPending += 1
	}

	public func onLongPress(_ x: Double, _ y: Double)
	{
		longPressPending += 1; longPressPosition.setXY(x, y)
	}

	public func onDrag(_ x: Double, _ y: Double, _ deltaX: Double, _ deltaY: Double, active: Bool)
	{
		dragging = active
		position.setXY(x, y)
		dragDeltaPending.setXY(dragDeltaPending.getX() + deltaX, dragDeltaPending.getY() + deltaY)
	}

	public func onPinch(_ scale: Double)
	{
		pinchPending *= scale
	}
}
