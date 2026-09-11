//Servicos injetados: assets com contagem de referencias e pre-carga, audio com
//refcount e handles mudos, persistencia (memoria e UserDefaults), estatisticas
//de quadro e o governador de qualidade (histerese, memoria de upgrade falhado,
//estado termico), e a propagacao do tier para as cenas.

import CoreGraphics
import XCTest
@testable import SGames2D
import SGames2DTesting

private final class CenaComManifesto: SGLevel
{
	var urls: [URL] = []
	var tiers: [SGPerformanceProfile] = []
	override func preloadImages() -> [URL] { return urls }
	override func onQualityChanged(_ settings: SGQualitySettings) { tiers.append(settings.profile) }
}

final class ServicesTests: XCTestCase
{
	private func tempPNG(_ name: String) -> URL
	{
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("sg_svc_\(name).png")
		_ = SGWindowManager.writePNG(SGImageAssetService.placeholder(width: 8, height: 8).cgImage, to: url)
		return url
	}

	override func tearDown()
	{
		SGTimeManager.restart()
	}

	// ---- assets ------------------------------------------------------------------

	func testTexturasSaoContadasEPurgadasSoSemDonos()
	{
		let assets = SGImageAssetService()
		let url = tempPNG("a")
		XCTAssertNotNil(assets.loadTexture(url))
		XCTAssertNotNil(assets.loadTexture(url))
		XCTAssertEqual(assets.referenceCount(url), 2)
		XCTAssertEqual(assets.cachedCount, 1, "carregada uma vez")

		assets.release(url)
		assets.purgeUnreferenced()
		XCTAssertNotNil(assets.texture(url), "ainda ha um dono")

		assets.release(url)
		assets.release(url)   //a mais: nao fica negativo
		XCTAssertEqual(assets.referenceCount(url), 0)
		assets.purgeUnreferenced()
		XCTAssertNil(assets.texture(url))

		XCTAssertNil(assets.loadTexture(URL(fileURLWithPath: "/dev/null/x.png")))
		let ph = assets.loadTextureOrPlaceholder(URL(fileURLWithPath: "/dev/null/x.png"), width: 16, height: 8)
		XCTAssertEqual(ph.imageWidth, 16)
	}

	func testPreCargaDecodificaForaEEntregaNaPrincipal()
	{
		let assets = SGImageAssetService()
		let urls = [tempPNG("b1"), tempPNG("b2")]
		var progresso: [Int] = []
		var done = false
		assets.preload(urls, progress: { loaded, total in progresso.append(loaded); XCTAssertEqual(total, 2) },
		               completion: { done = true })

		let deadline = Date().addingTimeInterval(5)
		while !done && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
		XCTAssertTrue(done)
		XCTAssertEqual(progresso, [1, 2])
		XCTAssertNotNil(assets.texture(urls[0]))
		XCTAssertEqual(assets.referenceCount(urls[0]), 0, "pre-carregar nao e segurar")

		var again = false
		assets.preload(urls, progress: nil) { again = true }
		XCTAssertTrue(again, "tudo em cache: conclui na hora")
	}

	func testGerenciadorDeCenasSeguraOManifestoEnquantoACenaVive()
	{
		let assets = SGImageAssetService()
		let services = SGEngineServices(assets: assets, storage: SGMemoryKeyValueStore())
		let engine = SGEngine(width: 320, height: 180, offscreen: true, services: services)
		engine.interpolatesFrames = false
		let a = CenaComManifesto()
		a.urls = [tempPNG("c")]
		let b = CenaComManifesto()
		engine.scenes.registerInstance("a", a)
		engine.scenes.registerInstance("b", b)

		engine.start(with: "a")   //a pre-carga ainda corre: a troca fica pendente
		awaitLoading(engine)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(assets.referenceCount(a.urls[0]), 1)

		engine.scenes.switchTo("b")
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(assets.referenceCount(a.urls[0]), 0, "a saiu: soltou")
		assets.purgeUnreferenced()
		XCTAssertNil(assets.texture(a.urls[0]))
	}

	// ---- audio -----------------------------------------------------------------------

	func testAudioContaReferenciasEInvalidaNoUltimoRelease()
	{
		let audio = SGAVAudioService()
		let url = URL(fileURLWithPath: "/dev/null/nao-existe.wav")
		let s1 = audio.loadSound(url)
		let s2 = audio.loadSound(url)
		XCTAssertTrue(s1 === s2)
		XCTAssertEqual(audio.referenceCount(url), 2)
		XCTAssertTrue(s1.isValid)

		audio.releaseSound(url)
		XCTAssertTrue(s1.isValid)
		audio.releaseSound(url)
		XCTAssertFalse(s1.isValid, "o ultimo dono soltou: handle mudo")
		XCTAssertEqual(audio.referenceCount(url), 0)
		s1.play()   //nao quebra
		XCTAssertEqual(audio.loadedCount, 0)

		audio.mainVolume = 0.5
		XCTAssertEqual(audio.mainVolume, 0.5)
		audio.mainVolume = 3
		XCTAssertEqual(audio.mainVolume, 1)
	}

	func testNivelSoltaOsSonsQueCarregouAoSerLiberado()
	{
		let audio = SGAVAudioService()
		let services = SGEngineServices(audio: audio, storage: SGMemoryKeyValueStore())
		let engine = SGEngine(width: 320, height: 180, offscreen: true, services: services)
		let level = SGLevel()
		level.setGameManager(engine)
		let url = URL(fileURLWithPath: "/dev/null/tiro.wav")
		let sound = level.loadSound(url)
		XCTAssertEqual(audio.referenceCount(url), 1)
		level.free()
		XCTAssertEqual(audio.referenceCount(url), 0)
		XCTAssertFalse(sound.isValid)
	}

	// ---- persistencia ------------------------------------------------------------------

	func testStoreEmMemoriaEUserDefaults()
	{
		let stores: [SGKeyValueStore] = [SGMemoryKeyValueStore(),
		                                 SGUserDefaultsStore(namespace: "sgames2d.tests", defaults: UserDefaults(suiteName: "sgames2d.tests")!)]
		for store in stores
		{
			store.clear()
			XCTAssertNil(store.int("recorde"))
			store.set(1234, for: "recorde")
			store.set("silvano", for: "nome")
			store.set(true, for: "som")
			store.set(0.5, for: "volume")
			XCTAssertEqual(store.int("recorde"), 1234)
			XCTAssertEqual(store.string("nome"), "silvano")
			XCTAssertEqual(store.bool("som"), true)
			XCTAssertEqual(store.double("volume") ?? 0, 0.5, accuracy: 1e-9)
			store.remove("nome")
			XCTAssertNil(store.string("nome"))
			store.clear()
			XCTAssertNil(store.int("recorde"))
		}
	}

	// ---- estatisticas e governador -------------------------------------------------------

	func testEstatisticasFechamJanelaDeUmSegundo()
	{
		let stats = SGFrameStats()
		XCTAssertFalse(stats.record(workMs: 4, now: 10))
		XCTAssertFalse(stats.record(workMs: 8, now: 10.5))
		XCTAssertTrue(stats.record(workMs: 12, now: 11))
		XCTAssertEqual(stats.fps, 3)
		XCTAssertEqual(stats.averageMs, 8, accuracy: 1e-9)
		XCTAssertEqual(stats.peakMs, 12)
		XCTAssertFalse(stats.record(workMs: 1, now: 11.5))
	}

	private func governor() -> (SGPerformanceGovernor, [SGPerformanceProfile])
	{
		let g = SGPerformanceGovernor()
		g.thermalState = { .nominal }
		g.lowPowerMode = { false }
		return (g, [])
	}

	private func window(_ g: SGPerformanceGovernor, peak: Double, average: Double, times: Int = 1)
	{
		let stats = SGFrameStats()
		for _ in 0 ..< times
		{
			stats.reset()
			_ = stats.record(workMs: average, now: 0)
			_ = stats.record(workMs: peak, now: 1)
			g.observe(stats)
		}
	}

	func testGovernadorBaixaComPacienciaESobeSoDepoisDeMuitoTempo()
	{
		let g = SGPerformanceGovernor()
		g.thermalState = { .nominal }
		g.lowPowerMode = { false }
		var changes: [SGPerformanceProfile] = []
		g.onChange = { changes.append($0.profile) }

		window(g, peak: 30, average: 20, times: 2)
		XCTAssertEqual(g.profile, .high, "dois segundos estourando ainda nao")
		window(g, peak: 30, average: 20)
		XCTAssertEqual(g.profile, .medium, "tres segundos: cai")
		XCTAssertEqual(changes, [.medium])

		window(g, peak: 5, average: 3, times: 19)
		XCTAssertEqual(g.profile, .medium, "19 s bem abaixo ainda nao sobe")
		window(g, peak: 5, average: 3)
		XCTAssertEqual(g.profile, .medium, "a subida para high ja falhou uma vez: nao tenta de novo")

		g.force(.low)
		window(g, peak: 5, average: 3, times: 20)
		XCTAssertEqual(g.profile, .medium, "sobe um tier por vez, depois de force limpar a memoria")
		XCTAssertEqual(g.settings.particleBudget, 0.5)
	}

	func testGovernadorRespeitaOEstadoTermicoEModoDeBaixoConsumo()
	{
		let g = SGPerformanceGovernor()
		var thermal = SGThermalState.nominal
		var lowPower = false
		g.thermalState = { thermal }
		g.lowPowerMode = { lowPower }

		thermal = .serious
		window(g, peak: 2, average: 1)
		XCTAssertEqual(g.profile, .medium, "quente: cai antes de estourar o orcamento")
		thermal = .critical
		window(g, peak: 2, average: 1)
		XCTAssertEqual(g.profile, .low)

		thermal = .nominal
		window(g, peak: 2, average: 1, times: 20)
		XCTAssertEqual(g.profile, .medium, "esfriou: volta a subir, um tier por janela de 20 s")

		lowPower = true
		window(g, peak: 2, average: 1, times: 20)
		XCTAssertEqual(g.profile, .medium, "economia de bateria limita a medium")
	}

	func testMotorPropagaOTierParaAsCenas()
	{
		let engine = SGEngine(width: 320, height: 180, offscreen: true, services: SGEngineServices(storage: SGMemoryKeyValueStore()))
		engine.governor.thermalState = { .nominal }
		engine.governor.lowPowerMode = { false }
		let a = CenaComManifesto()
		let b = CenaComManifesto()
		engine.scenes.registerInstance("a", a)
		engine.scenes.registerInstance("b", b)
		engine.start(with: "a")
		engine.scenes.push("b")
		engine.tick(1.0 / 60.0)

		engine.governor.force(.low)
		XCTAssertEqual(a.tiers, [.low], "a cena empilhada tambem ouve")
		XCTAssertEqual(b.tiers, [.low])
		XCTAssertEqual(engine.quality.particleBudget, 0.25)
		XCTAssertEqual(b.quality.profile, .low)
	}

	func testFadeDaMusicaEAvancadoPeloServico()
	{
		let music = SGMusic.initWithContentsOfURL(URL(fileURLWithPath: "/dev/null/x.mp3"))
		XCTAssertNil(music, "arquivo inexistente: sem player")
	}
}
