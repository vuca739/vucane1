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
    static let formats = [FilterOption(name: "Phim lẻ", slug: "phim-le"), FilterOption(name: "Phim bộ", slug: "phim-bo"),
                          FilterOption(name: "TV Shows", slug: "tv-shows")]
    static let genres: [FilterOption] = [
        ("Hành động", "hanh-dong"), ("Tình cảm", "tinh-cam"), ("Hài hước", "hai-huoc"),
        ("Cổ trang", "co-trang"), ("Tâm lý", "tam-ly"), ("Hình sự", "hinh-su"),
        ("Kinh dị", "kinh-di"), ("Viễn tưởng", "vien-tuong"), ("Phiêu lưu", "phieu-luu"),
        ("Hoạt hình", "hoat-hinh"), ("Chiến tranh", "chien-tranh"), ("Bí ẩn", "bi-an")
    ].map { FilterOption(name: $0.0, slug: $0.1) }
    static let countries: [FilterOption] = [
        ("Việt Nam", "viet-nam"), ("Hàn Quốc", "han-quoc"), ("Trung Quốc", "trung-quoc"),
        ("Âu Mỹ", "au-my"), ("Nhật Bản", "nhat-ban"), ("Thái Lan", "thai-lan"),
        ("Ấn Độ", "an-do"), ("Hồng Kông", "hong-kong"), ("Đài Loan", "dai-loan")
    ].map { FilterOption(name: $0.0, slug: $0.1) }
    static let years: [FilterOption] = (2010...2026).reversed().map { FilterOption(name: "\($0)", slug: "\($0)") }
    static let languages = [FilterOption(name: "Vietsub", slug: "vietsub"), FilterOption(name: "Thuyết minh", slug: "thuyet-minh"),
                            FilterOption(name: "Lồng tiếng", slug: "long-tieng")]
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
        return { _, done in s.load(done) }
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
        if !kw.isEmpty {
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
        var scanned = 0
        func finish() {
            done(PageResult(items: out, current: vp, total: self.exhausted ? vp : vp + 1), nil)
        }
        func step() {
            if out.count >= 12 || self.exhausted || (scanned >= 6 && !out.isEmpty) || scanned >= 25 { finish(); return }
            let p = nextPage
            API.shared.films(primary(p)) { [weak self] res, err in
                guard let self = self else { return }
                guard let res = res else {
                    if out.isEmpty { self.virtualPage -= 1; done(nil, err) } else { finish() }
                    return
                }
                self.nextPage = p + 1
                scanned += 1
                if p >= res.total || res.items.isEmpty { self.exhausted = true }
                self.filter(res.items) { matched in
                    out += matched
                    step()
                }
            }
        }
        step()
    }

    // MARK: kiem tra thuoc tinh con lai
    private func filter(_ items: [Film], _ done: @escaping ([Film]) -> Void) {
        if secondary.isEmpty { done(items); return }
        var idx = 0
        var matched: [Film] = []
        func next() {
            if idx >= items.count { done(matched); return }
            let chunk = Array(items[idx..<min(idx + 4, items.count)])
            idx += chunk.count
            let group = DispatchGroup()
            var ok = [Bool](repeating: false, count: chunk.count)
            for (i, f) in chunk.enumerated() {
                group.enter()
                meta(f.slug) { m in
                    if let m = m { ok[i] = self.matches(m) }
                    group.leave()
                }
            }
            group.notify(queue: .main) {
                for (i, f) in chunk.enumerated() where ok[i] { matched.append(f) }
                next()
            }
        }
        next()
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
