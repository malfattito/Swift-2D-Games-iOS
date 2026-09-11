// swift-tools-version:5.8
import PackageDescription

// Motor SGames2D + modulo Game (cenas), ambos cross-platform. O pacote existe
// para `swift build` compilar e verificar o codigo COMPARTILHADO no macOS host;
// o APP iOS (UIKit) e construido pelo projeto XcodeGen (project.yml), pois o
// SwiftPM nao produz um .app iOS. O host de render iOS (SGSurface+iOS.swift) e
// guardado por #if os(iOS), entao no build macOS ele apenas nao entra.
let package = Package(
	name: "2D-Games-Swift-iOS",
	platforms: [.macOS(.v13), .iOS(.v15)],
	targets: [
		.target(
			name: "SGames2D"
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
			dependencies: ["SGames2D", "Game"]
		)
	]
)
