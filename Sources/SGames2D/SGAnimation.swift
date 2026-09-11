/***********************************************************************
*Name: SGAnimation
*Description: represents the animation sequence of image frames
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

public final class SGAnimation
{
	//Class attributes
	private var currentFrame: Int
	private var frames: [Int]
	private var fps: Int
	private var loop: Bool
	private let timer: SGTimer

	/***********************************************************
	*Name: SGAnimation
	*Description: parameterized constructor
	*Parameters: [Int]
	*Return: None
	************************************************************/
	public init(_ frames: [Int])
	{
		fps = 1
		currentFrame = 0
		self.frames = frames
		loop = true
		timer = SGTimer()
	}

	public func setLoop(_ loop: Bool) { self.loop = loop }

	public func getTotalFrames() -> Int { return frames.count }

	/***********************************************************
	*Name: isEnded
	*Description: determines if the current animation has ended or not.
	*             Always false to animations in loop
	*Parameters: None
	*Return: Bool
	************************************************************/
	public func isEnded() -> Bool
	{
		if loop
		{
			return false
		}

		return currentFrame >= frames.count
	}

	public func getCurrentFrame() -> Int { return getCurrentFrameIndex() }

	/***********************************************************
	*Name: getCurrentFrameIndex
	*Description: current frame index into the sprite sheet
	*Parameters: None
	*Return: Int
	************************************************************/
	public func getCurrentFrameIndex() -> Int
	{
		guard let last = frames.last else
		{
			//Animacao sem quadros: o sprite mostra o quadro 0 em vez de quebrar
			return 0
		}

		if currentFrame >= 0 && currentFrame < frames.count
		{
			return frames[currentFrame]
		}

		return last
	}

	/***********************************************************
	*Name: restart
	*Description: begin the animation again from the first frame
	*Parameters: None
	*Return: None
	************************************************************/
	public func restart()
	{
		timer.restart(getFrameInterval())
		currentFrame = 0
	}

	/***********************************************************
	*Name: getFrameInterval
	*Description: milliseconds each frame stays on screen. Never zero,
	*             which would make the animation loop spin forever.
	*Parameters: None
	*Return: Int64
	************************************************************/
	private func getFrameInterval() -> Int64
	{
		return (fps > 0) ? max(1, Int64(1000 / fps)) : 1000
	}

	public func setFPS(_ fps: Int)
	{
		self.fps = fps
		timer.restart(getFrameInterval())
	}

	/***********************************************************
	*Name: update
	*Description: updates the animation frame with time
	*Parameters: None
	*Return: None
	************************************************************/
	public func update()
	{
		timer.update()

		//Sem quadros nao ha o que avancar (e o % abaixo dividiria por zero)
		if frames.isEmpty
		{
			return
		}

		//Avanca quantos quadros couberem no tempo decorrido: com um laco
		//simples uma animacao mais rapida que a taxa de quadros ficaria lenta
		while timer.isTimeEnded()
		{
			if loop
			{
				currentFrame += 1
				currentFrame %= frames.count
			}
			else
			{
				currentFrame += (currentFrame < frames.count) ? 1 : 0

				if currentFrame >= frames.count
				{
					timer.restart()
					return
				}
			}

			//Desconta o intervalo em vez de zerar, preservando o tempo excedente
			timer.consume()
		}
	}
}
