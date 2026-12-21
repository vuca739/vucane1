import UIKit
import ImageIO

// MARK: - Theme
extension UIColor {
    static let bg = UIColor(red: 0.06, green: 0.06, blue: 0.08, alpha: 1)
    static let card = UIColor(red: 0.13, green: 0.13, blue: 0.16, alpha: 1)
    static let accent = UIColor(red: 0.32, green: 0.80, blue: 0.64, alpha: 1)
}

enum Metrics {
    static var carouselW: CGFloat { UIDevice.current.userInterfaceIdiom == .pad ? 140 : 112 }
    static var rowHeight: CGFloat { 8 + 30 + 6 + carouselW * 1.5 + 40 + 8 }
}

extension Notification.Name {
    static let settingsUpdated = Notification.Name("settingsUpdated")
}

func formatTime(_ sec: Double) -> String {
    let s = max(0, Int(sec))
    let h = s / 3600, m = (s % 3600) / 60, r = s % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%d:%02d", m, r)
}

// MARK: - Settings
enum Settings {
    static let defaultAPI = "https://phim.nguonc.com/api"
    private static let d = UserDefaults.standard

    static var apiBase: String {
        get { d.string(forKey: "apiBase") ?? defaultAPI }
        set { d.set(newValue, forKey: "apiBase") }
    }
    static let defaultM3U = "https://raw.githubusercontent.com/khanh71/All-In-One-IPTV/main/http-iptv.m3u"
    static var m3uURL: String {
        get {
            let v = (d.string(forKey: "m3uURL") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return v.isEmpty ? defaultM3U : v
        }
        set { d.set(newValue, forKey: "m3uURL") }
    }
    // iOS 12 khong doc duoc WebP. Nguon hien tra PNG nen mac dinh tat; bat neu anh khong hien
    static var imageProxy: Bool {
        get { (d.object(forKey: "imgProxy") as? Bool) ?? false }
        set { d.set(newValue, forKey: "imgProxy") }
    }
    // Bo qua nhac mo dau (OST/Opening) cho luong AVPlayer.
    static var autoSkipOST: Bool {
        get { (d.object(forKey: "autoSkipOST") as? Bool) ?? false }
        set { d.set(newValue, forKey: "autoSkipOST") }
    }
    static var ostDuration: Double {
        get {
            let value = d.object(forKey: "ostDuration") as? Double ?? 90
            return min(300, max(15, value))
        }
        set { d.set(min(300, max(15, newValue)), forKey: "ostDuration") }
    }
}

// MARK: - JSON helpers
enum J {
    static func str(_ v: Any?) -> String? {
        if let s = v as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let n = v as? NSNumber { return n.stringValue }
        return nil
    }
    static func nonEmpty(_ s: String?) -> String? {
        guard let s = s, !s.isEmpty else { return nil }
        return s
    }
    static func int(_ v: Any?) -> Int? {
        if let n = v as? Int { return n }
        if let s = v as? String { return Int(s) }
        return nil
    }
    static func url(_ v: Any?) -> String? {
        guard let s = nonEmpty(str(v)) else { return nil }
        if s.hasPrefix("http") { return s }
        if s.hasPrefix("//") { return "https:" + s }
        var host = ""
        if let u = URL(string: Settings.apiBase), let sch = u.scheme, let h = u.host { host = sch + "://" + h }
        return host + (s.hasPrefix("/") ? s : "/" + s)
    }
    static func strip(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: "&nbsp;", with: " ")
             .replacingOccurrences(of: "&amp;", with: "&")
             .replacingOccurrences(of: "&quot;", with: "\"")
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    // category co the la dict long nhau: moi nhom co "list": [{id,name}]
    static func names(_ v: Any?) -> [String] {
        var out: [String] = []
        func walk(_ x: Any?) {
            if let d = x as? [String: Any] {
                if let list = d["list"] as? [[String: Any]] {
                    for i in list { if let n = str(i["name"]) { out.append(n) } }
                } else {
                    for (_, val) in d { walk(val) }
                }
            } else if let a = x as? [Any] {
                for i in a { walk(i) }
            }
        }
        walk(v)
        return out
    }
}

// MARK: - Models
struct Film {
    var slug: String
    var name: String
    var original: String = ""
    var thumb: String?
    var quality: String = ""
    var current: String = ""

    init(slug: String, name: String, thumb: String?) {
        self.slug = slug; self.name = name; self.thumb = thumb
    }

    init?(json: [String: Any]) {
        guard let s = J.nonEmpty(J.str(json["slug"])), let n = J.str(json["name"]) else { return nil }
        slug = s
        name = n
        original = J.str(json["original_name"]) ?? ""
        thumb = J.url(json["thumb_url"]) ?? J.url(json["poster_url"])
        quality = J.str(json["quality"]) ?? ""
        current = J.str(json["current_episode"]) ?? ""
    }

    var badge: String { current.isEmpty ? quality : current }
}

struct Episode { let name: String; let m3u8: String?; let embed: String? }
struct Server { let name: String; let episodes: [Episode] }
struct FilmDetail { let film: Film; let desc: String; let info: [String]; let servers: [Server] }
struct PageResult { let items: [Film]; let current: Int; let total: Int }

// MARK: - API
final class API {
    static let shared = API()
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        return URLSession(configuration: c)
    }()

    func get(_ path: String, _ done: @escaping ([String: Any]?, String?) -> Void) {
        var base = Settings.apiBase.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        let p = path.hasPrefix("/") ? path : "/" + path
        guard let url = URL(string: base + p) else { done(nil, "URL không hợp lệ"); return }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        session.dataTask(with: req) { data, resp, err in
            var result: [String: Any]?
            var msg: String?
            if let err = err {
                msg = err.localizedDescription
            } else if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
                msg = http.statusCode == 429 ? "Gọi API quá nhanh (429), đợi chút rồi thử lại" : "Lỗi HTTP \(http.statusCode)"
            } else if let data = data,
                      let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                if (obj["status"] as? String) == "error" {
                    msg = (obj["message"] as? String) ?? "API trả về lỗi"
                } else {
                    result = obj
                }
            } else {
                msg = "Dữ liệu không hợp lệ"
            }
            DispatchQueue.main.async { done(result, msg) }
        }.resume()
    }

    func films(_ path: String, _ done: @escaping (PageResult?, String?) -> Void) {
        get(path) { json, err in
            guard let json = json else { done(nil, err); return }
            let raw = json["items"] as? [[String: Any]] ?? []
            let items = raw.compactMap { Film(json: $0) }
            let pg = json["paginate"] as? [String: Any]
            done(PageResult(items: items,
                            current: J.int(pg?["current_page"]) ?? 1,
                            total: J.int(pg?["total_page"]) ?? 1), nil)
        }
    }

    func detail(_ slug: String, _ done: @escaping (FilmDetail?, String?) -> Void) {
        let enc = slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? slug
        get("film/\(enc)") { json, err in
            if let json = json, let d = API.parseDetail(json) { done(d, nil) }
            else { done(nil, err ?? "Không đọc được chi tiết phim") }
        }
    }

    static func parseDetail(_ json: [String: Any]) -> FilmDetail? {
        guard let m = json["movie"] as? [String: Any], let film = Film(json: m) else { return nil }
        var info: [String] = []
        func add(_ label: String, _ v: String?) {
            if let v = v, !v.isEmpty { info.append("\(label): \(v)") }
        }
        if !film.original.isEmpty { info.append(film.original) }
        add("Năm", J.str(m["year"]))
        add("Chất lượng", film.quality)
        add("Ngôn ngữ", J.str(m["language"]))
        add("Thời lượng", J.str(m["time"]))
        add("Tập", film.current)
        add("Thể loại", J.names(m["category"]).joined(separator: ", "))
        add("Đạo diễn", J.str(m["director"]))
        add("Diễn viên", J.str(m["casts"]))

        let rawServers = m["episodes"] as? [[String: Any]] ?? []
        let servers = rawServers.map { s -> Server in
            let rawItems = s["items"] as? [[String: Any]] ?? []
            let eps = rawItems.map { e in
                Episode(name: J.str(e["name"]) ?? "?",
                        m3u8: J.nonEmpty(J.str(e["m3u8"])),
                        embed: J.nonEmpty(J.str(e["embed"])))
            }
            return Server(name: J.str(s["server_name"]) ?? "Server", episodes: eps)
        }
        let desc = J.strip(J.str(m["description"]) ?? "")
        return FilmDetail(film: film, desc: desc, info: info, servers: servers)
    }
}

// MARK: - Library (yeu thich + lich su)
enum Library {
    private static func load(_ key: String) -> [[String: String]] {
        UserDefaults.standard.array(forKey: key) as? [[String: String]] ?? []
    }
    private static func save(_ list: [[String: String]], _ key: String) {
        UserDefaults.standard.set(list, forKey: key)
    }
    private static func dict(_ f: Film) -> [String: String] {
        ["slug": f.slug, "name": f.name, "thumb": f.thumb ?? ""]
    }
    static func films(_ key: String) -> [Film] {
        load(key).compactMap { d in
            guard let s = d["slug"], let n = d["name"] else { return nil }
            return Film(slug: s, name: n, thumb: J.nonEmpty(d["thumb"]))
        }
    }
    static func isFav(_ slug: String) -> Bool {
        load("fav").contains { $0["slug"] == slug }
    }
    static func toggleFav(_ f: Film) -> Bool {
        var list = load("fav")
        if let i = list.firstIndex(where: { $0["slug"] == f.slug }) {
            list.remove(at: i); save(list, "fav"); return false
        }
        list.insert(dict(f), at: 0)
        save(list, "fav")
        return true
    }
    // Tap da xem gan nhat cua tung phim: slug -> (server, ten tap, vi tri giay)
    static func setProgress(_ slug: String, server: Int, ep: String) {
        var d = UserDefaults.standard.dictionary(forKey: "prog") as? [String: [String: String]] ?? [:]
        let old = d[slug]
        let same = old?["ep"] == ep
        d[slug] = ["server": String(server), "ep": ep,
                   "pos": same ? (old?["pos"] ?? "0") : "0",
                   "dur": same ? (old?["dur"] ?? "0") : "0"]
        UserDefaults.standard.set(d, forKey: "prog")
    }
    static func setPosition(_ slug: String, ep: String, pos: Double, dur: Double) {
        var d = UserDefaults.standard.dictionary(forKey: "prog") as? [String: [String: String]] ?? [:]
        guard var e = d[slug], e["ep"] == ep, pos.isFinite, dur.isFinite else { return }
        e["pos"] = String(Int(pos))
        e["dur"] = String(Int(dur))
        d[slug] = e
        UserDefaults.standard.set(d, forKey: "prog")
    }
    /// Vi tri (giay) de xem tiep trong tap `ep`; 0 neu chua xem / gan het tap
    static func position(_ slug: String, ep: String) -> Double {
        let d = UserDefaults.standard.dictionary(forKey: "prog") as? [String: [String: String]] ?? [:]
        guard let e = d[slug], e["ep"] == ep, let p = Double(e["pos"] ?? "") else { return 0 }
        let du = Double(e["dur"] ?? "") ?? 0
        return (p > 10 && (du <= 0 || p < du - 30)) ? p : 0
    }
    static func progress(_ slug: String) -> (server: Int, ep: String, pos: Double)? {
        let d = UserDefaults.standard.dictionary(forKey: "prog") as? [String: [String: String]] ?? [:]
        guard let p = d[slug], let ep = p["ep"], !ep.isEmpty else { return nil }
        return (Int(p["server"] ?? "0") ?? 0, ep, position(slug, ep: ep))
    }
    static var hasData: Bool {
        let prog = UserDefaults.standard.dictionary(forKey: "prog") ?? [:]
        return !load("fav").isEmpty || !load("hist").isEmpty || !prog.isEmpty
    }
    static func isValidLog(_ data: Data) -> Bool {
        guard let parsed = try? JSONSerialization.jsonObject(with: data),
              let obj = parsed as? [String: Any],
              let appName = obj["app"] as? String else { return false }
        return appName == "PhimLegacy"
    }

    // MARK: Xuat / nhap du lieu ca nhan (yeu thich, lich su, tien trinh xem)
    static func exportData() -> Data? {
        let ud = UserDefaults.standard
        let prog: [String: [String: String]] = (ud.dictionary(forKey: "prog") as? [String: [String: String]]) ?? [:]
        let fav: [[String: String]] = load("fav")
        let hist: [[String: String]] = load("hist")
        let stamp: String = ISO8601DateFormatter().string(from: Date())
        var obj: [String: Any] = [:]
        obj["app"] = "PhimLegacy"
        obj["version"] = 1
        obj["exportedAt"] = stamp
        obj["fav"] = fav
        obj["hist"] = hist
        obj["prog"] = prog
        return try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted])
    }

    /// replace = true: thay toan bo; false: gop (giu du lieu hien co, them du lieu moi, tien trinh lay ban nhap vao)
    static func importData(_ data: Data, replace: Bool) -> (fav: Int, hist: Int, prog: Int)? {
        guard let parsed = try? JSONSerialization.jsonObject(with: data),
              let obj = parsed as? [String: Any],
              let appName = obj["app"] as? String, appName == "PhimLegacy" else { return nil }
        let inFav: [[String: String]] = (obj["fav"] as? [[String: String]]) ?? []
        let inHist: [[String: String]] = (obj["hist"] as? [[String: String]]) ?? []
        let inProg: [String: [String: String]] = (obj["prog"] as? [String: [String: String]]) ?? [:]
        func merged(_ old: [[String: String]], _ new: [[String: String]]) -> [[String: String]] {
            var out = old
            var seenNew = Set<String>()
            for i in old { if let s = i["slug"] { seenNew.insert(s) } }
            for i in new {
                if let s = i["slug"], !seenNew.contains(s) { out.append(i); seenNew.insert(s) }
            }
            return out
        }
        if replace {
            save(inFav, "fav")
            save(Array(inHist.prefix(60)), "hist")
            UserDefaults.standard.set(inProg, forKey: "prog")
        } else {
            save(merged(load("fav"), inFav), "fav")
            save(Array(merged(load("hist"), inHist).prefix(60)), "hist")
            var p = UserDefaults.standard.dictionary(forKey: "prog") as? [String: [String: String]] ?? [:]
            for (k, v) in inProg { p[k] = v }
            UserDefaults.standard.set(p, forKey: "prog")
        }
        return (inFav.count, inHist.count, inProg.count)
    }

    static func addHistory(_ f: Film) {
        var list = load("hist").filter { $0["slug"] != f.slug }
        list.insert(dict(f), at: 0)
        save(Array(list.prefix(60)), "hist")
    }
}

// MARK: - Image loader
final class ImageLoader {
    static let shared = ImageLoader()
    private let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 40 * 1024 * 1024   // toi da ~40MB anh da giai ma
        return c
    }()
    func clearCache() { cache.removeAllObjects() }

    /// Giai ma anh o kich thuoc nho (poster goc co the rat lon -> tran RAM tren iPad 2GB)
    private static func thumbnail(_ data: Data, maxPixel: Int = 420) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    private func resolved(_ s: String) -> String {
        guard Settings.imageProxy else { return s }
        var cs = CharacterSet.urlQueryAllowed
        cs.remove(charactersIn: "&+=#?")
        let enc = s.addingPercentEncoding(withAllowedCharacters: cs) ?? s
        return "https://wsrv.nl/?url=\(enc)&output=jpg&w=360"
    }

    func load(_ urlString: String?, into iv: UIImageView) {
        iv.image = nil
        guard let raw = urlString, !raw.isEmpty else { iv.accessibilityIdentifier = nil; return }
        let s = resolved(raw)
        iv.accessibilityIdentifier = s
        if let img = cache.object(forKey: s as NSString) { iv.image = img; return }
        guard let url = URL(string: s) else { return }
        URLSession.shared.dataTask(with: url) { [weak self, weak iv] data, _, _ in
            guard let data = data, let img = ImageLoader.thumbnail(data) ?? UIImage(data: data) else { return }
            self?.cache.setObject(img, forKey: s as NSString, cost: Int(img.size.width * img.size.height * 4))
            DispatchQueue.main.async {
                if iv?.accessibilityIdentifier == s { iv?.image = img }
            }
        }.resume()
    }
}
