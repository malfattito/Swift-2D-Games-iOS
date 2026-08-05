/***********************************************************************
*Name: SGImageManager
*Description: caches loaded images by URL
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import Foundation

// O JGImageManager do Java contava referencias na mao para liberar os pixels
// quando o ultimo dono soltava. Em Swift isso e o ARC da linguagem: o cache
// guarda a imagem enquanto alguem a referencia, e nao ha free() manual. Mantido
// so o cache por URL para que o mesmo arquivo carregue uma unica vez.
public enum SGImageManager
{
	private static var cache: [URL: SGImage] = [:]

	/***********************************************************
	*Name: loadImage
	*Description: returns the cached image for a URL, loading it once
	*Parameters: URL
	*Return: SGImage?
	************************************************************/
	public static func loadImage(_ url: URL) -> SGImage?
	{
		if let cached = cache[url]
		{
			return cached
		}

		guard let image = SGImage(url: url) else
		{
			return nil
		}

		cache[url] = image
		return image
	}

	/***********************************************************
	*Name: free
	*Description: drop the whole cache (called on engine teardown)
	*Parameters: none
	*Return: none
	************************************************************/
	public static func free()
	{
		cache.removeAll()
	}
}
