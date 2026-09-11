//Comparacao de listas de desenho com os goldens em Tests/SGames2DTests/goldens,
//como o golden_helper.dart do motor Dart: UPDATE_GOLDENS=1 reescreve os
//arquivos; golden inexistente falha com instrucoes.

import Foundation
import SGames2D
import SGames2DTesting
import XCTest

enum Goldens
{
	static let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("goldens")

	static var update: Bool
	{
		guard let value = ProcessInfo.processInfo.environment["UPDATE_GOLDENS"] else { return false }
		return !value.isEmpty && value != "0" && value != "false"
	}
}

//Roda o run loop principal ate a pre-carga da proxima cena terminar (as
//entregas chegam pela thread principal)
func awaitLoading(_ engine: SGEngine, timeout: TimeInterval = 5)
{
	let deadline = Date().addingTimeInterval(timeout)
	while engine.scenes.isLoading && Date() < deadline
	{
		RunLoop.main.run(until: Date().addingTimeInterval(0.005))
	}
}

func expectDrawList(_ renderer: SGRecordingRenderer, _ name: String, drawingOnly: Bool = false,
                    file: StaticString = #filePath, line: UInt = #line)
{
	let url = Goldens.directory.appendingPathComponent("\(name).drawlist.txt")
	let actual = SGDrawList.serialize(renderer, drawingOnly: drawingOnly)

	if Goldens.update
	{
		try? FileManager.default.createDirectory(at: Goldens.directory, withIntermediateDirectories: true)
		try? actual.write(to: url, atomically: true, encoding: .utf8)
		return
	}

	guard let expected = try? String(contentsOf: url, encoding: .utf8) else
	{
		XCTFail("Golden \(url.path) nao existe. Rode com UPDATE_GOLDENS=1 para cria-lo.\n" +
		        "Gravadas \(renderer.calls.count) chamada(s):\n\(actual)", file: file, line: line)
		return
	}

	if let difference = SGDrawList.describeDifference(expected: expected, actual: actual)
	{
		XCTFail("A lista de desenho difere do golden \(url.lastPathComponent): \(difference)\n" +
		        "Rode com UPDATE_GOLDENS=1 para aceitar o desenho novo.", file: file, line: line)
	}
}
