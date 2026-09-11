/***********************************************************************
*Name: SGFrameStats / SGPerformanceGovernor
*Description: SGFrameStats measures the work of each frame (logic plus
*             render) over a one second window: fps, average and peak.
*             SGPerformanceGovernor watches it with hysteresis: three
*             seconds over budget lower the quality tier, twenty seconds
*             well under raise it, and a tier an upgrade already failed
*             from is not retried. On Apple hardware it also reads the
*             thermal state and low power mode, so the tier drops BEFORE
*             the frame budget is blown. Scenes hear about changes through
*             SGLevel.onQualityChanged and read engine.quality.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGFrameStats
{
	public private(set) var fps = 0
	public private(set) var averageMs = 0.0
	public private(set) var peakMs = 0.0
	public private(set) var lastMs = 0.0

	//Opcional: o zero e um instante valido (relogio manual dos testes)
	private var windowStart: TimeInterval?
	private var frames = 0
	private var sumMs = 0.0
	private var maxMs = 0.0

	public init() {}

	//Devolve true quando fechou uma janela de um segundo
	@discardableResult
	public func record(workMs: Double, now: TimeInterval) -> Bool
	{
		lastMs = workMs
		frames += 1
		sumMs += workMs
		maxMs = max(maxMs, workMs)

		let start = windowStart ?? now
		windowStart = start
		guard now - start >= 1.0 else { return false }

		fps = frames
		averageMs = frames > 0 ? sumMs / Double(frames) : 0
		peakMs = maxMs
		frames = 0
		sumMs = 0
		maxMs = 0
		windowStart = now
		return true
	}

	public func reset()
	{
		fps = 0; averageMs = 0; peakMs = 0; lastMs = 0
		windowStart = nil; frames = 0; sumMs = 0; maxMs = 0
	}
}

public enum SGPerformanceProfile: Int, Comparable
{
	case low = 0, medium = 1, high = 2

	public static func < (a: SGPerformanceProfile, b: SGPerformanceProfile) -> Bool { return a.rawValue < b.rawValue }

	public var lower: SGPerformanceProfile { return SGPerformanceProfile(rawValue: rawValue - 1) ?? .low }
	public var higher: SGPerformanceProfile { return SGPerformanceProfile(rawValue: rawValue + 1) ?? .high }

	public var settings: SGQualitySettings
	{
		switch self
		{
		case .high: return SGQualitySettings(profile: self, particleBudget: 1.0, effectsEnabled: true, logicStepScale: 1)
		case .medium: return SGQualitySettings(profile: self, particleBudget: 0.5, effectsEnabled: true, logicStepScale: 1)
		case .low: return SGQualitySettings(profile: self, particleBudget: 0.25, effectsEnabled: false, logicStepScale: 2)
		}
	}
}

public struct SGQualitySettings: Equatable
{
	public let profile: SGPerformanceProfile
	//Fracao das particulas (SGParticleEmitter.budget)
	public let particleBudget: Double
	public let effectsEnabled: Bool
	//Multiplicador do passo logico (2 = metade dos passos por segundo)
	public let logicStepScale: Double
}

public enum SGThermalState
{
	case nominal, fair, serious, critical

	//Do ProcessInfo (Foundation; nao e UIKit)
	public static var current: SGThermalState
	{
		switch ProcessInfo.processInfo.thermalState
		{
		case .nominal: return .nominal
		case .fair: return .fair
		case .serious: return .serious
		case .critical: return .critical
		@unknown default: return .nominal
		}
	}
}

public final class SGPerformanceGovernor
{
	public private(set) var profile: SGPerformanceProfile
	public var enabled = true

	//Limiares e paciencia (segundos), como no Dart
	public var overBudgetMs = 16.0
	public var underBudgetMs = 8.0
	public var patienceSeconds = 3.0
	public var upgradeAfterSeconds = 20.0

	//Fontes do aparelho, injetaveis nos testes
	public var thermalState: () -> SGThermalState = { SGThermalState.current }
	public var lowPowerMode: () -> Bool = { ProcessInfo.processInfo.isLowPowerModeEnabled }

	public var onChange: ((SGQualitySettings) -> Void)?

	private var overSeconds = 0.0
	private var underSeconds = 0.0
	private var failedUpgrade: SGPerformanceProfile?

	public init(profile: SGPerformanceProfile = .high)
	{
		self.profile = profile
	}

	public var settings: SGQualitySettings { return profile.settings }

	//O teto que o aparelho impoe agora: quente ou economizando bateria
	public var deviceCap: SGPerformanceProfile
	{
		switch thermalState()
		{
		case .critical: return .low
		case .serious: return .medium
		case .fair, .nominal: return lowPowerMode() ? .medium : .high
		}
	}

	//Uma janela de estatisticas fechada (um segundo)
	public func observe(_ stats: SGFrameStats, windowSeconds: Double = 1.0)
	{
		guard enabled else { return }

		let cap = deviceCap
		if profile > cap
		{
			set(cap)
			overSeconds = 0
			underSeconds = 0
			return
		}

		if stats.peakMs > overBudgetMs
		{
			overSeconds += windowSeconds
			underSeconds = 0
			if overSeconds >= patienceSeconds && profile > .low
			{
				//Um rebaixamento marca o tier de onde caiu como "ja falhou"
				failedUpgrade = profile
				set(profile.lower)
				overSeconds = 0
			}
		}
		else if stats.averageMs < underBudgetMs
		{
			underSeconds += windowSeconds
			overSeconds = 0
			if underSeconds >= upgradeAfterSeconds && profile < cap
			{
				let next = profile.higher
				if failedUpgrade == nil || next < failedUpgrade!
				{
					set(next)
				}
				underSeconds = 0
			}
		}
		else
		{
			overSeconds = 0
			underSeconds = 0
		}
	}

	public func force(_ profile: SGPerformanceProfile)
	{
		failedUpgrade = nil
		set(profile)
	}

	private func set(_ next: SGPerformanceProfile)
	{
		guard next != profile else { return }
		profile = next
		onChange?(next.settings)
	}
}
