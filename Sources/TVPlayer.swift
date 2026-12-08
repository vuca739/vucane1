import UIKit
import AVFoundation
import AVKit

/// Lich su kenh vua xem (toi da 10)
enum TVRecent {
    private static let key = "tvRecent"
    static let maxCount = 10

    static func load() -> [Channel] {
        let raw = UserDefaults.standard.array(forKey: key) as? [[String: String]] ?? []
        var out: [Channel] = []
        for d in raw {
            if let n = d["name"], let u = d["url"] { out.append(Channel(name: n, url: u, group: d["group"] ?? "")) }
        }
        return out
    }
    static func add(_ c: Channel) {
        var l = load().filter { $0.url != c.url }
        l.insert(c, at: 0)
        if l.count > maxCount { l = Array(l.prefix(maxCount)) }
        let raw: [[String: String]] = l.map { ["name": $0.name, "url": $0.url, "group": $0.group] }
        UserDefaults.standard.set(raw, forKey: key)
    }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

/// Bang chon kenh (danh sach tat ca kenh hoac danh sach vua xem)
final class ChannelListViewController: UITableViewController {
    private var items: [Channel]
    private let current: String?
    private let clearable: Bool
    var onPick: ((Channel) -> Void)?

    init(title: String, items: [Channel], current: String?, clearable: Bool) {
        self.items = items
        self.current = current
        self.clearable = clearable
        super.init(style: .plain)
        self.title = title
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .bg
        tableView.separatorColor = UIColor(white: 1, alpha: 0.1)
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Đóng", style: .plain, target: self, action: #selector(close))
        if clearable {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Xoá lịch sử", style: .plain, target: self, action: #selector(clearTapped))
        }
        updateEmpty()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let cur = current, let i = items.firstIndex(where: { $0.url == cur }) {
            tableView.scrollToRow(at: IndexPath(row: i, section: 0), at: .middle, animated: false)
        }
    }

    private func updateEmpty() {
        if items.isEmpty {
            let l = UILabel()
            l.text = "Chưa có kênh nào"
            l.textColor = .lightGray
            l.textAlignment = .center
            tableView.backgroundView = l
        } else {
            tableView.backgroundView = nil
        }
    }

    @objc private func close() { dismiss(animated: true) }

    @objc private func clearTapped() {
        TVRecent.clear()
        items = []
        tableView.reloadData()
        updateEmpty()
    }

    override func tableView(_ tv: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }

    override func tableView(_ tv: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let c = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        let ch = items[ip.row]
        var dot = "⚪️"
        if let st = StreamChecker.shared.state(ch.url) { dot = (st == .ok) ? "🟢" : "🔴" }
        c.backgroundColor = .card
        c.textLabel?.text = dot + "  " + ch.name
        c.textLabel?.textColor = (ch.url == current) ? UIColor.accent : UIColor.white
        c.detailTextLabel?.text = ch.group
        c.detailTextLabel?.textColor = .gray
        if ch.url == current { c.accessoryType = .checkmark }
        return c
    }

    override func tableView(_ tv: UITableView, didSelectRowAt ip: IndexPath) {
        let ch = items[ip.row]
        dismiss(animated: true) { self.onPick?(ch) }
    }
}

/// Phat kenh TV: nut chuyen kenh truoc/sau (bo qua kenh do), danh sach kenh, danh sach vua xem
final class TVPlayer: NSObject {
    static let shared = TVPlayer()

    private var channels: [Channel] = []
    private var index = 0
    private weak var avc: AVPlayerViewController?
    private let titleLabel = UILabel()
    private var statusObs: NSKeyValueObservation?

    func start(_ list: [Channel], index: Int, from host: UIViewController) {
        guard index >= 0, index < list.count else { return }
        channels = list
        self.index = index
        let a = AVPlayerViewController()
        a.modalPresentationStyle = .fullScreen
        avc = a
        addBar(to: a)
        playCurrent()
        host.present(a, animated: true) { a.player?.play() }
    }

    // MARK: phat
    private func playCurrent() {
        let ch = channels[index]
        guard let url = URL(string: ch.url), let a = avc else { return }
        TVRecent.add(ch)
        let item = AVPlayerItem(url: url)
        titleLabel.text = ch.name
        statusObs = item.observe(\.status, options: [.new]) { [weak self] it, _ in
            if it.status == .failed {
                DispatchQueue.main.async { self?.titleLabel.text = "⚠︎ " + ch.name + " — không phát được" }
            }
        }
        if let p = a.player {
            p.replaceCurrentItem(with: item)
        } else {
            a.player = AVPlayer(playerItem: item)
        }
        a.player?.play()
    }

    private func step(_ d: Int) {
        let n = channels.count
        guard n > 1 else { return }
        var target = (index + d + n) % n   // mac dinh: kenh ke ben
        var i = index
        for _ in 0..<n {
            i = (i + d + n) % n
            if i == index { break }
            var bad = false
            if case .some(.bad) = StreamChecker.shared.state(channels[i].url) { bad = true }
            if !bad { target = i; break }
        }
        index = target
        playCurrent()
    }

    @objc private func prevTapped() { step(-1) }
    @objc private func nextTapped() { step(1) }

    @objc private func listTapped() {
        guard !channels.isEmpty else { return }
        present(title: "Danh sách kênh", items: channels, current: channels[index].url, clearable: false)
    }

    @objc private func recentTapped() {
        present(title: "Vừa xem", items: TVRecent.load(), current: channels.isEmpty ? nil : channels[index].url, clearable: true)
    }

    private func present(title: String, items: [Channel], current: String?, clearable: Bool) {
        guard let a = avc, a.presentedViewController == nil else { return }
        let vc = ChannelListViewController(title: title, items: items, current: current, clearable: clearable)
        vc.onPick = { [weak self] c in self?.jump(to: c) }
        let nav = UINavigationController(rootViewController: vc)
        a.present(nav, animated: true)
    }

    private func jump(to c: Channel) {
        if let i = channels.firstIndex(where: { $0.url == c.url }) {
            index = i
        } else {
            channels.append(c)
            index = channels.count - 1
        }
        playCurrent()
    }

    // MARK: thanh nut tren cung
    private func makeButton(_ title: String, _ sel: Selector) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.setTitleColor(.white, for: .normal)
        b.titleLabel?.font = UIFont.boldSystemFont(ofSize: 15)
        b.backgroundColor = UIColor(white: 0, alpha: 0.6)
        b.layer.cornerRadius = 8
        b.contentEdgeInsets = UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        b.addTarget(self, action: sel, for: .touchUpInside)
        return b
    }

    private func addBar(to a: AVPlayerViewController) {
        let stack = UIStackView(arrangedSubviews: [
            makeButton("‹ Kênh", #selector(prevTapped)),
            makeButton("Kênh ›", #selector(nextTapped)),
            makeButton("☰", #selector(listTapped)),
            makeButton("Vừa xem", #selector(recentTapped))
        ])
        stack.axis = .horizontal
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        a.view.addSubview(stack)

        titleLabel.textColor = .white
        titleLabel.font = UIFont.boldSystemFont(ofSize: 15)
        titleLabel.textAlignment = .right
        titleLabel.numberOfLines = 1
        titleLabel.shadowColor = UIColor(white: 0, alpha: 0.8)
        titleLabel.shadowOffset = CGSize(width: 0, height: 1)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        a.view.addSubview(titleLabel)

        NSLayoutConstraint.activate([
            stack.trailingAnchor.constraint(equalTo: a.view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: a.view.safeAreaLayoutGuide.topAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(equalTo: stack.trailingAnchor),
            titleLabel.topAnchor.constraint(equalTo: stack.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: a.view.safeAreaLayoutGuide.leadingAnchor, constant: 120)
        ])
    }
}
