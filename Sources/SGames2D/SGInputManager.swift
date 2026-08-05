/***********************************************************************
*Name: SGInputManager
*Description: handles keyboard and mouse events
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import Foundation

// Porte fiel do JGInputManager. Distingue o estado continuo (keyPressed, tecla
// segurada agora) do estado de borda (keyTyped, a tecla foi solta neste quadro),
// com o esquema de dois buffers: a thread da interface preenche o pendente, o
// motor promove para o do quadro uma vez em beginFrame(), e a leitura nao
// consome - todos os objetos veem o mesmo evento durante o quadro inteiro.
public final class SGInputManager
{
	private let KEYS_NUMBER = 256

	//Teclas de hardware (keyCode do NSEvent, nao ASCII)
	public static let KEY_LEFT: Int = 123
	public static let KEY_RIGHT: Int = 124
	public static let KEY_DOWN: Int = 125
	public static let KEY_UP: Int = 126
	public static let KEY_SPACE: Int = 49
	public static let KEY_ESCAPE: Int = 53
	public static let KEY_ENTER: Int = 36

	//Estado continuo
	private var keyStates: [Bool]
	private var mouseState = false

	//Estado de borda: quantas vezes a tecla/botao foi solto. Buffer do quadro
	//(lido pela cena) e buffer pendente (preenchido pela interface).
	private var keyTypedFrame: [Int]
	private var keyTypedPending: [Int]
	private var mouseClickedFrame = 0
	private var mouseClickedPending = 0

	//Texto digitado, mesmo esquema de dois buffers
	private var typedPending = ""
	private var typedFrame = ""

	private var mousePosition = SGVector2D()
	private let inputLock = NSLock()

	public init()
	{
		keyStates = [Bool](repeating: false, count: KEYS_NUMBER)
		keyTypedFrame = [Int](repeating: 0, count: KEYS_NUMBER)
		keyTypedPending = [Int](repeating: 0, count: KEYS_NUMBER)
	}

	private func isValidKey(_ code: Int) -> Bool
	{
		return code >= 0 && code < KEYS_NUMBER
	}

	/*******************************************
	* Name: beginFrame
	* Description: promotes the pending edge events into the frame buffer the
	*              scene reads, and empties the pending one
	*******************************************/
	public func beginFrame()
	{
		inputLock.lock()
		for index in 0 ..< KEYS_NUMBER
		{
			keyTypedFrame[index] = keyTypedPending[index]
			keyTypedPending[index] = 0
		}
		mouseClickedFrame = mouseClickedPending
		mouseClickedPending = 0
		typedFrame = typedPending
		typedPending = ""
		inputLock.unlock()
	}

	public func reset()
	{
		inputLock.lock()
		for index in 0 ..< KEYS_NUMBER
		{
			keyStates[index] = false
			keyTypedFrame[index] = 0
			keyTypedPending[index] = 0
		}
		mouseState = false
		mouseClickedFrame = 0
		mouseClickedPending = 0
		typedPending = ""
		typedFrame = ""
		inputLock.unlock()
	}

	// ---- leitura pela cena --------------------------------------------------

	public func keyPressed(_ code: Int) -> Bool
	{
		guard isValidKey(code) else { return false }
		inputLock.lock(); defer { inputLock.unlock() }
		return keyStates[code]
	}

	public func keyTyped(_ code: Int) -> Bool
	{
		guard isValidKey(code) else { return false }
		inputLock.lock(); defer { inputLock.unlock() }
		return keyTypedFrame[code] > 0
	}

	public func keyReleased(_ code: Int) -> Bool { return keyTyped(code) }

	public func keyTypedCount(_ code: Int) -> Int
	{
		guard isValidKey(code) else { return 0 }
		inputLock.lock(); defer { inputLock.unlock() }
		return keyTypedFrame[code]
	}

	public func mousePressed() -> Bool
	{
		inputLock.lock(); defer { inputLock.unlock() }
		return mouseState
	}

	public func mouseClicked() -> Bool
	{
		inputLock.lock(); defer { inputLock.unlock() }
		return mouseClickedFrame > 0
	}

	public func mouseReleased() -> Bool { return mouseClicked() }

	public func getMousePosition() -> SGVector2D
	{
		inputLock.lock(); defer { inputLock.unlock() }
		return mousePosition
	}

	public func getTypedChars() -> String
	{
		inputLock.lock(); defer { inputLock.unlock() }
		return typedFrame
	}

	// ---- escrita pela SGView (thread da interface) --------------------------

	public func onKeyDown(_ code: Int)
	{
		guard isValidKey(code) else { return }
		inputLock.lock()
		keyStates[code] = true
		inputLock.unlock()
	}

	public func onKeyUp(_ code: Int, _ characters: String)
	{
		inputLock.lock()
		if isValidKey(code)
		{
			//Conta o evento mesmo que a tecla tenha sido pressionada e solta
			//entre dois quadros: um toque rapido nunca se perde
			keyTypedPending[code] += 1
			keyStates[code] = false
		}
		typedPending += characters
		inputLock.unlock()
	}

	public func onMouseDown()
	{
		inputLock.lock()
		mouseState = true
		inputLock.unlock()
	}

	public func onMouseUp()
	{
		inputLock.lock()
		mouseClickedPending += 1
		mouseState = false
		inputLock.unlock()
	}

	public func onMouseMoved(_ x: Double, _ y: Double)
	{
		inputLock.lock()
		mousePosition.setXY(x, y)
		inputLock.unlock()
	}
}
