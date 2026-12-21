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
    private var skipOSTBtn: UIButton?
    private var skipOSTWasUsed = false
    private var endObs: NSObjectProtocol?
    private var token = 0
    private var onPlay: ((Episode) -> Void)?
    private var resumeFn: ((Episode) -> Double)?
    private var onPosition: ((Episode, Double, Double) -> Void)?
    private var pendingResume: Double = 0
    private var timeObs: Any?
    private weak var timeObsPlayer: AVPlayer?

    private var hasNext: Bool { index + 1 < episodes.count }

    func start(_ eps: [Episode], index: Int, from host: UIViewController,
               resume: ((Episode) -> Double)? = nil,
               onPlay: ((Episode) -> Void)? = nil,
               onPosition: ((Episode, Double, Double) -> Void)? = nil) {
        self.resumeFn = resume
        self.onPosition = onPosition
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
        pendingResume = resumeFn?(ep) ?? 0   // doc vi tri cu truoc khi onPlay ghi de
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
        let epNow = episodes[index]
        skipOSTWasUsed = Settings.autoSkipOST || pendingResume >= Settings.ostDuration
        let startAt = Settings.autoSkipOST ? max(pendingResume, Settings.ostDuration) : pendingResume
        if startAt > 0 {
            item.seek(to: CMTime(seconds: startAt, preferredTimescale: 600), completionHandler: nil)
        }
        if let a = avc, a.presentingViewController != nil {
            a.player?.replaceCurrentItem(with: item)
            a.player?.play()
            if let pl = a.player { observePosition(pl, epNow) }
        } else {
            let a = AVPlayerViewController()
            a.player = AVPlayer(playerItem: item)
            a.modalPresentationStyle = .fullScreen
            avc = a
            if let pl = a.player { observePosition(pl, epNow) }
            addNextButton(to: a)
            let start = { host.present(a, animated: true) { a.player?.play() } }
            if host.presentedViewController != nil { host.dismiss(animated: false, completion: start) } else { start() }
        }
        updateButton()
    }

    // Luu vi tri dang xem moi 5 giay
    private func observePosition(_ pl: AVPlayer, _ ep: Episode) {
        if let o = timeObs, let old = timeObsPlayer { old.removeTimeObserver(o) }
        timeObs = nil
        timeObsPlayer = pl
        timeObs = pl.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 600), queue: .main) { [weak self, weak pl] t in
            guard let self = self, let pl = pl else { return }
            let cur = t.seconds
            let dur = pl.currentItem?.duration.seconds ?? 0
            if cur > 1, dur.isFinite, dur > 0 { self.onPosition?(ep, cur, dur) }
            self.updateSkipOSTButton(currentTime: cur)
        }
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

        let skip = UIButton(type: .system)
        skip.setTitle("Bỏ qua OST  ⏭", for: .normal)
        skip.setTitleColor(.white, for: .normal)
        skip.titleLabel?.font = UIFont.boldSystemFont(ofSize: 15)
        skip.backgroundColor = UIColor(white: 0, alpha: 0.68)
        skip.layer.cornerRadius = 8
        skip.contentEdgeInsets = UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
        skip.addTarget(self, action: #selector(skipOSTTapped), for: .touchUpInside)
        skip.translatesAutoresizingMaskIntoConstraints = false
        a.view.addSubview(skip)
        NSLayoutConstraint.activate([
            skip.trailingAnchor.constraint(equalTo: a.view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            skip.bottomAnchor.constraint(equalTo: a.view.safeAreaLayoutGuide.bottomAnchor, constant: -145)
        ])
        skipOSTBtn = skip
        updateSkipOSTButton(currentTime: a.player?.currentTime().seconds ?? 0)
    }

    @objc private func skipOSTTapped() {
        guard let pl = avc?.player else { return }
        let target = Settings.ostDuration
        guard target.isFinite, target > pl.currentTime().seconds else { return }
        skipOSTWasUsed = true
        pl.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        skipOSTBtn?.isHidden = true
    }

    private func updateSkipOSTButton(currentTime: Double) {
        guard let button = skipOSTBtn else { return }
        button.isHidden = skipOSTWasUsed || !currentTime.isFinite || currentTime >= Settings.ostDuration || currentTime >= 300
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
        let ep = episodes[index]
        let r = pendingResume
        let posCb: (Double, Double) -> Void = { [weak self] cur, dur in self?.onPosition?(ep, cur, dur) }
        let open = { openWeb(urlString, from: host, onNext: cb, resume: r, onPosition: posCb) }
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

func openWeb(_ urlString: String, from vc: UIViewController, onNext: (() -> Void)? = nil,
             resume: Double = 0, onPosition: ((Double, Double) -> Void)? = nil) {
    guard let url = URL(string: urlString) else { return }
    let w = WebViewController(url: url)
    w.onNext = onNext
    w.resumeAt = resume
    w.onPosition = onPosition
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
        "adskeeper.com", "monetag.com", "tsyndicate.com", "bidgear.com", "acscdn.com",
        // Video quang cao pre-roll cua trang embed (nam tren GitHub raw); trang hien thong bao chan quang cao -> app tu an
        "raw.githubusercontent.com"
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
      var skipRe = /^\\s*(bỏ qua|bo qua|skip|skip ad|skip ads|bỏ qua quảng cáo|đóng thông báo|dong thong bao)\\s*$/i;
      function visible(el){ var r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0; }
      // Tu dong phat phim (toi da 20 giay dau sau khi mo trang), khong ep phat lai neu nguoi dung tam dung
      var apT0 = Date.now(), apDone = false, apClick = 0;
      var playSel = '.jw-icon-display,.vjs-big-play-button,.plyr__control--overlaid,.play-btn,.btn-play,.fp-play,.jw-display-icon-container,[aria-label="Play"],[aria-label="Phát"],[title="Play"]';
      // Phim chinh da tung phat -> ngung moi co che tu dong phat (de nguoi dung pause duoc)
      var mainStarted = false;
      function noAuto(){
        if (mainStarted) return true;
        var mv = mainVideo();
        if (mv && !mv.paused && mv.currentTime > 1) { mainStarted = true; return true; }
        return false;
      }
      var guardReset = false;
      function autoplay(inAd){
        if (apDone || inAd || noAuto() || Date.now() - apT0 > 20000) return;
        var vs = document.querySelectorAll('video'), playing = false;
        for (var k = 0; k < vs.length; k++) { if (!vs[k].paused && vs[k].currentTime > 0) playing = true; }
        if (playing) { apDone = true; return; }
        for (var k2 = 0; k2 < vs.length; k2++) {
          try { var pr = vs[k2].play(); if (pr && pr.catch) pr.catch(function(er){ window.__perr = String(er && er.name || er); }); } catch(e){ window.__perr = 'throw ' + e; }
        }
        if (vs.length && Date.now() - apClick > 2000) {
          var bs = document.querySelectorAll(playSel);
          for (var m = 0; m < bs.length; m++) { if (visible(bs[m])) { try { bs[m].click(); } catch(e){} apClick = Date.now(); break; } }
        }
      }

      // Nhan lenh phat tu app (qua postMessage, mang theo trang thai "nguoi dung thao tac") -> goi play()
      var playedSent = false;
      function gesturePlay(){
        try {
          if (noAuto()) {
            if (!playedSent) { playedSent = true; window.webkit.messageHandlers.played.postMessage('played'); }
            return;
          }
          var v = document.querySelector('video');
          if (v && !v.paused && isFinite(v.duration) && v.duration > 240) {
            if (!playedSent) { playedSent = true; window.webkit.messageHandlers.played.postMessage('played'); }
            return;
          }
          var j = window.jwplayer && window.jwplayer();
          var st = (j && j.getState) ? j.getState() : '';
          if (j && (st === 'paused' || st === 'idle')) { j.play(true); }
          if (v && v.paused) { var pr = v.play(); if (pr && pr.catch) pr.catch(function(e){ window.__perr = 'gp:' + (e && e.name); }); }
        } catch(e){}
      }
      function skipOpening(){
        try {
          var v = mainVideo(), target = Number(window.__ostDuration || 90);
          if (!isFinite(target) || target < 15 || target > 300) target = 90;
          if (v && isFinite(v.duration) && v.duration > 240 && v.currentTime < target && target < v.duration - 5) {
            v.currentTime = target; try { v.play(); } catch(e){} return true;
          }
          var jw = window.jwplayer && window.jwplayer();
          if (jw && jw.getDuration && jw.getPosition && jw.seek) {
            var dur = jw.getDuration(), cur = jw.getPosition();
            if (isFinite(dur) && dur > 240 && cur < target && target < dur - 5) { jw.seek(target); return true; }
          }
        } catch(e){}
        return false;
      }
      function skipEnding(){
        try {
          var v = mainVideo();
          if (v && isFinite(v.duration) && v.duration > 240) { v.currentTime = Math.max(0, v.duration - 0.8); try { v.play(); } catch(e){} return true; }
          var jw = window.jwplayer && window.jwplayer();
          if (jw && jw.getDuration && jw.seek) { var d = jw.getDuration(); if (isFinite(d) && d > 240) { jw.seek(Math.max(0, d - 0.8)); return true; } }
        } catch(e){}
        return false;
      }
      var ostAutoDone = false;
      window.addEventListener('message', function(e){
        if (e.data === '__plplay') gesturePlay();
        if (e.data === '__plskip') skipOpening();
        if (e.data === '__plskipending') skipEnding();
      });

      // Bang "khong tai duoc quang cao": an ngay khi vua xuat hien (truoc khi ve len man hinh) de khong bi nhay
      function hideGuard(){
        var g = document.getElementById('stream-guard-message');
        if (!g) return false;
        var box = g, n = 0;
        while (box.parentElement && n < 8) {
          var cs = window.getComputedStyle(box.parentElement);
          box = box.parentElement; n++;
          var r = box.getBoundingClientRect();
          if ((cs.position === 'fixed' || cs.position === 'absolute') && r.width >= window.innerWidth * 0.8 && r.height >= window.innerHeight * 0.8) break;
        }
        if (box !== document.body && box !== document.documentElement) box.style.setProperty('display', 'none', 'important');
        return true;
      }
      try {
        var st0 = document.createElement('style');
        st0.textContent = '#stream-guard-message{display:none!important}*:has(>#stream-guard-message){display:none!important}';
        (document.head || document.documentElement).appendChild(st0);
        new MutationObserver(function(){ if (hideGuard() && !guardReset) { guardReset = true; apT0 = Date.now(); } })
          .observe(document.documentElement, {childList: true, subtree: true});
      } catch(e){}

      // JW Player: dieu khien bang API cua no (phat, bo qua quang cao, bao het tap)
      var jwT = 0, jwReg = false;
      function postMsg(name, v){ try { window.webkit.messageHandlers[name].postMessage(v); } catch(e){} }
      var endSent = false;
      function sendEnded(){ if (!endSent) { endSent = true; postMsg('ended', 'ended'); } }
      function jwTick(inAd){
        try {
          if (!window.jwplayer) return;
          var jw = window.jwplayer();
          if (!jw || !jw.getState) return;
          if (!jwReg && jw.on) { jwReg = true; jw.on('complete', function(){ sendEnded(); }); try { jw.on('playAttemptFailed', function(e){ window.__perr = 'jwfail:' + (e && (e.reason || e.error && e.error.message) || ''); }); jw.on('error', function(e){ window.__perr = 'jwerr:' + (e && e.message || ''); }); } catch(e2){} }
          var st = jw.getState();
          if (inAd && jw.skipAd) { try { jw.skipAd(); } catch(e){} }
          if (!noAuto() && Date.now() - apT0 < 30000 && (st === 'idle' || st === 'paused') && Date.now() - jwT > 1500) {
            jwT = Date.now(); jw.play(true);
          }
        } catch(e){}
      }

      // Het tap: video dai (>4 phut) ket thuc -> bao app mo tap ke tiep
      document.addEventListener('ended', function(e){
        var v = e.target;
        if (v && v.tagName === 'VIDEO' && isFinite(v.duration) && v.duration > 240) sendEnded();
      }, true);
      // Xem tiep: tua toi vi tri da luu (1 lan); bao vi tri hien tai ve app moi 5 giay
      var resumed = false, lastPos = 0;
      function mainVideo(){
        var vs = document.querySelectorAll('video');
        for (var q = 0; q < vs.length; q++) { if (isFinite(vs[q].duration) && vs[q].duration > 240) return vs[q]; }
        return null;
      }
      function resumeAndReport(){
        var v = mainVideo();
        if (!v) return;
        if (!resumed && window.__resumeAt > 10 && v.readyState >= 1) {
          resumed = true;
          if (window.__resumeAt < v.duration - 30) {
            try { var jw = window.jwplayer && window.jwplayer(); if (jw && jw.seek) jw.seek(window.__resumeAt); else v.currentTime = window.__resumeAt; } catch(e){}
          }
          return;
        }
        if (resumed || !(window.__resumeAt > 10)) {
          var now = Date.now();
          if (v.currentTime > 0 && now - lastPos > 1000) { lastPos = now; postMsg('pos', Math.floor(v.currentTime) + ',' + Math.floor(v.duration)); }
        }
      }
      function endPoll(){
        var vs = document.querySelectorAll('video');
        for (var q = 0; q < vs.length; q++) {
          var v = vs[q];
          if (isFinite(v.duration) && v.duration > 240 && v.currentTime > 0 && v.duration - v.currentTime < 1.2) sendEnded();
        }
      }

      // Chan doan: gui thong tin trang/khung ve app (xem trong nut Hosts)
      function dbg(tag){
        try {
          var info = {f: location.href.slice(0, 90), w: window.innerWidth, h: window.innerHeight,
                      jw: typeof window.jwplayer, v: document.querySelectorAll('video').length,
                      fr: document.querySelectorAll('iframe').length};
          try { var j = window.jwplayer(); info.st = j.getState ? j.getState() : 'noapi'; info.perr = window.__perr || ''; } catch(e){ info.st = 'err'; }
          var el = document.elementFromPoint(window.innerWidth / 2, window.innerHeight / 2);
          if (el) { var cn = (el.className && el.className.baseVal !== undefined) ? el.className.baseVal : el.className;
                    info.el = el.tagName + '#' + el.id + '.' + cn + ' ' + (el.outerHTML || '').slice(0, 140); }
          var v0 = document.querySelector('video');
          if (v0) info.vid = {p: v0.paused, t: v0.currentTime, d: v0.duration, rs: v0.readyState,
                              src: (v0.currentSrc || '').slice(0, 70), err: v0.error ? v0.error.code : 0};
          postMsg('hosts', '[dbg ' + tag + '] ' + JSON.stringify(info));
        } catch(e){ postMsg('hosts', '[dbg err] ' + e); }
      }
      setTimeout(function(){ dbg('4s'); }, 4000);
      setTimeout(function(){ dbg('12s'); }, 12000);

      function tick(){
        var body = document.body; if (!body) return;
        var txt = body.innerText || '';
        var inAd = adRe.test(txt);
        // Bang thong bao "Chua tai duoc quang cao" cua trang: an di (va bam "Dong thong bao") roi phat tiep
        var g = document.getElementById('stream-guard-message');
        if (g) {
          var box = g, n = 0;
          while (box.parentElement && n < 8) {
            var cs = window.getComputedStyle(box.parentElement);
            box = box.parentElement; n++;
            var r = box.getBoundingClientRect();
            if ((cs.position === 'fixed' || cs.position === 'absolute') && r.width >= window.innerWidth * 0.8 && r.height >= window.innerHeight * 0.8) break;
          }
          if (box !== document.body && box !== document.documentElement) box.style.setProperty('display', 'none', 'important');
          if (!guardReset) { guardReset = true; apT0 = Date.now(); }
        }
        autoplay(inAd);
        jwTick(inAd);
        endPoll();
        resumeAndReport();
        if (window.__ostAutoSkip && !ostAutoDone) {
          var ov = mainVideo(), od = Number(window.__ostDuration || 90);
          if (ov && isFinite(ov.duration) && ov.duration > 240 && ov.currentTime > 0.5) {
            if (ov.currentTime < od && od < ov.duration - 5) { try { ov.currentTime = od; ostAutoDone = true; } catch(e){} }
            else if (ov.currentTime >= od) ostAutoDone = true;
          }
          try {
            var oj = window.jwplayer && window.jwplayer();
            if (!ostAutoDone && oj && oj.getDuration && oj.getPosition && oj.seek) {
              var jd = oj.getDuration(), jp = oj.getPosition();
              if (isFinite(jd) && jd > 240 && jp > 0.5) {
                if (jp < od && od < jd - 5) { oj.seek(od); ostAutoDone = true; }
                else if (jp >= od) ostAutoDone = true;
              }
            }
          } catch(e){}
        }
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
    private var endedHandled = false
    var resumeAt: Double = 0
    var onPosition: ((Double, Double) -> Void)?
    private var apTimer: Timer?
    private var apTicks = 0
    private var gpLast = ""
    private let url: URL
    private var web: WKWebView!
    private var skipOSTButton: UIButton?
    private var playbackTime: Double = 0
    private var playbackDuration: Double = 0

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
        ucc.add(self, name: "ended")
        ucc.add(self, name: "played")
        ucc.add(self, name: "pos")
        ucc.addUserScript(WKUserScript(source: "window.__resumeAt = \(resumeAt);", injectionTime: .atDocumentStart, forMainFrameOnly: false))
        ucc.addUserScript(WKUserScript(source: "window.__ostAutoSkip = \(Settings.autoSkipOST ? "true" : "false"); window.__ostDuration = \(Int(Settings.ostDuration));", injectionTime: .atDocumentStart, forMainFrameOnly: false))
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
        let skip = UIButton(type: .system)
        skip.setTitle("Bỏ qua OST  ⏭", for: .normal)
        skip.setTitleColor(.white, for: .normal)
        skip.titleLabel?.font = .boldSystemFont(ofSize: 15)
        skip.backgroundColor = UIColor(white: 0, alpha: 0.72)
        skip.layer.cornerRadius = 9
        skip.contentEdgeInsets = UIEdgeInsets(top: 9, left: 14, bottom: 9, right: 14)
        skip.addTarget(self, action: #selector(skipOSTTapped), for: .touchUpInside)
        skip.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(skip)
        NSLayoutConstraint.activate([
            skip.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -14),
            skip.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -22)
        ])
        skipOSTButton = skip
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
        var right = [UIBarButtonItem(title: "Hosts", style: .plain, target: self, action: #selector(showHosts))]
        if onNext != nil {
            right.insert(UIBarButtonItem(title: "Tập sau ▶", style: .plain, target: self, action: #selector(nextTapped)), at: 0)
        }
        navigationItem.rightBarButtonItems = right

        apTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] t in if let s = self { s.autoPlayTick() } else { t.invalidate() } }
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
    // evaluateJavaScript cua iOS duoc tinh la "thao tac nguoi dung"; ta gui lenh phat sang iframe bang postMessage
    // (WebKit chuyen tiep trang thai thao tac nguoi dung qua postMessage), script ben trong iframe se goi play().
    private static let relayJS = "(function(){var f=document.querySelectorAll('iframe');for(var i=0;i<f.length;i++){try{f[i].contentWindow.postMessage('__plplay','*');}catch(e){}}return f.length;})();"
    private static let skipRelayJS = "(function(){var f=document.querySelectorAll('iframe');for(var i=0;i<f.length;i++){try{f[i].contentWindow.postMessage('__plskip','*');}catch(e){}}return f.length;})();"
    private static let skipEndingRelayJS = "(function(){var f=document.querySelectorAll('iframe');for(var i=0;i<f.length;i++){try{f[i].contentWindow.postMessage('__plskipending','*');}catch(e){}}return f.length;})();"

    @objc private func skipOSTTapped() {
        if playbackDuration > 240 && playbackTime >= playbackDuration - 120 {
            web.evaluateJavaScript(WebViewController.skipEndingRelayJS, completionHandler: nil)
        } else {
            web.evaluateJavaScript(WebViewController.skipRelayJS, completionHandler: nil)
        }
    }

    private func updateSkipButtonVisibility() {
        guard let button = skipOSTButton else { return }
        guard playbackDuration > 240, playbackTime.isFinite, playbackDuration.isFinite else {
            button.isHidden = false
            button.setTitle("Bỏ qua OST  ⏭", for: .normal)
            return
        }
        if playbackTime < 10 {
            button.isHidden = false
            button.setTitle("Bỏ qua OST  ⏭", for: .normal)
        } else if playbackTime >= playbackDuration - 120 {
            button.isHidden = false
            button.setTitle("Bỏ qua Ending  ⏭", for: .normal)
        } else {
            button.isHidden = true
        }
    }

    private func autoPlayTick() {
        apTicks += 1
        if apTicks > 60 { apTimer?.invalidate(); apTimer = nil; return }
        web.evaluateJavaScript(WebViewController.relayJS) { [weak self] v, _ in self?.gpLast = "iframes=\(v ?? "nil")" }
    }

    private func removeHandlers() {
        apTimer?.invalidate(); apTimer = nil
        web.configuration.userContentController.removeScriptMessageHandler(forName: "hosts")
        web.configuration.userContentController.removeScriptMessageHandler(forName: "ended")
        web.configuration.userContentController.removeScriptMessageHandler(forName: "played")
        web.configuration.userContentController.removeScriptMessageHandler(forName: "pos")
    }
    @objc private func nextTapped() {
        removeHandlers()
        let cb = onNext
        dismiss(animated: false) { cb?() }
    }
    @objc private func showHosts() {
        let text = hosts.joined(separator: "\n") + "\n[gp] " + gpLast
        UIPasteboard.general.string = text
        let ac = UIAlertController(title: "Các host đã tải (đã copy)", message: text.isEmpty ? "(chưa có)" : text, preferredStyle: .alert)
        ac.addAction(UIAlertAction(title: "OK", style: .default))
        present(ac, animated: true)
    }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let s = m.body as? String else { return }
        if m.name == "pos" {
            let parts = s.split(separator: ",")
            if parts.count == 2, let cur = Double(parts[0]), let dur = Double(parts[1]) {
                playbackTime = cur
                playbackDuration = dur
                onPosition?(cur, dur)
                updateSkipButtonVisibility()
            }
        } else if m.name == "played" {
            apTimer?.invalidate(); apTimer = nil
        } else if m.name == "ended" {
            // Het tap: tu mo tap ke tiep (neu con)
            if endedHandled || onNext == nil { return }
            endedHandled = true
            DispatchQueue.main.async { [weak self] in self?.nextTapped() }
        } else if !hosts.contains(s) {
            hosts.append(s)
        }
    }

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
