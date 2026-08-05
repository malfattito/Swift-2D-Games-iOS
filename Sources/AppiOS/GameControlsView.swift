//Controles na tela para o jogo (shoot-'em-up), que no desktop usava teclado.
//Cada botao alimenta o mesmo SGInputManager com os keyCodes de hardware que as
//cenas ja esperam (KEY_LEFT, KEY_SPACE, ...), entao a logica do jogo nao muda.
//
//Pass-through: fora dos botoes o hitTest devolve nil, deixando o toque chegar a
//superficie do jogo embaixo - assim o menu (que e navegado por toque, como o
//mouse no desktop) continua funcionando com os controles sobrepostos.

import UIKit
import SGames2D

final class GameControlsView: UIView
{
	private weak var inputManager: SGInputManager?

	private let buttonSize: CGFloat = 66
	private let gap: CGFloat = 8

	private var leftButton = UIButton(type: .custom)
	private var rightButton = UIButton(type: .custom)
	private var upButton = UIButton(type: .custom)
	private var downButton = UIButton(type: .custom)
	private var fireButton = UIButton(type: .custom)
	private var backButton = UIButton(type: .custom)

	init(inputManager: SGInputManager?)
	{
		self.inputManager = inputManager
		super.init(frame: .zero)
		backgroundColor = .clear

		//Direcionais: pressiona segura a tecla, solta libera (movimento continuo)
		configureHold(leftButton, "\u{25C0}", key: SGInputManager.KEY_LEFT)
		configureHold(rightButton, "\u{25B6}", key: SGInputManager.KEY_RIGHT)
		configureHold(upButton, "\u{25B2}", key: SGInputManager.KEY_UP)
		configureHold(downButton, "\u{25BC}", key: SGInputManager.KEY_DOWN)

		//Tiro: segura para atirar (KEY_SPACE, continuo); tambem manda KEY_ENTER,
		//que so tem efeito no game over (reinicia), sem atrapalhar o jogo
		style(fireButton, "\u{25CF}")
		fireButton.addTarget(self, action: #selector(fireDown), for: .touchDown)
		fireButton.addTarget(self, action: #selector(fireUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])

		//Voltar: um toque = um KEY_ESCAPE (evento de borda), que volta ao menu
		style(backButton, "ESC")
		backButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .bold)
		backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)

		for b in [leftButton, rightButton, upButton, downButton, fireButton, backButton]
		{
			addSubview(b)
		}
	}

	@available(*, unavailable)
	required init?(coder: NSCoder)
	{
		fatalError("GameControlsView: init(coder:) nao suportado")
	}

	// ---- estilo e ligacao ---------------------------------------------------

	private func style(_ button: UIButton, _ title: String)
	{
		button.setTitle(title, for: .normal)
		button.setTitleColor(.white, for: .normal)
		button.titleLabel?.font = .systemFont(ofSize: 24, weight: .bold)
		button.backgroundColor = UIColor.white.withAlphaComponent(0.18)
		button.layer.cornerRadius = 12
		button.layer.borderWidth = 1
		button.layer.borderColor = UIColor.white.withAlphaComponent(0.35).cgColor
	}

	private func configureHold(_ button: UIButton, _ title: String, key: Int)
	{
		style(button, title)
		button.tag = key
		button.addTarget(self, action: #selector(holdDown(_:)), for: .touchDown)
		button.addTarget(self, action: #selector(holdUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
	}

	@objc private func holdDown(_ sender: UIButton) { inputManager?.onKeyDown(sender.tag) }
	@objc private func holdUp(_ sender: UIButton) { inputManager?.onKeyUp(sender.tag, "") }

	@objc private func fireDown()
	{
		inputManager?.onKeyDown(SGInputManager.KEY_SPACE)
		inputManager?.onKeyDown(SGInputManager.KEY_ENTER)
	}

	@objc private func fireUp()
	{
		inputManager?.onKeyUp(SGInputManager.KEY_SPACE, "")
		inputManager?.onKeyUp(SGInputManager.KEY_ENTER, "")
	}

	@objc private func backTapped()
	{
		inputManager?.onKeyUp(SGInputManager.KEY_ESCAPE, "")
	}

	// ---- layout: D-pad embaixo a esquerda, tiro a direita, voltar em cima ----

	override func layoutSubviews()
	{
		super.layoutSubviews()

		let inset = safeAreaInsets
		let s = buttonSize
		let margin: CGFloat = 18

		//D-pad em cruz, canto inferior esquerdo
		let baseX = inset.left + margin
		let baseY = bounds.height - inset.bottom - margin - (s * 3 + gap * 2)

		upButton.frame    = CGRect(x: baseX + s + gap,     y: baseY,                 width: s, height: s)
		leftButton.frame  = CGRect(x: baseX,               y: baseY + s + gap,       width: s, height: s)
		downButton.frame  = CGRect(x: baseX + s + gap,     y: baseY + s + gap,       width: s, height: s)
		rightButton.frame = CGRect(x: baseX + (s + gap)*2, y: baseY + s + gap,       width: s, height: s)

		//Tiro, canto inferior direito
		let fireSize = s * 1.4
		fireButton.frame = CGRect(x: bounds.width - inset.right - margin - fireSize,
		                          y: bounds.height - inset.bottom - margin - fireSize,
		                          width: fireSize, height: fireSize)
		fireButton.layer.cornerRadius = fireSize / 2

		//Voltar, canto superior esquerdo
		backButton.frame = CGRect(x: inset.left + margin, y: inset.top + margin, width: s, height: s * 0.6)
	}

	// ---- pass-through: so os botoes capturam; o resto vai para a superficie ---

	override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView?
	{
		let hit = super.hitTest(point, with: event)
		return hit === self ? nil : hit
	}
}
