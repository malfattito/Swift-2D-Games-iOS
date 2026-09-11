//Ponto de entrada do jogo no macOS: uma janela de 1280x720 (proporcao do
//design 1920x1080) com a SGGameContainerViewMac, que sobe o SGGameHostMac no
//primeiro layout. Teclado (setas/WASD, espaco, ESC) e mouse entram pela
//superficie; controles fisicos pelo GameController. Absorve o que o
//repositorio Swift-2D-Games-Desktop fazia com AppKit.

import AppKit
import SGames2D
import SGames2DHost

final class AppDelegate: NSObject, NSApplicationDelegate
{
	private var window: NSWindow?

	func applicationDidFinishLaunching(_ notification: Notification)
	{
		let content = NSRect(x: 0, y: 0, width: 1280, height: 720)
		let window = NSWindow(contentRect: content, styleMask: [.titled, .closable, .miniaturizable, .resizable],
		                      backing: .buffered, defer: false)
		window.title = "Games2D"
		window.contentAspectRatio = NSSize(width: 16, height: 9)

		let container = SGGameContainerViewMac(frame: content)
		container.configure = { engine in registerScenes(engine) }
		window.contentView = container
		window.center()
		window.makeKeyAndOrderFront(nil)
		self.window = window

		NSApp.activate(ignoringOtherApps: true)
	}

	func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool
	{
		return true
	}
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
