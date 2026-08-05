/***********************************************************************
*Name: SGVector2D
*Description: This class represents a 2D vector
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics

// Valor, nao referencia: em Swift um vetor 2D e um struct. Um sprite continua
// mutando o proprio vetor por sprite.position.setX(...), pois position e uma
// propriedade var de uma classe; o que muda em relacao ao Java e que atribuir
// um vetor a outro copia, em vez de compartilhar a referencia.
public struct SGVector2D
{
	//Class attributes
	public var x: Double
	public var y: Double

	/***********************************************************
	*Name: SGVector2D
	*Description: No parameters constructor
	*Parameters: None
	*Return: None
	************************************************************/
	public init()
	{
		x = 0.0
		y = 0.0
	}

	/***********************************************************
	*Name: SGVector2D
	*Description: parameterized constructor
	*Parameters: Double, Double
	*Return: None
	************************************************************/
	public init(_ px: Double, _ py: Double)
	{
		x = px
		y = py
	}

	//Espelho fiel da API do JGVector2D, para que uma cena portada do Java
	//continue lendo igual (getX/setX/setXY)
	public func getX() -> Double { return x }
	public func getY() -> Double { return y }
	public mutating func setX(_ px: Double) { x = px }
	public mutating func setY(_ py: Double) { y = py }
	public mutating func setXY(_ px: Double, _ py: Double) { x = px; y = py }

	//Arredonda os dois eixos para baixo, como o Math.floor da conversao
	//tela->celula
	public func floored() -> SGVector2D { return SGVector2D(x.rounded(.down), y.rounded(.down)) }
}
