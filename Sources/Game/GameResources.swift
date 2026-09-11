//Helper de recursos: substitui o getClass().getResource(...) do Java. O bundle
//muda conforme quem compila: no SwiftPM (swift build) e o Bundle.module gerado;
//no app iOS (Xcode) e o Bundle.main, com os recursos copiados para dentro do
//app. O SWIFT_PACKAGE e definido so pelo SwiftPM.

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

	static func image(_ name: String, _ ext: String = "png") -> URL
	{
		guard let url = bundle.url(forResource: name, withExtension: ext, subdirectory: "Images") else
		{
			//Devolve um caminho inexistente: o carregador loga e usa o placeholder
			SGLog.error("Resources: imagem \(name).\(ext) nao encontrada no bundle")
			return missing("Images", name, ext)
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
