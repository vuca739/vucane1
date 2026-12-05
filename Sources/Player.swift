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

/// Chan quang cao co ban cho trang embed: chan domain quang cao pho bien, popup, chuyen huong trang.
/// Neu van thay quang cao, them domain cua no vao `domains`.
enum AdBlock {
    static let domains = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com", "adservice.google.com",
        "popads.net", "popcash.net", "propellerads.com", "propellerclick.com", "exoclick.com",
        "exosrv.com", "realsrv.com", "juicyads.com", "trafficjunky.com", "adsterra.com",
        "highperformanceformat.com", "effectivegatecpm.com", "profitablecpmrate.com",
        "onclickads.net", "clickadu.com", "hilltopads.net", "adcash.com", "admaven.com",
        "a-ads.com", "adnxs.com", "taboola.com", "outbrain.com", "mgid.com", "revcontent.com",
        "adskeeper.com", "monetag.com", "tsyndicate.com", "bidgear.com", "acscdn.com"
    ]

    static let js = """
    (function(){
      window.open = function(){ return null; };
      document.addEventListener('click', function(e){
        var a = e.target && e.target.closest ? e.target.closest('a[target=_blank]') : null;
        if (a) { e.preventDefault(); }
      }, true);
    })();
    """

    static func compile(_ done: @escaping (WKContentRuleList?) -> Void) {
        var rules: [[String: Any]] = domains.map { d -> [String: Any] in
            let esc = d.replacingOccurrences(of: ".", with: "\\.")
            return ["trigger": ["url-filter": "^[a-z]+://([^/]*\\.)?" + esc],
                    "action": ["type": "block"]]
        }
        rules.append(["trigger": ["url-filter": ".*", "resource-type": ["popup"]],
                      "action": ["type": "block"]])
        guard let data = try? JSONSerialization.data(withJSONObject: rules),
              let json = String(data: data, encoding: .utf8) else { done(nil); return }
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "ads", encodedContentRuleList: json) { list, _ in
            DispatchQueue.main.async { done(list) }
        }
    }
}

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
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
        let ucc = WKUserContentController()
        ucc.addUserScript(WKUserScript(source: AdBlock.js, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.userContentController = ucc
        web = WKWebView(frame: view.bounds, configuration: cfg)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.backgroundColor = .black
        web.isOpaque = false
        web.navigationDelegate = self
        web.uiDelegate = self
        view.addSubview(web)
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Mở bằng Safari", style: .plain, target: self, action: #selector(openSafari))

        let html = "<!doctype html><html><head><meta name='viewport' content='width=device-width,initial-scale=1'></head>"
            + "<body style='margin:0;background:#000'><iframe src=\"\(url.absoluteString)\" "
            + "style='position:absolute;top:0;left:0;width:100%;height:100%;border:0' "
            + "allowfullscreen allow='autoplay; fullscreen; encrypted-media'></iframe></body></html>"
        AdBlock.compile { [weak self] list in
            guard let self = self else { return }
            if let list = list { self.web.configuration.userContentController.add(list) }
            self.web.loadHTMLString(html, baseURL: URL(string: "https://phim.nguonc.com/"))
        }
    }

    @objc private func close() { dismiss(animated: true) }
    @objc private func openSafari() { UIApplication.shared.open(url) }

    // Khong cho mo cua so/tab quang cao moi
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        return nil
    }

    // Chan quang cao tu chuyen huong ca trang sang web khac
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let target = navigationAction.targetFrame else { decisionHandler(.cancel); return }
        if target.isMainFrame {
            let host = navigationAction.request.url?.host ?? ""
            let scheme = navigationAction.request.url?.scheme ?? ""
            decisionHandler((scheme == "about" || host == "phim.nguonc.com") ? .allow : .cancel)
        } else {
            decisionHandler(.allow)
        }
    }
}
