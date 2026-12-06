import UIKit

struct FilterOption { let name: String; let slug: String }

struct FilterSelection {
    var keyword = ""
    var format: FilterOption?
    var genre: FilterOption?
    var country: FilterOption?
    var year: FilterOption?
    var language: FilterOption?

    var isEmpty: Bool {
        keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && format == nil && genre == nil && country == nil && year == nil && language == nil
    }
    var summary: String {
        var parts: [String] = []
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        if !kw.isEmpty { parts.append("“" + kw + "”") }
        for o in [format, genre, country, year, language] { if let o = o { parts.append(o.name) } }
        return parts.joined(separator: " · ")
    }
}

enum FilterData {
    // slug = ma (id) cua trang phim.nguonc.com/danh-sach-phim (cats[1]=dinh dang, cats[6]=the loai, cats[25]=nam, cats[47]=quoc gia)
    private static func opts(_ a: [(String, String)]) -> [FilterOption] { a.map { FilterOption(name: $0.0, slug: $0.1) } }
    static let formats = opts([("Phim bộ", "3"), ("Phim lẻ", "4"), ("TV shows", "5")])
    static let genres = opts([("Hành động", "7"), ("Phiêu lưu", "8"), ("Hoạt hình", "9"), ("Hài", "10"), ("Hình sự", "11"),
        ("Tài liệu", "12"), ("Chính kịch", "13"), ("Gia đình", "14"), ("Giả tưởng", "15"), ("Lịch sử", "16"), ("Kinh dị", "17"),
        ("Âm nhạc", "18"), ("Bí ẩn", "19"), ("Lãng mạn", "20"), ("Khoa học viễn tưởng", "21"), ("Gây cấn", "22"),
        ("Chiến tranh", "23"), ("Miền Tây", "24"), ("Cổ Trang", "142"), ("Tâm Lý", "143"), ("Phim 18+", "144"), ("Tình Cảm", "155")])
    static let countries = opts([("Việt Nam", "52"), ("Hàn Quốc", "72"), ("Trung Quốc", "50"), ("Nhật Bản", "73"), ("Mỹ", "48"),
        ("Thái Lan", "74"), ("Anh", "49"), ("Hồng Kông", "71"), ("Đài Loan", "75"), ("Ấn Độ", "96"), ("Pháp", "69"), ("Đức", "66"),
        ("Phi-líp-pin", "95"), ("Nga", "76"), ("Tây Ban Nha", "68"), ("Ca-na-đa", "60"), ("Úc", "55"), ("In-đô-nê-xi-a", "51"),
        ("Quốc gia khác", "78")])
    static let years = opts([("2026", "166"), ("2025", "164"), ("2024", "79"), ("2023", "46"), ("2022", "45"), ("2021", "44"),
        ("2020", "43"), ("2019", "42"), ("2018", "41"), ("2017", "40"), ("2016", "39"), ("2015", "38"), ("2014", "37"),
        ("2013", "36"), ("2012", "35"), ("2011", "34"), ("2010", "33"), ("2009", "32"), ("2008", "31"), ("2007", "30"),
        ("2006", "29"), ("2005", "28"), ("2004", "27"), ("2003", "26")])
    static let languages = opts([("Vietsub", "vietsub"), ("Thuyết minh", "thuyet-minh"), ("Lồng tiếng", "long-tieng")])
}

/// Man hinh chon nhieu dieu kien loc cung luc (tu khoa + dinh dang + the loai + quoc gia + nam + ngon ngu)
final class FilterViewController: UITableViewController, UITextFieldDelegate {
    static var last = FilterSelection()

    private var selection: FilterSelection
    var onApply: ((FilterSelection) -> Void)?

    private let attrs: [(title: String, options: [FilterOption], key: WritableKeyPath<FilterSelection, FilterOption?>)] = [
        ("Định dạng", FilterData.formats, \FilterSelection.format),
        ("Thể loại", FilterData.genres, \FilterSelection.genre),
        ("Quốc gia", FilterData.countries, \FilterSelection.country),
        ("Năm phát hành", FilterData.years, \FilterSelection.year),
        ("Ngôn ngữ", FilterData.languages, \FilterSelection.language)
    ]

    init(selection: FilterSelection) {
        self.selection = selection
        super.init(style: .grouped)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Lọc phim"
        tableView.backgroundColor = .bg
        tableView.separatorColor = UIColor(white: 1, alpha: 0.1)
        tableView.keyboardDismissMode = .onDrag
        navigationItem.leftBarButtonItems = [
            UIBarButtonItem(title: "Đóng", style: .plain, target: self, action: #selector(close)),
            UIBarButtonItem(title: "Xóa lọc", style: .plain, target: self, action: #selector(reset))]
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Tìm", style: .done, target: self, action: #selector(apply))
    }

    @objc private func close() { dismiss(animated: true) }

    @objc private func reset() {
        selection = FilterSelection()
        tableView.reloadData()
    }

    @objc private func apply() {
        view.endEditing(true)
        if selection.isEmpty {
            let ac = UIAlertController(title: "Chưa chọn điều kiện", message: "Hãy nhập từ khóa hoặc chọn ít nhất một thuộc tính.", preferredStyle: .alert)
            ac.addAction(UIAlertAction(title: "OK", style: .default))
            present(ac, animated: true)
            return
        }
        let sel = selection
        dismiss(animated: true) { self.onApply?(sel) }
    }

    override func numberOfSections(in tv: UITableView) -> Int { 2 }
    override func tableView(_ tv: UITableView, numberOfRowsInSection s: Int) -> Int { s == 0 ? 1 : attrs.count }
    override func tableView(_ tv: UITableView, titleForHeaderInSection s: Int) -> String? { s == 0 ? "Từ khóa" : "Thuộc tính (kết hợp được nhiều mục)" }
    override func tableView(_ tv: UITableView, titleForFooterInSection s: Int) -> String? {
        s == 1 ? "Lọc nhiều thuộc tính cần kiểm tra chi tiết từng phim nên kết quả hiện dần khi cuộn, có thể hơi chậm. Chọn càng nhiều điều kiện càng chậm." : nil
    }
    override func tableView(_ tv: UITableView, willDisplayHeaderView view: UIView, forSection s: Int) {
        (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = .lightGray
    }
    override func tableView(_ tv: UITableView, willDisplayFooterView view: UIView, forSection s: Int) {
        (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = .gray
    }

    override func tableView(_ tv: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        if ip.section == 0 {
            let c = UITableViewCell(style: .default, reuseIdentifier: nil)
            c.backgroundColor = .card
            c.selectionStyle = .none
            let tf = UITextField()
            tf.textColor = .white
            tf.attributedPlaceholder = NSAttributedString(string: "Tên phim (tuỳ chọn)", attributes: [NSAttributedString.Key.foregroundColor: UIColor.gray])
            tf.text = selection.keyword
            tf.returnKeyType = .done
            tf.clearButtonMode = .whileEditing
            tf.autocorrectionType = .no
            tf.delegate = self
            tf.addTarget(self, action: #selector(keywordChanged(_:)), for: .editingChanged)
            tf.translatesAutoresizingMaskIntoConstraints = false
            c.contentView.addSubview(tf)
            NSLayoutConstraint.activate([
                tf.leadingAnchor.constraint(equalTo: c.contentView.leadingAnchor, constant: 16),
                tf.trailingAnchor.constraint(equalTo: c.contentView.trailingAnchor, constant: -16),
                tf.topAnchor.constraint(equalTo: c.contentView.topAnchor, constant: 12),
                tf.bottomAnchor.constraint(equalTo: c.contentView.bottomAnchor, constant: -12)
            ])
            return c
        }
        let a = attrs[ip.row]
        let c = UITableViewCell(style: .value1, reuseIdentifier: nil)
        c.backgroundColor = .card
        c.textLabel?.text = a.title
        c.textLabel?.textColor = .white
        let cur = selection[keyPath: a.key]
        c.detailTextLabel?.text = cur?.name ?? "Tất cả"
        c.detailTextLabel?.textColor = (cur == nil) ? UIColor.gray : UIColor.accent
        c.accessoryType = .disclosureIndicator
        return c
    }

    @objc private func keywordChanged(_ tf: UITextField) { selection.keyword = tf.text ?? "" }
    func textFieldShouldReturn(_ tf: UITextField) -> Bool { tf.resignFirstResponder(); return true }

    override func tableView(_ tv: UITableView, didSelectRowAt ip: IndexPath) {
        tv.deselectRow(at: ip, animated: true)
        guard ip.section == 1 else { return }
        view.endEditing(true)
        let a = attrs[ip.row]
        let ac = UIAlertController(title: a.title, message: nil, preferredStyle: .actionSheet)
        ac.addAction(UIAlertAction(title: "Tất cả", style: .default) { [weak self] _ in
            self?.selection[keyPath: a.key] = nil
            self?.tableView.reloadRows(at: [ip], with: .none)
        })
        for o in a.options {
            ac.addAction(UIAlertAction(title: o.name, style: .default) { [weak self] _ in
                self?.selection[keyPath: a.key] = o
                self?.tableView.reloadRows(at: [ip], with: .none)
            })
        }
        ac.addAction(UIAlertAction(title: "Huỷ", style: .cancel))
        if let pop = ac.popoverPresentationController, let cell = tv.cellForRow(at: ip) {
            pop.sourceView = cell
            pop.sourceRect = cell.bounds
        }
        present(ac, animated: true)
    }
}

/// Ket hop nhieu thuoc tinh: API chi loc duoc 1 thuoc tinh moi lan, nen lay danh sach theo thuoc tinh "chinh"
/// (uu tien: tu khoa > nam > quoc gia > the loai > ngon ngu > dinh dang) roi doc chi tiet tung phim de kiem tra
/// cac thuoc tinh con lai (the loai, quoc gia, nam, dinh dang nam trong "category"; ngon ngu trong "language").
final class FilterSession {
    private struct Meta { let tags: Set<String>; let lang: String }
    private enum Kind { case plain, language }
    private static var cache: [String: Meta] = [:]

    private let primary: (Int) -> String
    private var secondary: [(kind: Kind, key: String)] = []
    private var nextPage = 1
    private var exhausted = false
    private var virtualPage = 0

    static func makeLoader(_ sel: FilterSelection) -> ListViewController.PageLoader {
        let s = FilterSession(sel)
        return { page, done in
            if s.siteQuery != nil { s.loadSite(page, done) } else { s.load(done) }
        }
    }

    // Khong co tu khoa: dung thang trang loc cua web (server loc san, nhanh). Co tu khoa: dung API tim kiem + kiem tra chi tiet.
    private var siteQuery: String?

    private static var siteHost: String {
        if let u = URL(string: Settings.apiBase), let sch = u.scheme, let h = u.host { return sch + "://" + h }
        return "https://phim.nguonc.com"
    }

    func loadSite(_ page: Int, _ done: @escaping (PageResult?, String?) -> Void) {
        guard let q = siteQuery, let url = URL(string: FilterSession.siteHost + "/danh-sach-phim?" + q + "&page=\(page)") else {
            done(nil, "URL không hợp lệ"); return
        }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (iPad; CPU OS 12_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 25
        URLSession.shared.dataTask(with: req) { data, resp, err in
            var result: PageResult?
            var msg: String?
            if let err = err { msg = err.localizedDescription }
            else if let http = resp as? HTTPURLResponse, http.statusCode != 200 { msg = "Lỗi HTTP \(http.statusCode)" }
            else if let data = data, let html = String(data: data, encoding: .utf8) {
                let items = FilterSession.parseList(html)
                var total = page
                if let re = try? NSRegularExpression(pattern: "[?&]page=(\\d+)", options: []) {
                    let ns = html as NSString
                    for m in re.matches(in: html, options: [], range: NSRange(location: 0, length: ns.length)) {
                        if let n = Int(ns.substring(with: m.range(at: 1))), n > total { total = n }
                    }
                }
                if items.isEmpty { total = page }
                result = PageResult(items: items, current: page, total: total)
            } else { msg = "Dữ liệu không hợp lệ" }
            DispatchQueue.main.async { done(result, msg) }
        }.resume()
    }

    static func parseList(_ html: String) -> [Film] {
        func first(_ pattern: String, in s: String) -> String? {
            guard let re = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
            let ns = s as NSString
            guard let m = re.firstMatch(in: s, options: [], range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 else { return nil }
            return ns.substring(with: m.range(at: 1))
        }
        var out: [Film] = []
        var seen = Set<String>()
        let parts = html.components(separatedBy: "nc-movie-identity")
        for seg in parts.dropFirst() {
            guard let slug = first("href=\"[^\"]*/phim/([^\"/?#]+)\"", in: seg), !seen.contains(slug) else { continue }
            seen.insert(slug)
            let name = J.strip(first("<strong>([^<]*)</strong>", in: seg) ?? first("title=\"([^\"]*)\"", in: seg) ?? slug)
            var thumb = first("<img src=\"([^\"]+)\"", in: seg)
            if let t = thumb, t.hasPrefix("//") { thumb = "https:" + t }
            var f = Film(slug: slug, name: name, thumb: thumb)
            f.original = J.strip(first("nc-movie-original\">([^<]*)<", in: seg) ?? "")
            f.current = J.strip(first("nc-film-status[^\"]*\" title=\"([^\"]*)\"", in: seg) ?? "")
            out.append(f)
        }
        return out
    }

    static func norm(_ s: String) -> String {
        let f = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi"))
        return String(f.lowercased().replacingOccurrences(of: "đ", with: "d").filter { $0.isLetter || $0.isNumber })
    }

    init(_ sel: FilterSelection) {
        let kw = sel.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        var cs = CharacterSet.urlQueryAllowed
        cs.remove(charactersIn: "&+=#?")
        var rest: [(Kind, FilterOption?)] = [(.plain, sel.format), (.plain, sel.genre), (.plain, sel.country),
                                            (.plain, sel.year), (.language, sel.language)]
        func take(_ i: Int) -> FilterOption? { let o = rest[i].1; rest[i].1 = nil; return o }
        if kw.isEmpty {
            var q: [String] = []
            func add(_ k: String, _ o: FilterOption?) { if let o = o { q.append(k + "=" + o.slug) } }
            add("cats%5B1%5D", sel.format); add("cats%5B6%5D", sel.genre)
            add("cats%5B25%5D", sel.year); add("cats%5B47%5D", sel.country)
            q.append("language=" + (sel.language?.slug ?? ""))
            q.append("sort_field=new")
            siteQuery = q.joined(separator: "&")
            primary = { _ in "" }
        } else if !kw.isEmpty {
            let enc = kw.addingPercentEncoding(withAllowedCharacters: cs) ?? kw
            primary = { p in "films/search?keyword=\(enc)&page=\(p)" }
        } else if let o = take(3) {
            primary = { p in "films/nam-phat-hanh/\(o.slug)?page=\(p)" }
        } else if let o = take(2) {
            primary = { p in "films/quoc-gia/\(o.slug)?page=\(p)" }
        } else if let o = take(1) {
            primary = { p in "films/the-loai/\(o.slug)?page=\(p)" }
        } else if let o = take(4) {
            primary = { p in "films/ngon-ngu/\(o.slug)?page=\(p)" }
        } else if let o = take(0) {
            primary = { p in "films/danh-sach/\(o.slug)?page=\(p)" }
        } else {
            primary = { p in "films/phim-moi-cap-nhat?page=\(p)" }
        }
        for (k, o) in rest { if let o = o { secondary.append((k, FilterSession.norm(o.name))) } }
    }

    func load(_ done: @escaping (PageResult?, String?) -> Void) {
        virtualPage += 1
        let vp = virtualPage
        var out: [Film] = []
        var rounds = 0
        func finish() {
            done(PageResult(items: out, current: vp, total: self.exhausted ? vp : vp + 1), nil)
        }
        func round() {
            if self.exhausted || out.count >= 10 || rounds >= 10 || (rounds >= 4 && !out.isEmpty) { finish(); return }
            rounds += 1
            // lay 3 trang danh sach cung luc
            let start = self.nextPage
            self.nextPage += 3
            var pages = [PageResult?](repeating: nil, count: 3)
            var firstErr: String?
            let group = DispatchGroup()
            for i in 0..<3 {
                group.enter()
                API.shared.films(self.primary(start + i)) { res, err in
                    pages[i] = res
                    if res == nil && firstErr == nil { firstErr = err }
                    group.leave()
                }
            }
            group.notify(queue: .main) {
                var items: [Film] = []
                for (i, p) in pages.enumerated() {
                    guard let p = p else { continue }
                    items += p.items
                    if start + i >= p.total || p.items.isEmpty { self.exhausted = true }
                }
                if pages.allSatisfy({ $0 == nil }) {
                    if out.isEmpty { self.nextPage = start; self.virtualPage -= 1; done(nil, firstErr) } else { finish() }
                    return
                }
                self.filter(items) { matched in
                    out += matched
                    round()
                }
            }
        }
        round()
    }

    // MARK: kiem tra thuoc tinh con lai (doc chi tiet song song)
    private func filter(_ items: [Film], _ done: @escaping ([Film]) -> Void) {
        if secondary.isEmpty { done(items); return }
        var ok = [Bool](repeating: false, count: items.count)
        let group = DispatchGroup()
        let gate = DispatchSemaphore(value: 10)
        DispatchQueue.global(qos: .userInitiated).async {
            for (i, f) in items.enumerated() {
                gate.wait()
                group.enter()
                DispatchQueue.main.async {
                    self.meta(f.slug) { m in
                        if let m = m { ok[i] = self.matches(m) }
                        gate.signal()
                        group.leave()
                    }
                }
            }
            group.notify(queue: .main) {
                var matched: [Film] = []
                for (i, f) in items.enumerated() where ok[i] { matched.append(f) }
                done(matched)
            }
        }
    }

    private func matches(_ m: Meta) -> Bool {
        for (kind, key) in secondary {
            switch kind {
            case .plain: if !m.tags.contains(key) { return false }
            case .language: if !(m.lang.contains(key) || m.tags.contains(key)) { return false }
            }
        }
        return true
    }

    private func meta(_ slug: String, retry: Bool = true, _ done: @escaping (Meta?) -> Void) {
        if let m = FilterSession.cache[slug] { done(m); return }
        let enc = slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? slug
        API.shared.get("film/\(enc)") { json, err in
            if let m = json?["movie"] as? [String: Any] {
                var tags = Set(J.names(m["category"]).map { FilterSession.norm($0) })
                if let y = J.str(m["year"]) { tags.insert(FilterSession.norm(y)) }
                for c in J.names(m["country"]) { tags.insert(FilterSession.norm(c)) }
                let meta = Meta(tags: tags, lang: FilterSession.norm(J.str(m["language"]) ?? ""))
                FilterSession.cache[slug] = meta
                done(meta)
            } else if retry, (err ?? "").contains("429") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { self.meta(slug, retry: false, done) }
            } else {
                done(nil)
            }
        }
    }
}
