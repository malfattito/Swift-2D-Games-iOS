//Helper de recursos: substitui o getClass().getResource(...) do Java. O bundle
//muda conforme quem compila: no SwiftPM (swift build) e o Bundle.module gerado;
//no app iOS (Xcode) e o Bundle.main, com os recursos copiados para dentro do
//app. O SWIFT_PACKAGE e definido so pelo SwiftPM. As pastas Images e Sounds sao
//copiadas inteiras (folder reference / .copy), entao as subpastas por jogo
//(horizontal, isometric, topdown) chegam intactas ao bundle.

import Foundation
import SGames2D

enum Resources
{
	private static var bundle: Bundle
	{
		#if SWIFT_PACKAGE
		return .module
		#else
		return .main
		#endif
	}

	//Uma imagem de Images/ ou de uma subpasta (folder: "horizontal")
	static func image(_ name: String, _ ext: String = "png", folder: String? = nil) -> URL
	{
		let subdirectory = folder.map { "Images/\($0)" } ?? "Images"
		guard let url = bundle.url(forResource: name, withExtension: ext, subdirectory: subdirectory) else
		{
			//Devolve um caminho inexistente: o carregador loga e usa o placeholder
			SGLog.error("Resources: imagem \(subdirectory)/\(name).\(ext) nao encontrada no bundle")
			return missing(subdirectory, name, ext)
		}
		return url
	}

	static func sound(_ name: String, _ ext: String) -> URL
	{
		guard let url = bundle.url(forResource: name, withExtension: ext, subdirectory: "Sounds") else
		{
			//Devolve um caminho inexistente: o efeito nasce mudo em vez de quebrar
			SGLog.error("Resources: som \(name).\(ext) nao encontrado no bundle")
			return missing("Sounds", name, ext)
		}
		return url
	}

	private static func missing(_ folder: String, _ name: String, _ ext: String) -> URL
	{
		return URL(fileURLWithPath: "/dev/null/missing-asset/\(folder)/\(name).\(ext)")
	}
}
