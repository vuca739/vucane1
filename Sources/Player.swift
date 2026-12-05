import UIKit
import AVKit
import WebKit

func playStream(_ urlString: String, from vc: UIViewController, referer: String? = nil) {
    guard let url = URL(string: urlString) else { return }
    var opts: [String: Any]? = nil
    if let r = referer, let ru = URL(string: r), let scheme = ru.scheme, let host = ru.host {
        opts = ["AVURLAssetHTTPHeaderFieldsKey": ["Referer": r, "Origin": "\(scheme)://\(host)"]]
    }
    let asset = AVURLAsset(url: url, options: opts)
    let p = AVPlayerViewController()
    p.player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
    p.modalPresentationStyle = .fullScreen
    vc.present(p, animated: true) { p.player?.play() }
}

/// Phat danh sach tap: nut "Tap sau" trong player + tu dong chuyen tap khi het.
/// Tu dong chuyen tap chi hoat dong voi AVPlayer (m3u8). Trang embed (WebView) chi co nut "Tap sau".
final class EpisodePlayer: NSObject {
    static let shared = EpisodePlayer()

    private var episodes: [Episode] = []
    private var index = 0
    private weak var host: UIViewController?
    private weak var avc: AVPlayerViewController?
    private var nextBtn: UIButton?
    private var endObs: NSObjectProtocol?
    private var token = 0
    private var onPlay: ((Episode) -> Void)?

    private var hasNext: Bool { index + 1 < episodes.count }

    func start(_ eps: [Episode], index: Int, from host: UIViewController, onPlay: ((Episode) -> Void)? = nil) {
        self.onPlay = onPlay
        episodes = eps
        self.index = index
        self.host = host
        play()
    }

    @objc private func nextTapped() { next() }

    func next() {
        guard hasNext else { return }
        index += 1
        play()
    }

    private enum Result { case stream(String, String?), web(String), none }

    private func play() {
        token += 1
        let t = token
        let ep = episodes[index]
        onPlay?(ep)
        resolve(ep) { [weak self] r in
            guard let self = self, t == self.token else { return }
            switch r {
            case .stream(let u, let ref): self.playAV(u, referer: ref)
            case .web(let u): self.showWeb(u)
            case .none: self.showNoLink()
            }
        }
    }

    private func resolve(_ ep: Episode, _ done: @escaping (Result) -> Void) {
        if let m = ep.m3u8 { done(.stream(m, nil)); return }
        guard let e = ep.embed, let url = URL(string: e) else { done(.none); return }
        if let direct = EmbedResolver.m3u8InQuery(url) { done(.stream(direct, e)); return }
        let holder: UIView? = (avc?.presentingViewController != nil ? avc?.view : host?.view)
        let spin = UIActivityIndicatorView(style: .whiteLarge)
        spin.color = .gray
        if let h = holder { spin.center = CGPoint(x: h.bounds.midX, y: h.bounds.midY); h.addSubview(spin) }
        spin.startAnimating()
        EmbedResolver.resolve(url) { m3u8 in
            spin.removeFromSuperview()
            if let m = m3u8 { done(.stream(m, e)) } else { done(.web(e)) }
        }
    }

    private func playAV(_ urlString: String, referer: String?) {
        guard let url = URL(string: urlString), let host = host else { return }
        var opts: [String: Any]? = nil
        if let r = referer, let ru = URL(string: r), let scheme = ru.scheme, let h = ru.host {
            opts = ["AVURLAssetHTTPHeaderFieldsKey": ["Referer": r, "Origin": "\(scheme)://\(h)"]]
        }
        let item = AVPlayerItem(asset: AVURLAsset(url: url, options: opts))
        if let o = endObs { NotificationCenter.default.removeObserver(o) }
        endObs = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            self?.next()
        }
        if let a = avc, a.presentingViewController != nil {
            a.player?.replaceCurrentItem(with: item)
            a.player?.play()
        } else {
            let a = AVPlayerViewController()
            a.player = AVPlayer(playerItem: item)
            a.modalPresentationStyle = .fullScreen
            avc = a
            addNextButton(to: a)
            let start = { host.present(a, animated: true) { a.player?.play() } }
            if host.presentedViewController != nil { host.dismiss(animated: false, completion: start) } else { start() }
        }
        updateButton()
    }

    private func addNextButton(to a: AVPlayerViewController) {
        let b = UIButton(type: .system)
        b.setTitleColor(.white, for: .normal)
        b.titleLabel?.font = UIFont.boldSystemFont(ofSize: 15)
        b.backgroundColor = UIColor(white: 0, alpha: 0.6)
        b.layer.cornerRadius = 8
        b.contentEdgeInsets = UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
        b.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        b.translatesAutoresizingMaskIntoConstraints = false
        a.view.addSubview(b)
        NSLayoutConstraint.activate([
            b.trailingAnchor.constraint(equalTo: a.view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            b.bottomAnchor.constraint(equalTo: a.view.safeAreaLayoutGuide.bottomAnchor, constant: -90)
        ])
        nextBtn = b
    }

    private func updateButton() {
        guard let b = nextBtn else { return }
        if hasNext {
            b.setTitle("Tập sau: \(episodes[index + 1].name)  ▶", for: .normal)
            b.isHidden = false
        } else {
            b.isHidden = true
        }
    }

    private func showWeb(_ urlString: String) {
        guard let host = host else { return }
        let cb: (() -> Void)? = hasNext ? { [weak self] in self?.next() } : nil
        let open = {
            openWeb(urlString, from: host, onNext: cb, onStream: { [weak self] u in
                self?.playAV(u, referer: urlString)
            })
        }
        if host.presentedViewController != nil { host.dismiss(animated: false, completion: open) } else { open() }
    }

    private func showNoLink() {
        guard let host = host else { return }
        let ac = UIAlertController(title: "Không có link phát", message: nil, preferredStyle: .alert)
        ac.addAction(UIAlertAction(title: "OK", style: .default))
        (host.presentedViewController ?? host).present(ac, animated: true)
    }
}

enum EmbedResolver {
    /// ?url=https://.../x.m3u8 hoac ?src= ?link= ?file=
    static func m3u8InQuery(_ url: URL) -> String? {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        for i in items {
            if let v = i.value, v.contains(".m3u8"), v.hasPrefix("http") { return v }
        }
        return nil
    }

    static func resolve(_ url: URL, _ done: @escaping (String?) -> Void) {
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 12_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/12.1.2 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        req.setValue("https://phim.nguonc.com/", forHTTPHeaderField: "Referer")
        URLSession.shared.dataTask(with: req) { data, _, _ in
            var found: String? = nil
            if let d = data, let html = String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) {
                let t = html.replacingOccurrences(of: "\\/", with: "/")
                    .replacingOccurrences(of: "&amp;", with: "&")
                if let re = try? NSRegularExpression(pattern: "https?://[^\"'\\s<>\\\\]+?\\.m3u8[^\"'\\s<>\\\\]*", options: []),
                   let m = re.firstMatch(in: t, options: [], range: NSRange(location: 0, length: (t as NSString).length)) {
                    found = (t as NSString).substring(with: m.range)
                }
            }
            DispatchQueue.main.async { done(found) }
        }.resume()
    }
}

func openWeb(_ urlString: String, from vc: UIViewController, onNext: (() -> Void)? = nil, onStream: ((String) -> Void)? = nil) {
    guard let url = URL(string: urlString) else { return }
    let w = WebViewController(url: url)
    w.onNext = onNext
    w.onStream = onStream
    let n = UINavigationController(rootViewController: w)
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
      try { window.open = function(){ return null; }; } catch(e){}
      document.addEventListener('click', function(e){
        var a = e.target && e.target.closest ? e.target.closest('a[target=_blank]') : null;
        if (a) { e.preventDefault(); }
      }, true);

      // Tu dong bo qua quang cao video (pre-roll) cua player embed
      var adRe = /(Quảng cáo còn|Quang cao con|Advertisement|Ad\\s*[:\\d])/i;
      var skipRe = /^\\s*(bỏ qua|bo qua|skip|skip ad|skip ads|bỏ qua quảng cáo)\\s*$/i;
      function visible(el){ var r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0; }
      // Tu dong phat phim (toi da 20 giay dau sau khi mo trang), khong ep phat lai neu nguoi dung tam dung
      var apT0 = Date.now(), apDone = false, apClick = 0;
      var playSel = '.jw-icon-display,.vjs-big-play-button,.plyr__control--overlaid,.play-btn,.btn-play,.fp-play,.jw-display-icon-container,[aria-label="Play"],[aria-label="Phát"],[title="Play"]';
      function autoplay(inAd){
        if (apDone || inAd || Date.now() - apT0 > 20000) return;
        var vs = document.querySelectorAll('video'), playing = false;
        for (var k = 0; k < vs.length; k++) { if (!vs[k].paused && vs[k].currentTime > 0) playing = true; }
        if (playing) { apDone = true; return; }
        for (var k2 = 0; k2 < vs.length; k2++) {
          try { var pr = vs[k2].play(); if (pr && pr.catch) pr.catch(function(){}); } catch(e){}
        }
        if (vs.length && Date.now() - apClick > 2000) {
          var bs = document.querySelectorAll(playSel);
          for (var m = 0; m < bs.length; m++) { if (visible(bs[m])) { try { bs[m].click(); } catch(e){} apClick = Date.now(); break; } }
        }
      }

      // JW Player (trang embed streamc dung JW): dieu khien thang bang API, khong can bam nut do
      var jwSent = false, jwT = 0;
      function jwTick(inAd){
        try {
          if (!window.jwplayer) return;
          var jw = window.jwplayer();
          if (!jw || !jw.getState) return;
          if (!jwSent && jw.getPlaylist) {
            var pl = jw.getPlaylist(), it = pl && pl[0], f = null;
            if (it) { f = it.file || (it.sources && it.sources[0] && it.sources[0].file); }
            if (f && /\\.(m3u8|mp4)(\\?|$)/i.test(f)) {
              jwSent = true;
              // Gui link video that ve app de phat bang player iOS (khong quang cao)
              window.webkit.messageHandlers.stream.postMessage(new URL(f, location.href).href);
            }
          }
          var st = jw.getState();
          if (inAd && jw.skipAd) { try { jw.skipAd(); } catch(e){} }
          if (Date.now() - apT0 < 30000 && (st === 'idle' || st === 'paused') && Date.now() - jwT > 1500) {
            jwT = Date.now(); jw.play(true);
          }
        } catch(e){}
      }
      function tick(){
        var body = document.body; if (!body) return;
        var txt = body.innerText || '';
        var inAd = adRe.test(txt);
        autoplay(inAd);
        jwTick(inAd);
        var els = body.querySelectorAll('button,a,div,span');
        for (var i = 0; i < els.length; i++) {
          var el = els[i];
          if (el.children.length > 2) continue;
          var t = (el.innerText || el.textContent || '');
          if (t.length < 40 && (skipRe.test(t) || /Bỏ qua/i.test(t) && !/sau\\s*\\d/i.test(t)) && visible(el)) { try { el.click(); } catch(e){} }
        }
        var vs = document.querySelectorAll('video');
        for (var j = 0; j < vs.length; j++) {
          var v = vs[j];
          try {
            if (inAd) {
              if (!v.__adT) v.__adT = Date.now();
              if (Date.now() - v.__adT < 3000) {
                // toi da 3 giay: tat tieng, tua nhanh, nhay toi cuoi quang cao
                v.__sped = true; v.muted = true; v.playbackRate = 16;
                if (isFinite(v.duration) && v.duration > 0 && v.duration < 400) v.currentTime = v.duration;
              } else if (v.__sped) {
                v.__sped = false; v.playbackRate = 1; v.muted = false;
              }
            } else {
              v.__adT = 0;
              if (v.__sped) { v.__sped = false; v.playbackRate = 1; v.muted = false; }
            }
          } catch(e){}
        }
      }
      setInterval(tick, 300);

      // Nhat ky host dang tai (de biet domain quang cao ma them vao danh sach chan)
      try {
        var seen = {};
        function report(u){
          try { var h = new URL(u, location.href).hostname; if (h && !seen[h]) { seen[h] = 1;
            window.webkit.messageHandlers.hosts.postMessage(h); } } catch(e){}
        }
        if (window.PerformanceObserver) {
          new PerformanceObserver(function(l){ l.getEntries().forEach(function(e){ report(e.name); }); })
            .observe({entryTypes: ['resource']});
        }
        var of = window.fetch; if (of) window.fetch = function(a){ try{ report(a.url || a); }catch(e){} return of.apply(this, arguments); };
        var ox = XMLHttpRequest.prototype.open;
        XMLHttpRequest.prototype.open = function(m, u){ try{ report(u); }catch(e){} return ox.apply(this, arguments); };
      } catch(e){}
    })();
    """

    static func compile(_ done: @escaping (WKContentRuleList?) -> Void) {
        var rules: [[String: Any]] = domains.map { d -> [String: Any] in
            let esc = d.replacingOccurrences(of: ".", with: "\\.")
            return ["trigger": ["url-filter": esc],
                    "action": ["type": "block"]]
        }
        rules.append(["trigger": ["url-filter": ".*", "resource-type": ["popup"]],
                      "action": ["type": "block"]])
        guard let data = try? JSONSerialization.data(withJSONObject: rules),
              let json = String(data: data, encoding: .utf8) else { done(nil); return }
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "ads", encodedContentRuleList: json) { list, err in
            if let err = err { print("AdBlock compile error: \(err)") }
            DispatchQueue.main.async { done(list) }
        }
    }
}

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    private var hosts: [String] = []
    var onNext: (() -> Void)?
    var onStream: ((String) -> Void)?
    private var streamHandled = false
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
        ucc.add(self, name: "hosts")
        ucc.add(self, name: "stream")
        ucc.addUserScript(WKUserScript(source: AdBlock.js, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        if #available(iOS 10.0, *) { cfg.mediaTypesRequiringUserActionForPlayback = [] }
        cfg.userContentController = ucc
        web = WKWebView(frame: view.bounds, configuration: cfg)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.backgroundColor = .black
        web.isOpaque = false
        web.navigationDelegate = self
        web.uiDelegate = self
        view.addSubview(web)
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
        var right = [
            UIBarButtonItem(title: "Mở bằng Safari", style: .plain, target: self, action: #selector(openSafari)),
            UIBarButtonItem(title: "Hosts", style: .plain, target: self, action: #selector(showHosts))]
        if onNext != nil {
            right.insert(UIBarButtonItem(title: "Tập sau ▶", style: .plain, target: self, action: #selector(nextTapped)), at: 0)
        }
        navigationItem.rightBarButtonItems = right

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

    @objc private func close() {
        removeHandlers()
        dismiss(animated: true)
    }
    private func removeHandlers() {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "hosts")
        web.configuration.userContentController.removeScriptMessageHandler(forName: "stream")
    }
    @objc private func nextTapped() {
        removeHandlers()
        let cb = onNext
        dismiss(animated: false) { cb?() }
    }
    @objc private func showHosts() {
        let text = hosts.joined(separator: "\n")
        UIPasteboard.general.string = text
        let ac = UIAlertController(title: "Các host đã tải (đã copy)", message: text.isEmpty ? "(chưa có)" : text, preferredStyle: .alert)
        ac.addAction(UIAlertAction(title: "OK", style: .default))
        present(ac, animated: true)
    }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let s = m.body as? String else { return }
        if m.name == "stream" {
            if streamHandled { return }
            streamHandled = true
            removeHandlers()
            onStream?(s)
        } else if !hosts.contains(s) {
            hosts.append(s)
        }
    }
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
