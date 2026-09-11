/***********************************************************************
*Name: SGInputKey / SGInputAxis
*Description: every digital input the engine understands (gamepad buttons,
*             keyboard keys, TV remote, on-screen buttons) and every analog
*             axis. Scenes never read these directly: they read ACTIONS
*             through SGInputMap, so one game answers to touch, tilt, a
*             physical controller and a keyboard alike.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public enum SGInputKey: String, CaseIterable
{
	//Gamepad (GameController.framework: MFi, PlayStation, Xbox)
	case buttonA, buttonB, buttonX, buttonY
	case dpadUp, dpadDown, dpadLeft, dpadRight
	case leftShoulder, rightShoulder, leftTrigger, rightTrigger
	case leftThumbstickButton, rightThumbstickButton
	case menu, options, home

	//Controle remoto de TV (Siri Remote)
	case select, back, playPause

	//Teclado (host macOS / iPad com teclado)
	case arrowUp, arrowDown, arrowLeft, arrowRight
	case keyW, keyA, keyS, keyD
	case space, enter, escape, tab

	//Controles virtuais na tela
	case virtual1, virtual2, virtual3, virtual4
}

public enum SGInputAxis: String, CaseIterable
{
	case leftX, leftY, rightX, rightY
	case leftTrigger, rightTrigger
	//Inclinacao do aparelho (SGTilt), como um stick em [-1, 1]
	case tiltX, tiltY
}
