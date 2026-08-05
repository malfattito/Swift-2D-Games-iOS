//Helper de recursos: substitui o getClass().getResource(...) do Java. O bundle
//muda conforme quem compila: no SwiftPM (swift build) e o Bundle.module gerado;
//no app iOS (Xcode) e o Bundle.main, com os recursos copiados para dentro do
//app. O SWIFT_PACKAGE e definido so pelo SwiftPM.

import Foundation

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
			fatalError("Resources: imagem \(name).\(ext) nao encontrada no bundle")
		}
		return url
	}

	static func sound(_ name: String, _ ext: String) -> URL
	{
		guard let url = bundle.url(forResource: name, withExtension: ext, subdirectory: "Sounds") else
		{
			fatalError("Resources: som \(name).\(ext) nao encontrado no bundle")
		}
		return url
	}
}
