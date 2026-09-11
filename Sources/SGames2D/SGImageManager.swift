/***********************************************************************
*Name: SGImageManager
*Description: the Java-era static facade, kept for the call sites that
*             predate services. Everything forwards to
*             SGImageAssetService.default; new code takes
*             engine.services.assets instead.
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation

public enum SGImageManager
{
	public static func loadImage(_ url: URL) -> SGImage?
	{
		return SGImageAssetService.default.loadTexture(url)
	}

	public static func loadImageOrPlaceholder(_ url: URL, width: Int, height: Int) -> SGImage
	{
		return SGImageAssetService.default.loadTextureOrPlaceholder(url, width: width, height: height)
	}

	public static func placeholder(width: Int, height: Int, id: String = "placeholder") -> SGImage
	{
		return SGImageAssetService.placeholder(width: width, height: height, id: id)
	}

	public static func cached(_ url: URL) -> SGImage?
	{
		return SGImageAssetService.default.texture(url)
	}

	public static func store(_ image: SGImage, for url: URL)
	{
		SGImageAssetService.default.store(image, for: url)
	}

	public static func free()
	{
		SGImageAssetService.default.clear()
	}
}
