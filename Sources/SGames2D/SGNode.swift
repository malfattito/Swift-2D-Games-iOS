/***********************************************************************
*Name: SGNode
*Description: a node of the scene tree: a 2D transform (position, rotation,
*             scale) relative to the parent, a z-order among siblings,
*             children, attachable behaviors and a velocity in units per
*             second. update(dt) records the transform of the previous step
*             so a frame drawn between two steps can interpolate; showing a
*             hidden node, or snapTransform(), draws it exactly where it is
*             (a recycled sprite must not slide across the screen).
*             Subclasses draw in onRender, at the origin of their own space.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public struct SGTransform2D: Equatable
{
	public var position: SGVector2D
	public var rotation: Double
	public var scale: SGVector2D

	public init(position: SGVector2D = .zero, rotation: Double = 0, scale: SGVector2D = .one)
	{
		self.position = position
		self.rotation = rotation
		self.scale = scale
	}

	public static let identity = SGTransform2D()

	public var matrix: CGAffineTransform
	{
		return CGAffineTransform.compose(x: position.x, y: position.y, rotation: rotation,
		                                 scaleX: scale.x, scaleY: scale.y)
	}

	public func lerp(_ target: SGTransform2D, _ t: Double) -> SGTransform2D
	{
		return SGTransform2D(position: position.lerp(target.position, t),
		                     rotation: rotation + (target.rotation - rotation) * t,
		                     scale: scale.lerp(target.scale, t))
	}
}

//Logica anexavel a um no (o Component do GameObject+Component)
open class SGBehavior
{
	public internal(set) weak var owner: SGNode?
	public var enabled = true

	public init() {}

	open func onAttach(_ node: SGNode) {}
	open func update(_ dt: TimeInterval) {}
	open func onDetach(_ node: SGNode) {}
}

open class SGNode
{
	public var name: String?
	public var transform = SGTransform2D()
	public var tags: Set<String> = []

	//Velocidade em unidades por segundo, aplicada a cada passo antes de onUpdate
	public var velocity = SGVector2D.zero

	public var zIndex = 0
	{
		didSet { if zIndex != oldValue { parent?.needsSort = true } }
	}

	//Aparecer depois de escondido desenha o no exatamente onde ele esta
	public var visible = true
	{
		didSet { if visible && !oldValue { snapTransform() } }
	}

	public var enabled = true

	public private(set) weak var parent: SGNode?
	public private(set) var children: [SGNode] = []
	public private(set) var behaviors: [SGBehavior] = []

	private var sortedChildren: [SGNode] = []
	fileprivate var needsSort = false
	private var previous: SGTransform2D?

	public init(name: String? = nil)
	{
		self.name = name
	}

	// ---- atalhos da transformacao ----------------------------------------------

	public var position: SGVector2D
	{
		get { return transform.position }
		set { transform.position = newValue }
	}

	public var rotation: Double
	{
		get { return transform.rotation }
		set { transform.rotation = newValue }
	}

	public var scale: SGVector2D
	{
		get { return transform.scale }
		set { transform.scale = newValue }
	}

	// ---- arvore ---------------------------------------------------------------

	@discardableResult
	public func add(_ child: SGNode) -> SGNode
	{
		child.parent?.remove(child)
		child.parent = self
		children.append(child)
		needsSort = true
		return child
	}

	public func addAll(_ nodes: [SGNode])
	{
		for node in nodes { add(node) }
	}

	public func remove(_ child: SGNode)
	{
		guard let index = children.firstIndex(where: { $0 === child }) else { return }
		children.remove(at: index)
		child.parent = nil
		needsSort = true
	}

	public func removeFromParent()
	{
		parent?.remove(self)
	}

	public func clearChildren()
	{
		for child in children { child.parent = nil }
		children.removeAll()
		sortedChildren.removeAll()
		needsSort = false
	}

	public func findByName(_ name: String) -> SGNode?
	{
		if self.name == name { return self }
		for child in children
		{
			if let found = child.findByName(name) { return found }
		}
		return nil
	}

	//A transformacao ate a raiz
	public var worldTransform: CGAffineTransform
	{
		var t = transform.matrix
		var node = parent
		while let p = node
		{
			t = t.concatenating(p.transform.matrix)
			node = p.parent
		}
		return t
	}

	public var worldPosition: SGVector2D
	{
		return worldTransform.apply(.zero)
	}

	// ---- behaviors -------------------------------------------------------------

	public func addBehavior(_ behavior: SGBehavior)
	{
		behavior.owner = self
		behaviors.append(behavior)
		behavior.onAttach(self)
	}

	public func removeBehavior(_ behavior: SGBehavior)
	{
		guard let index = behaviors.firstIndex(where: { $0 === behavior }) else { return }
		behaviors.remove(at: index)
		behavior.onDetach(self)
		behavior.owner = nil
	}

	public func behavior<T: SGBehavior>(_ type: T.Type) -> T?
	{
		for b in behaviors
		{
			if let typed = b as? T { return typed }
		}
		return nil
	}

	// ---- passo ------------------------------------------------------------------

	public func update(_ dt: TimeInterval)
	{
		guard enabled else { return }

		//O estado do passo anterior, para a interpolacao do render
		previous = transform

		if velocity != .zero
		{
			transform.position += velocity * dt
		}

		for b in behaviors where b.enabled
		{
			b.update(dt)
		}

		onUpdate(dt)

		for index in 0 ..< children.count
		{
			children[index].update(dt)
		}
	}

	open func onUpdate(_ dt: TimeInterval) {}

	public func snapTransform()
	{
		previous = nil
	}

	//A transformacao que o quadro desenha: entre o passo anterior e o atual
	public func interpolatedTransform(_ alpha: Double) -> SGTransform2D
	{
		guard let previous = previous, alpha < 1 else { return transform }
		return previous.lerp(transform, alpha)
	}

	// ---- render -----------------------------------------------------------------

	public func render(_ renderer: SGRenderer)
	{
		guard visible else { return }

		let t = interpolatedTransform(renderer.interpolation)

		//Uma folha entrega a transformacao direto a chamada de desenho (um
		//sprite vira um unico drawImage); um no identidade nao empilha nada.
		//E o que o motor Dart faz, e o que os goldens compartilhados mostram.
		if children.isEmpty && onRenderLeaf(renderer, t)
		{
			return
		}

		let identity = t == .identity
		if !identity
		{
			renderer.pushTransform(translation: t.position, rotation: t.rotation, scale: t.scale)
		}
		onRender(renderer)

		if needsSort
		{
			//Ordenacao estavel por zIndex: empates ficam na ordem de insercao
			sortedChildren = children.enumerated().sorted
			{
				$0.element.zIndex != $1.element.zIndex ? $0.element.zIndex < $1.element.zIndex : $0.offset < $1.offset
			}.map { $0.element }
			needsSort = false
		}

		for index in 0 ..< sortedChildren.count
		{
			sortedChildren[index].render(renderer)
		}

		if !identity
		{
			renderer.pop()
		}
	}

	open func onRender(_ renderer: SGRenderer) {}

	//Desenha sem empilhar, com a transformacao em maos; devolve false para
	//cair no caminho normal (push + onRender + pop)
	open func onRenderLeaf(_ renderer: SGRenderer, _ transform: SGTransform2D) -> Bool
	{
		return false
	}

	//Folhas so transladadas desenham deslocadas, sem push
	func translationOnly(_ t: SGTransform2D) -> SGVector2D?
	{
		return t.rotation == 0 && t.scale == .one ? t.position : nil
	}
}

// ---- nos prontos --------------------------------------------------------------

public final class SGRectangleNode: SGNode
{
	public var size: SGVector2D
	public var paint: SGPaint
	public var anchor = SGVector2D.half

	public init(size: SGVector2D, paint: SGPaint, name: String? = nil)
	{
		self.size = size
		self.paint = paint
		super.init(name: name)
	}

	public override func onRender(_ renderer: SGRenderer)
	{
		renderer.drawRect(CGRect(x: -anchor.x * size.x, y: -anchor.y * size.y, width: size.x, height: size.y), paint)
	}

	public override func onRenderLeaf(_ renderer: SGRenderer, _ transform: SGTransform2D) -> Bool
	{
		guard let p = translationOnly(transform) else { return false }
		renderer.drawRect(CGRect(x: p.x - anchor.x * size.x, y: p.y - anchor.y * size.y, width: size.x, height: size.y), paint)
		return true
	}
}

public final class SGCircleNode: SGNode
{
	public var radius: Double
	public var paint: SGPaint

	public init(radius: Double, paint: SGPaint, name: String? = nil)
	{
		self.radius = radius
		self.paint = paint
		super.init(name: name)
	}

	public override func onRender(_ renderer: SGRenderer)
	{
		renderer.drawCircle(center: .zero, radius: radius, paint)
	}

	public override func onRenderLeaf(_ renderer: SGRenderer, _ transform: SGTransform2D) -> Bool
	{
		guard let p = translationOnly(transform) else { return false }
		renderer.drawCircle(center: p, radius: radius, paint)
		return true
	}
}

public final class SGTextNode: SGNode
{
	public var text: String
	public var style: SGTextStyle

	public init(_ text: String, style: SGTextStyle = .caption, name: String? = nil)
	{
		self.text = text
		self.style = style
		super.init(name: name)
	}

	public override func onRender(_ renderer: SGRenderer)
	{
		renderer.drawText(text, at: .zero, style: style)
	}

	public override func onRenderLeaf(_ renderer: SGRenderer, _ transform: SGTransform2D) -> Bool
	{
		guard let p = translationOnly(transform) else { return false }
		renderer.drawText(text, at: p, style: style)
		return true
	}

	public func measure(_ renderer: SGRenderer) -> SGVector2D
	{
		return renderer.measureText(text, style: style)
	}
}
