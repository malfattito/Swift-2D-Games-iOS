/***********************************************************************
*Name: SGEventBus
*Description: typed publish/subscribe between the parts of a scene that
*             should not know each other. A handler registered for a type
*             receives events of that type and of its subtypes; emit()
*             dispatches by the event's dynamic type and by the static type
*             it was emitted as. Handlers added or removed during a dispatch
*             take effect on the next one.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGEventSubscription
{
	private let onCancel: () -> Void
	public private(set) var isActive = true

	init(_ onCancel: @escaping () -> Void)
	{
		self.onCancel = onCancel
	}

	public func cancel()
	{
		guard isActive else { return }
		isActive = false
		onCancel()
	}
}

public final class SGEventBus
{
	private final class Handler
	{
		let call: (Any) -> Void
		init(_ call: @escaping (Any) -> Void) { self.call = call }
	}

	private var handlers: [ObjectIdentifier: [Handler]] = [:]

	public init() {}

	public func on<T>(_ type: T.Type = T.self, _ handler: @escaping (T) -> Void) -> SGEventSubscription
	{
		let key = ObjectIdentifier(T.self)
		let entry = Handler { event in
			if let typed = event as? T { handler(typed) }
		}
		handlers[key, default: []].append(entry)
		return SGEventSubscription { [weak self] in
			self?.handlers[key]?.removeAll { $0 === entry }
		}
	}

	public func emit<T>(_ event: T)
	{
		let dynamicKey = ObjectIdentifier(type(of: event as Any))
		let staticKey = ObjectIdentifier(T.self)

		if let list = handlers[dynamicKey]
		{
			for handler in list { handler.call(event) }
		}
		if dynamicKey != staticKey, let list = handlers[staticKey]
		{
			for handler in list { handler.call(event) }
		}
	}

	public func clear()
	{
		handlers.removeAll()
	}
}
