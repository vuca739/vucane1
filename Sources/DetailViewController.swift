import UIKit

final class DetailViewController: UITableViewController {
    private enum Kind { case info, resume, servers, episodes }
    private let slug: String
    private var detail: FilmDetail?
    private var serverIndex = 0
    private let status = UILabel()
    /// Slug phim dang xem (de mo lai neu iOS tat app khi o nen)
    static let watchingKey = "nowWatching"
    var autoResume = false

    init(slug: String) {
        self.slug = slug
        super.init(style: .plain)
    }
    required init?(coder: NSCoder) { fatalError() }

    private var kinds: [Kind] {
        guard let d = detail else { return [] }
        var k: [Kind] = [.info]
        if Library.progress(slug) != nil { k.append(.resume) }
        if d.servers.count > 1 { k.append(.servers) }
        k.append(.episodes)
        return k
    }
    private var episodes: [Episode] {
        guard let d = detail, serverIndex < d.servers.count else { return [] }
        return d.servers[serverIndex].episodes
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .bg
        tableView.separatorStyle = .none
        tableView.estimatedRowHeight = 220
        tableView.rowHeight = UITableView.automaticDimension
        tableView.register(InfoCell.self, forCellReuseIdentifier: InfoCell.id)
        tableView.register(ServerCell.self, forCellReuseIdentifier: ServerCell.id)
        tableView.register(EpisodeGridCell.self, forCellReuseIdentifier: EpisodeGridCell.id)
        status.textColor = .lightGray
        status.textAlignment = .center
        status.numberOfLines = 0
        status.text = "Đang tải…"
        tableView.backgroundView = status
        API.shared.detail(slug) { [weak self] d, err in
            guard let self = self else { return }
            if let d = d {
                self.detail = d
                if let pr = Library.progress(self.slug), pr.server < d.servers.count { self.serverIndex = pr.server }
                self.title = d.film.name
                self.status.text = nil
                self.tableView.reloadData()
                if self.autoResume {
                    self.autoResume = false
                    if let pr = Library.progress(self.slug), pr.server < d.servers.count,
                       let ep = d.servers[pr.server].episodes.first(where: { $0.name == pr.ep }) {
                        self.serverIndex = pr.server
                        self.play(ep)
                    }
                }
            } else {
                self.status.text = err ?? "Lỗi tải dữ liệu"
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if detail != nil {
            UserDefaults.standard.removeObject(forKey: DetailViewController.watchingKey)   // da dong player
            tableView.reloadData()
        }   // cap nhat "dang xem toi dau" sau khi quay lai tu player
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        guard isViewLoaded else { return }
        coordinator.animate(alongsideTransition: nil) { [weak self] _ in self?.tableView.reloadData() }
    }

    override func tableView(_ tv: UITableView, numberOfRowsInSection section: Int) -> Int { kinds.count }

    override func tableView(_ tv: UITableView, heightForRowAt ip: IndexPath) -> CGFloat {
        if kinds[ip.row] == .episodes {
            return EpisodeGridCell.metrics(width: tv.bounds.width, count: episodes.count).height
        }
        return UITableView.automaticDimension
    }

    override func tableView(_ tv: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        guard let d = detail else { return UITableViewCell() }
        switch kinds[ip.row] {
        case .info:
            let c = tv.dequeueReusableCell(withIdentifier: InfoCell.id, for: ip) as! InfoCell
            c.configure(d, isFav: Library.isFav(d.film.slug))
            c.onFav = { [weak c] in
                let on = Library.toggleFav(d.film)
                c?.setFav(on)
            }
            return c
        case .resume:
            let c = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
            c.backgroundColor = .card
            c.selectionStyle = .default
            if let pr = Library.progress(slug) {
                let epName = Int(pr.ep) != nil ? "Tập \(pr.ep)" : pr.ep
                c.textLabel?.text = "▶  Đang xem dở: " + epName + (pr.pos > 0 ? " · phút " + formatTime(pr.pos) : "")
                c.detailTextLabel?.text = "Bấm để xem tiếp"
            }
            c.textLabel?.textColor = .accent
            c.textLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
            c.detailTextLabel?.textColor = .lightGray
            return c
        case .servers:
            let c = tv.dequeueReusableCell(withIdentifier: ServerCell.id, for: ip) as! ServerCell
            c.configure(names: d.servers.map { $0.name }, selected: serverIndex)
            c.onChange = { [weak self] i in
                guard let self = self else { return }
                self.serverIndex = i
                let last = IndexPath(row: self.kinds.count - 1, section: 0)
                self.tableView.reloadRows(at: [last], with: .none)
            }
            return c
        case .episodes:
            let c = tv.dequeueReusableCell(withIdentifier: EpisodeGridCell.id, for: ip) as! EpisodeGridCell
            let pr = Library.progress(slug)
            c.configure(episodes, width: tv.bounds.width, current: (pr?.server == serverIndex) ? pr?.ep : nil)
            c.onSelect = { [weak self] ep in self?.play(ep) }
            return c
        }
    }

    override func tableView(_ tv: UITableView, didSelectRowAt ip: IndexPath) {
        tv.deselectRow(at: ip, animated: true)
        guard kinds[ip.row] == .resume, let d = detail, let pr = Library.progress(slug), pr.server < d.servers.count else { return }
        serverIndex = pr.server
        if let ep = d.servers[pr.server].episodes.first(where: { $0.name == pr.ep }) { play(ep) }
    }

    private func play(_ ep: Episode) {
        guard let d = detail else { return }
        Library.addHistory(d.film)
        UserDefaults.standard.set(self.slug, forKey: DetailViewController.watchingKey)
        let list = episodes
        let i = list.firstIndex { $0.name == ep.name && $0.m3u8 == ep.m3u8 && $0.embed == ep.embed } ?? 0
        let server = serverIndex
        let slug = self.slug
        EpisodePlayer.shared.start(list, index: i, from: self,
            resume: { e in Library.position(slug, ep: e.name) },
            onPlay: { [weak self] e in
                Library.setProgress(slug, server: server, ep: e.name)
                Library.addHistory(d.film)
                self?.tableView.reloadData()
            },
            onPosition: { e, cur, dur in Library.setPosition(slug, ep: e.name, pos: cur, dur: dur) })
    }
}
