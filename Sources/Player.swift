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

final class WebViewController: UIViewController {
    private let url: URL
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
        let web = WKWebView(frame: view.bounds, configuration: cfg)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(web)
        web.load(URLRequest(url: url))
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
    }
    @objc private func close() { dismiss(animated: true) }
}
