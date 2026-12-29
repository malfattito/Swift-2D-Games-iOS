// swift-tools-version:5.8
import PackageDescription

// Tres camadas, com a regra de dependencia guardada por tool/check_core_imports.sh:
//   SGames2D      core portavel: Foundation, CoreGraphics, CoreText, ImageIO,
//                 AVFoundation (som). NUNCA UIKit/AppKit/CoreMotion/Metal.
//   SGames2DHost  host Apple: UIView + CALayer + gestos (iOS), sessao de audio,
//                 driver de CoreMotion. Guardado por #if os(...), compila vazio
//                 no macOS.
//   Game          as cenas do jogo; so depende do core.
// `swift build`/`swift test` verificam tudo no macOS host; o APP iOS (UIKit) e
// gerado pelo XcodeGen (project.yml), pois o SwiftPM nao produz um .app iOS.
let package = Package(
	name: "2D-Games-Swift-iOS",
	platforms: [.macOS(.v13), .iOS(.v15), .tvOS(.v15)],
	targets: [
		.target(
			name: "SGames2D"
		),
		.target(
			name: "SGames2DHost",
			dependencies: ["SGames2D"]
		),
		//Biblioteca de testes: o renderer gravador e as listas de desenho no
		//mesmo formato textual dos goldens do motor Dart
		.target(
			name: "SGames2DTesting",
			dependencies: ["SGames2D"]
		),
		.target(
			name: "Game",
			dependencies: ["SGames2D"],
			resources: [.copy("Resources/Images"), .copy("Resources/Sounds")]
		),
		//Testes do motor e das cenas, headless (back buffer sem superficie):
		//`swift test` no macOS, sem simulador
		.testTarget(
			name: "SGames2DTests",
			dependencies: ["SGames2D", "SGames2DHost", "SGames2DTesting", "Game"],
			//Os goldens sao lidos pelo caminho do arquivo de teste (#filePath),
			//nao pelo bundle
			exclude: ["goldens"]
		)
	]
)
