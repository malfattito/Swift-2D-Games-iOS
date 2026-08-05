/***********************************************************************
*Name: SGColorIndex
*Description: associates a color of the index image with a tile frame
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

// Guarda a cor como um inteiro 0xRRGGBB, que e a forma direta de comparar
// contra o pixel lido do mapa - no Java era um java.awt.Color e a comparacao
// descartava o alfa.
public struct SGColorIndex
{
	//Class attributes
	public let frameIndex: Int
	public let rgb: Int

	/***********************************************************
	*Name: SGColorIndex
	*Description: constructor
	*Parameters: Int, Int, Int, Int (frame index, red, green, blue)
	*Return: none
	************************************************************/
	public init(_ index: Int, _ red: Int, _ green: Int, _ blue: Int)
	{
		frameIndex = index
		rgb = ((red & 0xFF) << 16) | ((green & 0xFF) << 8) | (blue & 0xFF)
	}

	public func getFrameIndex() -> Int { return frameIndex }
}
