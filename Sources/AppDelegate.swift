import UIKit

enum Theme {
    static let bg = UIColor(red: 0.04, green: 0.04, blue: 0.06, alpha: 1)
    static let card = UIColor(white: 0.10, alpha: 1)
    static let accent = UIColor(red: 1.0, green: 0.62, blue: 0.10, alpha: 1)
    static let separator = UIColor(white: 0.20, alpha: 1)
    static let dim = UIColor(white: 0.65, alpha: 1)
}

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let nav = UINavigationController(rootViewController: ListViewController())
        let bar = nav.navigationBar
        bar.barStyle = .black
        bar.isTranslucent = false
        bar.barTintColor = Theme.bg
        bar.tintColor = Theme.accent
        bar.titleTextAttributes = [.foregroundColor: UIColor.white]

        let w = UIWindow(frame: UIScreen.main.bounds)
        w.backgroundColor = Theme.bg
        w.rootViewController = nav
        w.makeKeyAndVisible()
        window = w
        return true
    }
}
