import UIKit
import AVFoundation

@UIApplicationMain
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        let restoredFrom = Backup.restoreIfEmpty()   // cai lai app: tu nap lai tu ban sao luu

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
        // iOS co the tat app khi o nen (thieu RAM): mo lai dung phim dang xem va phat tiep
        if restoredFrom == nil, let slug = UserDefaults.standard.string(forKey: DetailViewController.watchingKey) {
            DispatchQueue.main.async {
                guard let nav = tabs.viewControllers?.first as? UINavigationController else { return }
                let vc = DetailViewController(slug: slug)
                vc.autoResume = true
                nav.pushViewController(vc, animated: false)
            }
        }
        if let src = restoredFrom {
            DispatchQueue.main.async {
                let ac = UIAlertController(title: "Đã khôi phục dữ liệu",
                                           message: "Lịch sử, yêu thích và tiến trình xem đã được nạp lại từ \(src).",
                                           preferredStyle: .alert)
                ac.addAction(UIAlertAction(title: "OK", style: .default))
                tabs.present(ac, animated: true)
            }
        }
        return true
    }

    // Moi khi roi app (ve man hinh chinh, go app, thoat): ghi ban sao luu
    func applicationDidEnterBackground(_ application: UIApplication) {
        var bg = UIBackgroundTaskIdentifier.invalid
        bg = application.beginBackgroundTask { application.endBackgroundTask(bg); bg = .invalid }
        Backup.stopAutoSave()
        Backup.saveAll(external: false) { application.endBackgroundTask(bg); bg = .invalid }
    }
    func applicationDidBecomeActive(_ application: UIApplication) {
        Backup.startAutoSave()
        Backup.saveAll()   // dang o foreground nen ghi ca thu muc ngoai an toan
    }
    func applicationWillTerminate(_ application: UIApplication) {
        UserDefaults.standard.removeObject(forKey: DetailViewController.watchingKey)   // nguoi dung chu dong thoat
        Backup.saveAll(external: false)
    }

    private func wrap(_ vc: UIViewController, _ title: String) -> UINavigationController {
        vc.title = title
        let n = UINavigationController(rootViewController: vc)
        n.tabBarItem = UITabBarItem(title: title, image: nil, tag: 0)
        n.tabBarItem.titlePositionAdjustment = UIOffset(horizontal: 0, vertical: -10)
        return n
    }
}
