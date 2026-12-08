import UIKit

struct Channel { let name: String; let url: String; let group: String }

final class ChannelCell: UICollectionViewCell {
    static let id = "ChannelCell"
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = .card
        contentView.layer.cornerRadius = 8
        label.textColor = .white
        label.font = .systemFont(ofSize: 15)
        label.numberOfLines = 2
        label.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isHighlighted: Bool {
        didSet { contentView.backgroundColor = isHighlighted ? UIColor(white: 0.25, alpha: 1) : .card }
    }
    func set(_ text: String) { label.text = text }
}

final class ChannelHeader: UICollectionReusableView {
    static let id = "ChannelHeader"
    let label = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .bg
        label.textColor = .accent
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// Danh sach kenh TV dang luoi: man hinh rong tu chia 2-3 cot de do trong.
final class TVViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private var baseSections: [(title: String, items: [Channel])] = []
    private var sections: [(title: String, items: [Channel])] = []
    private let status = UILabel()
    private var loadedURL: String?
    private var countsPending = false
    private var checkingAll = false
    private var cv: UICollectionView!

    // De AppDelegate van goi TVViewController(style: .plain)
    convenience init(style: UITableView.Style) { self.init(nibName: nil, bundle: nil) }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .bg
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8
        layout.sectionInset = UIEdgeInsets(top: 4, left: 12, bottom: 12, right: 12)
        layout.sectionHeadersPinToVisibleBounds = true
        cv = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
        cv.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cv.backgroundColor = .clear
        cv.alwaysBounceVertical = true
        cv.dataSource = self
        cv.delegate = self
        cv.register(ChannelCell.self, forCellWithReuseIdentifier: ChannelCell.id)
        cv.register(ChannelHeader.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                    withReuseIdentifier: ChannelHeader.id)
        status.textColor = .lightGray
        status.textAlignment = .center
        status.numberOfLines = 0
        status.font = .systemFont(ofSize: 15)
        cv.backgroundView = status
        let rc = UIRefreshControl()
        rc.addTarget(self, action: #selector(reload), for: .valueChanged)
        cv.refreshControl = rc
        view.addSubview(cv)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: .settingsUpdated, object: nil)
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Kiểm tra tất cả", style: .plain, target: self, action: #selector(checkAll))
        StreamChecker.shared.onResult = { [weak self] url in self?.checked(url) }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if loadedURL != Settings.m3uURL { reload() } else { rebuild(); cv.reloadData() }   // cap nhat nhom VUA XEM
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        guard isViewLoaded else { return }   // tab chua mo thi cv chua tao -> tranh crash
        coordinator.animate(alongsideTransition: { [weak self] _ in self?.cv?.collectionViewLayout.invalidateLayout() }, completion: nil)
    }

    /// Nhom "VUA XEM" (toi da 10 kenh) nam dau danh sach
    private func rebuild() {
        let r = TVRecent.load()
        var s: [(title: String, items: [Channel])] = []
        if !r.isEmpty { s.append((title: "VỪA XEM", items: r)) }
        s.append(contentsOf: baseSections)
        sections = s
    }

    @objc private func settingsChanged() { loadedURL = nil }

    // MARK: kiem tra kenh song / chet
    @objc private func checkAll() {
        if checkingAll {
            checkingAll = false
            StreamChecker.shared.cancelPending()
            navigationItem.rightBarButtonItem?.title = "Kiểm tra tất cả"
            return
        }
        checkingAll = true
        navigationItem.rightBarButtonItem?.title = "Dừng kiểm tra"
        for s in sections { for c in s.items { StreamChecker.shared.enqueue(c.url) } }
        scheduleCounts()
    }

    private func dot(_ url: String) -> String {
        switch StreamChecker.shared.state(url) {
        case .some(.ok): return "🟢"
        case .some(.bad): return "🔴"
        case .none: return "⚪️"
        }
    }

    private func text(_ c: Channel) -> String { dot(c.url) + "  " + c.name }

    private func checked(_ url: String) {
        for ip in cv.indexPathsForVisibleItems {
            let c = sections[ip.section].items[ip.item]
            if c.url == url { (cv.cellForItem(at: ip) as? ChannelCell)?.set(text(c)) }
        }
        scheduleCounts()
    }

    private func scheduleCounts() {
        if countsPending { return }
        countsPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self else { return }
            self.countsPending = false
            var ok = 0, bad = 0, total = 0
            for s in self.baseSections { for c in s.items {
                total += 1
                switch StreamChecker.shared.state(c.url) {
                case .some(.ok): ok += 1
                case .some(.bad): bad += 1
                case .none: break
                }
            } }
            self.navigationItem.title = total == 0 ? nil : "🟢 \(ok)  🔴 \(bad)  / \(total)"
            if self.checkingAll && ok + bad >= total {
                self.checkingAll = false
                self.navigationItem.rightBarButtonItem?.title = "Kiểm tra tất cả"
            }
        }
    }

    // MARK: tai danh sach
    @objc private func reload() {
        let s = Settings.m3uURL.trimmingCharacters(in: .whitespacesAndNewlines)
        loadedURL = Settings.m3uURL
        guard !s.isEmpty, let url = URL(string: s) else {
            baseSections = []
            rebuild()
            status.text = "Chưa có nguồn TV.\nVào Cài đặt và dán link M3U của bạn."
            cv.reloadData()
            cv.refreshControl?.endRefreshing()
            return
        }
        status.text = "Đang tải…"
        StreamChecker.shared.cancelPending()
        checkingAll = false
        navigationItem.rightBarButtonItem?.title = "Kiểm tra tất cả"
        URLSession.shared.dataTask(with: url) { [weak self] data, _, err in
            var parsed: [(title: String, items: [Channel])] = []
            if let d = data {
                let text = String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) ?? ""
                parsed = TVViewController.parse(text)
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.cv.refreshControl?.endRefreshing()
                self.baseSections = parsed
                self.rebuild()
                self.status.text = parsed.isEmpty ? (err?.localizedDescription ?? "Không đọc được kênh nào từ link M3U") : nil
                self.cv.reloadData()
                self.scheduleCounts()
            }
        }.resume()
    }

    static func parse(_ text: String) -> [(title: String, items: [Channel])] {
        var order: [String] = []
        var map: [String: [Channel]] = [:]
        var name = ""
        var group = ""
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXTINF") {
                name = line.components(separatedBy: ",").last?.trimmingCharacters(in: .whitespaces) ?? ""
                group = attr("group-title", in: line) ?? ""
            } else if !line.isEmpty && !line.hasPrefix("#") {
                let g = group.isEmpty ? "Kênh" : group
                if map[g] == nil { order.append(g); map[g] = [] }
                map[g]?.append(Channel(name: name.isEmpty ? line : name, url: line, group: g))
                name = ""; group = ""
            }
        }
        return order.map { (title: $0, items: map[$0] ?? []) }
    }

    private static func attr(_ key: String, in line: String) -> String? {
        guard let r = line.range(of: "\(key)=\"", options: .caseInsensitive) else { return nil }
        let rest = line[r.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return String(rest[..<end])
    }


    // MARK: collection view
    func numberOfSections(in cv: UICollectionView) -> Int { sections.count }
    func collectionView(_ cv: UICollectionView, numberOfItemsInSection s: Int) -> Int { sections[s].items.count }
    func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let c = cv.dequeueReusableCell(withReuseIdentifier: ChannelCell.id, for: ip) as! ChannelCell
        c.set(text(sections[ip.section].items[ip.item]))
        return c
    }
    func collectionView(_ cv: UICollectionView, viewForSupplementaryElementOfKind kind: String, at ip: IndexPath) -> UICollectionReusableView {
        let h = cv.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: ChannelHeader.id, for: ip) as! ChannelHeader
        h.label.text = sections[ip.section].title
        return h
    }
    func collectionView(_ cv: UICollectionView, layout l: UICollectionViewLayout, referenceSizeForHeaderInSection s: Int) -> CGSize {
        CGSize(width: cv.bounds.width, height: 32)
    }
    func collectionView(_ cv: UICollectionView, layout l: UICollectionViewLayout, sizeForItemAt ip: IndexPath) -> CGSize {
        let avail = cv.bounds.width - 24
        let cols = max(1, min(3, Int((avail + 8) / 300)))   // moi cot rong ~300pt, toi da 3 cot
        let w = floor((avail - 8 * CGFloat(cols - 1)) / CGFloat(cols))
        return CGSize(width: w, height: 52)
    }
    func collectionView(_ cv: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt ip: IndexPath) {
        StreamChecker.shared.enqueue(sections[ip.section].items[ip.item].url)
    }
    func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        let c = sections[ip.section].items[ip.item]
        let flat = baseSections.flatMap { $0.items }
        let recentCount = sections.count - baseSections.count   // 1 neu co nhom VUA XEM
        var idx: Int?
        if ip.section >= recentCount {
            let bs = ip.section - recentCount
            idx = baseSections[..<bs].reduce(0) { $0 + $1.items.count } + ip.item
        } else {
            idx = flat.firstIndex { $0.url == c.url }
        }
        if let i = idx, i < flat.count {
            TVPlayer.shared.start(flat, index: i, from: self)
        } else {
            TVPlayer.shared.start([c], index: 0, from: self)
        }
    }
}
