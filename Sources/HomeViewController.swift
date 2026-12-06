import UIKit

final class HomeViewController: UITableViewController, UISearchBarDelegate {
    private struct Row { let title: String; let path: String; var films: [Film] = [] }
    private struct FilterKind { let title: String; let route: String; let options: [(String, String)] }

    // Sua danh sach hang o day. slug "phim-le", "phim-bo", "hoat-hinh" la suy doan, hay thu bang "Thu ngay" tren trang tai lieu.
    private var rows: [Row] = [
        Row(title: "Mới cập nhật", path: "films/phim-moi-cap-nhat"),
        Row(title: "Phim lẻ", path: "films/danh-sach/phim-le"),
        Row(title: "Phim bộ", path: "films/danh-sach/phim-bo"),
        Row(title: "TV Shows", path: "films/danh-sach/tv-shows"),
        Row(title: "Hoạt hình", path: "films/the-loai/hoat-hinh")
    ]

    private let filters: [FilterKind] = [
        FilterKind(title: "Thể loại", route: "the-loai", options: [
            ("Hành động", "hanh-dong"), ("Tình cảm", "tinh-cam"), ("Hài hước", "hai-huoc"),
            ("Cổ trang", "co-trang"), ("Tâm lý", "tam-ly"), ("Hình sự", "hinh-su"),
            ("Kinh dị", "kinh-di"), ("Viễn tưởng", "vien-tuong"), ("Phiêu lưu", "phieu-luu"),
            ("Hoạt hình", "hoat-hinh"), ("Chiến tranh", "chien-tranh"), ("Bí ẩn", "bi-an")]),
        FilterKind(title: "Quốc gia", route: "quoc-gia", options: [
            ("Việt Nam", "viet-nam"), ("Hàn Quốc", "han-quoc"), ("Trung Quốc", "trung-quoc"),
            ("Âu Mỹ", "au-my"), ("Nhật Bản", "nhat-ban"), ("Thái Lan", "thai-lan"),
            ("Ấn Độ", "an-do"), ("Hồng Kông", "hong-kong"), ("Đài Loan", "dai-loan")]),
        FilterKind(title: "Năm", route: "nam-phat-hanh",
                   options: (2018...2026).reversed().map { ("\($0)", "\($0)") }),
        FilterKind(title: "Ngôn ngữ", route: "ngon-ngu", options: [
            ("Vietsub", "vietsub"), ("Thuyết minh", "thuyet-minh"), ("Lồng tiếng", "long-tieng")])
    ]

    private let status = UILabel()
    private var statusText = "Đang tải…"
    private var visible: [Int] { rows.indices.filter { !rows[$0].films.isEmpty } }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .bg
        tableView.separatorStyle = .none
        tableView.register(CarouselCell.self, forCellReuseIdentifier: CarouselCell.id)
        tableView.tableHeaderView = makeChips()
        status.textColor = .lightGray
        status.textAlignment = .center
        status.numberOfLines = 0
        tableView.backgroundView = status
        refreshControl = UIRefreshControl()
        refreshControl?.addTarget(self, action: #selector(load), for: .valueChanged)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: .settingsUpdated, object: nil)

        let sc = UISearchController(searchResultsController: nil)
        sc.obscuresBackgroundDuringPresentation = false
        sc.searchBar.delegate = self
        sc.searchBar.barStyle = .black
        sc.searchBar.placeholder = "Tìm phim"
        navigationItem.searchController = sc
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
        load()
    }

    private func makeChips() -> UIView {
        let sv = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 52))
        sv.autoresizingMask = .flexibleWidth
        sv.showsHorizontalScrollIndicator = false
        var x: CGFloat = 16
        let fb = UIButton(type: .system)
        fb.setTitle("⚙︎ Lọc nâng cao", for: .normal)
        fb.setTitleColor(.black, for: .normal)
        fb.titleLabel?.font = .systemFont(ofSize: 14, weight: .bold)
        fb.backgroundColor = .accent
        fb.layer.cornerRadius = 16
        fb.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        fb.sizeToFit()
        fb.frame = CGRect(x: x, y: 10, width: fb.frame.width, height: 32)
        fb.addTarget(self, action: #selector(filterTapped), for: .touchUpInside)
        sv.addSubview(fb)
        x += fb.frame.width + 8
        for (i, f) in filters.enumerated() {
            let b = UIButton(type: .system)
            b.setTitle(f.title + " ▾", for: .normal)
            b.setTitleColor(.white, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
            b.backgroundColor = .card
            b.layer.cornerRadius = 16
            b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
            b.sizeToFit()
            b.frame = CGRect(x: x, y: 10, width: b.frame.width, height: 32)
            b.tag = i
            b.addTarget(self, action: #selector(chipTapped(_:)), for: .touchUpInside)
            sv.addSubview(b)
            x += b.frame.width + 8
        }
        sv.contentSize = CGSize(width: x + 8, height: 52)
        return sv
    }

    @objc private func filterTapped() {
        let vc = FilterViewController(selection: FilterViewController.last)
        vc.onApply = { [weak self] sel in
            FilterViewController.last = sel
            let list = ListViewController(title: "Lọc: " + sel.summary, loaderFactory: { FilterSession.makeLoader(sel) })
            list.emptyText = "Không có phim nào khớp bộ lọc"
            self?.navigationController?.pushViewController(list, animated: true)
        }
        present(UINavigationController(rootViewController: vc), animated: true)
    }

    @objc private func chipTapped(_ sender: UIButton) {
        let f = filters[sender.tag]
        let ac = UIAlertController(title: f.title, message: nil, preferredStyle: .actionSheet)
        for (name, slug) in f.options {
            ac.addAction(UIAlertAction(title: name, style: .default) { [weak self] _ in
                self?.openList(title: name) { page in "films/\(f.route)/\(slug)?page=\(page)" }
            })
        }
        ac.addAction(UIAlertAction(title: "Huỷ", style: .cancel))
        ac.popoverPresentationController?.sourceView = sender
        ac.popoverPresentationController?.sourceRect = sender.bounds
        present(ac, animated: true)
    }

    private func openList(title: String, path: @escaping (Int) -> String) {
        navigationController?.pushViewController(ListViewController(title: title, path: path), animated: true)
    }

    @objc private func settingsChanged() { if isViewLoaded { load() } }

    @objc private func load() {
        statusText = "Đang tải…"
        for i in rows.indices {
            API.shared.films(rows[i].path) { [weak self] res, err in
                guard let self = self else { return }
                self.refreshControl?.endRefreshing()
                if let res = res {
                    self.rows[i].films = Array(res.items.prefix(20))
                } else if i == 0 {
                    self.statusText = "\(err ?? "Lỗi")\nKiểm tra địa chỉ API trong Cài đặt, kéo xuống để thử lại"
                }
                self.status.text = self.visible.isEmpty ? self.statusText : nil
                self.tableView.reloadData()
            }
        }
    }

    // MARK: search
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        let kw = (searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        searchBar.resignFirstResponder()
        guard !kw.isEmpty else { return }
        var cs = CharacterSet.urlQueryAllowed
        cs.remove(charactersIn: "&+=#?")
        let enc = kw.addingPercentEncoding(withAllowedCharacters: cs) ?? kw
        let vc = ListViewController(title: "Tìm: \(kw)") { page in "films/search?keyword=\(enc)&page=\(page)" }
        vc.emptyText = "Không tìm thấy phim"
        navigationController?.pushViewController(vc, animated: true)
    }

    // MARK: table
    override func tableView(_ tv: UITableView, numberOfRowsInSection section: Int) -> Int { visible.count }
    override func tableView(_ tv: UITableView, heightForRowAt ip: IndexPath) -> CGFloat { Metrics.rowHeight }
    override func tableView(_ tv: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let cell = tv.dequeueReusableCell(withIdentifier: CarouselCell.id, for: ip) as! CarouselCell
        let r = rows[visible[ip.row]]
        cell.configure(title: r.title, films: r.films)
        cell.onSelect = { [weak self] film in
            self?.navigationController?.pushViewController(DetailViewController(slug: film.slug), animated: true)
        }
        cell.onMore = { [weak self] in
            self?.openList(title: r.title) { page in "\(r.path)?page=\(page)" }
        }
        return cell
    }
}
