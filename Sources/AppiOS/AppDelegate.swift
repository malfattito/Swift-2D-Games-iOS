//Ponto de entrada do app iOS. Sem storyboard/SceneDelegate: cria a janela e o
//view controller do jogo na mao, no espirito do main.swift do desktop (que subia
//a NSApplication por codigo).

import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate
{
	var window: UIWindow?

	func application(_ application: UIApplication,
	                 didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool
	{
		let win = UIWindow(frame: UIScreen.main.bounds)
		win.rootViewController = GameViewController()
		win.makeKeyAndVisible()
		window = win
		return true
	}
}
