import UIKit

struct Channel { let name: String; let url: String; let group: String }

final class TVViewController: UITableViewController {
    private var sections: [(title: String, items: [Channel])] = []
    private let status = UILabel()
    private var loadedURL: String?
    private var countsPending = false
    private var checkingAll = false

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .bg
        tableView.separatorColor = UIColor(white: 1, alpha: 0.1)
        status.textColor = .lightGray
        status.textAlignment = .center
        status.numberOfLines = 0
        status.font = .systemFont(ofSize: 15)
        tableView.backgroundView = status
        refreshControl = UIRefreshControl()
        refreshControl?.addTarget(self, action: #selector(reload), for: .valueChanged)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: .settingsUpdated, object: nil)
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Kiểm tra tất cả", style: .plain, target: self, action: #selector(checkAll))
        StreamChecker.shared.onResult = { [weak self] url in self?.checked(url) }
    }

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

    private func checked(_ url: String) {
        for ip in tableView.indexPathsForVisibleRows ?? [] {
            let c = sections[ip.section].items[ip.row]
            if c.url == url { tableView.cellForRow(at: ip)?.textLabel?.text = dot(c.url) + "  " + c.name }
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
            for s in self.sections { for c in s.items {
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

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if loadedURL != Settings.m3uURL { reload() }
    }

    @objc private func settingsChanged() { loadedURL = nil }

    @objc private func reload() {
        let s = Settings.m3uURL.trimmingCharacters(in: .whitespacesAndNewlines)
        loadedURL = Settings.m3uURL
        guard !s.isEmpty, let url = URL(string: s) else {
            sections = []
            status.text = "Chưa có nguồn TV.\nVào Cài đặt và dán link M3U của bạn."
            tableView.reloadData()
            refreshControl?.endRefreshing()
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
                self.refreshControl?.endRefreshing()
                self.sections = parsed
                self.status.text = parsed.isEmpty ? (err?.localizedDescription ?? "Không đọc được kênh nào từ link M3U") : nil
                self.tableView.reloadData()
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

    override func numberOfSections(in tv: UITableView) -> Int { sections.count }
    override func tableView(_ tv: UITableView, numberOfRowsInSection s: Int) -> Int { sections[s].items.count }
    override func tableView(_ tv: UITableView, titleForHeaderInSection s: Int) -> String? { sections[s].title }
    override func tableView(_ tv: UITableView, willDisplayHeaderView view: UIView, forSection s: Int) {
        (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = .accent
    }
    override func tableView(_ tv: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let c = tv.dequeueReusableCell(withIdentifier: "ch") ?? UITableViewCell(style: .default, reuseIdentifier: "ch")
        c.backgroundColor = .card
        c.textLabel?.textColor = .white
        let ch = sections[ip.section].items[ip.row]
        c.textLabel?.text = dot(ch.url) + "  " + ch.name
        c.selectedBackgroundView = { let v = UIView(); v.backgroundColor = UIColor(white: 1, alpha: 0.12); return v }()
        return c
    }
    override func tableView(_ tv: UITableView, willDisplay cell: UITableViewCell, forRowAt ip: IndexPath) {
        StreamChecker.shared.enqueue(sections[ip.section].items[ip.row].url)
    }
    override func tableView(_ tv: UITableView, didSelectRowAt ip: IndexPath) {
        tv.deselectRow(at: ip, animated: true)
        playStream(sections[ip.section].items[ip.row].url, from: self)
    }
}
