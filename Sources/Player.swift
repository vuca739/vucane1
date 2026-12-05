import UIKit
import AVKit
import WebKit

func playStream(_ urlString: String, from vc: UIViewController) {
    guard let url = URL(string: urlString) else { return }
    let p = AVPlayerViewController()
    p.player = AVPlayer(url: url)
    p.modalPresentationStyle = .fullScreen
    vc.present(p, animated: true) { p.player?.play() }
}

func openWeb(_ urlString: String, from vc: UIViewController) {
    guard let url = URL(string: urlString) else { return }
    let n = UINavigationController(rootViewController: WebViewController(url: url))
    n.modalPresentationStyle = .fullScreen
    vc.present(n, animated: true)
}

final class WebViewController: UIViewController, WKNavigationDelegate {
    private let url: URL
    private var web: WKWebView!

    init(url: URL) {
        self.url = url
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        web = WKWebView(frame: view.bounds, configuration: cfg)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.backgroundColor = .black
        web.isOpaque = false
        web.navigationDelegate = self
        view.addSubview(web)
        // Nhung player vao trang cha giong cach nguon embed duoc thiet ke (co Referer cua trang phim)
        let html = "<!doctype html><html><head><meta name='viewport' content='width=device-width,initial-scale=1'></head>"
            + "<body style='margin:0;background:#000'><iframe src=\"\(url.absoluteString)\" "
            + "style='position:absolute;top:0;left:0;width:100%;height:100%;border:0' "
            + "allowfullscreen allow='autoplay; fullscreen; encrypted-media'></iframe></body></html>"
        web.loadHTMLString(html, baseURL: URL(string: "https://phim.nguonc.com/"))
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Mở bằng Safari", style: .plain, target: self, action: #selector(openSafari))
    }
    @objc private func close() { dismiss(animated: true) }
    @objc private func openSafari() { UIApplication.shared.open(url) }
}
