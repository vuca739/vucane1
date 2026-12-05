import UIKit
import AVFoundation

@UIApplicationMain
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        try? AVAudioSession.sharedInstance().setCategory(.playback)

        let nb = UINavigationBar.appearance()
        nb.barStyle = .black
        nb.isTranslucent = false
        nb.barTintColor = UIColor.bg
        nb.tintColor = UIColor.accent
        nb.titleTextAttributes = [.foregroundColor: UIColor.white]
        let tb = UITabBar.appearance()
        tb.barStyle = .black
        tb.isTranslucent = false
        tb.barTintColor = UIColor.bg
        tb.tintColor = UIColor.accent

        let tabs = UITabBarController()
        tabs.viewControllers = [
            wrap(HomeViewController(style: .plain), "Trang chủ"),
            wrap(TVViewController(style: .plain), "Truyền hình"),
            wrap(FollowViewController(), "Theo dõi"),
            wrap(SettingsViewController(style: .grouped), "Cài đặt")
        ]
        window = UIWindow(frame: UIScreen.main.bounds)
        window?.backgroundColor = UIColor.bg
        window?.rootViewController = tabs
        window?.makeKeyAndVisible()
        return true
    }

    private func wrap(_ vc: UIViewController, _ title: String) -> UINavigationController {
        vc.title = title
        let n = UINavigationController(rootViewController: vc)
        n.tabBarItem = UITabBarItem(title: title, image: nil, tag: 0)
        n.tabBarItem.titlePositionAdjustment = UIOffset(horizontal: 0, vertical: -10)
        return n
    }
}
