import UIKit

/// Luoi poster: dung cho danh muc / the loai / tim kiem (co phan trang) va Theo doi (path = nil)
final class ListViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    typealias PageLoader = (Int, @escaping (PageResult?, String?) -> Void) -> Void
    private let factory: (() -> PageLoader)?
    private var loader: PageLoader?
    private(set) var films: [Film] = []
    private var page = 0
    private var totalPages = 1
    private var loading = false
    private var cv: UICollectionView!
    private let status = UILabel()
    var emptyText = "Không có phim"

    init(title: String, path: ((Int) -> String)?) {
        if let path = path {
            self.factory = { () -> PageLoader in
                return { page, done in API.shared.films(path(page), done) }
            }
        } else {
            self.factory = nil
        }
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    /// Nguon tuy bien (vd. loc nhieu thuoc tinh): factory duoc goi lai moi lan keo de tai lai
    init(title: String, loaderFactory: @escaping () -> PageLoader) {
        self.factory = loaderFactory
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .bg
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 12
        layout.minimumLineSpacing = 12
        layout.sectionInset = UIEdgeInsets(top: 12, left: 12, bottom: 20, right: 12)
        cv = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
        cv.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cv.backgroundColor = .clear
        cv.alwaysBounceVertical = true
        cv.dataSource = self
        cv.delegate = self
        cv.register(PosterCell.self, forCellWithReuseIdentifier: PosterCell.id)
        status.textColor = .lightGray
        status.textAlignment = .center
        status.numberOfLines = 0
        status.font = .systemFont(ofSize: 15)
        cv.backgroundView = status
        view.addSubview(cv)
        if factory != nil {
            loader = factory?()
            let rc = UIRefreshControl()
            rc.addTarget(self, action: #selector(refresh), for: .valueChanged)
            cv.refreshControl = rc
            status.text = "Đang tải…"
            loadNext()
        } else {
            updateStatus()
        }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        guard isViewLoaded else { return }   // tab chua mo thi cv chua tao -> tranh crash
        coordinator.animate(alongsideTransition: { [weak self] _ in self?.cv?.collectionViewLayout.invalidateLayout() }, completion: nil)
    }

    func setFilms(_ f: [Film]) {
        films = f
        if isViewLoaded { cv.reloadData(); updateStatus() }
    }

    private func updateStatus() { status.text = films.isEmpty ? (loading ? "Đang tải…" : emptyText) : nil }

    @objc private func refresh() {
        page = 0; totalPages = 1; films = []
        loader = factory?()
        cv.reloadData()
        cv.refreshControl?.endRefreshing()
        status.text = "Đang tải…"
        loadNext()
    }

    private func loadNext() {
        guard let loader = loader, !loading, page < totalPages else { return }
        loading = true
        let next = page + 1
        loader(next) { [weak self] res, err in
            guard let self = self else { return }
            self.loading = false
            if let res = res {
                self.page = next
                self.totalPages = max(res.total, 1)
                self.films += res.items
                self.cv.reloadData()
                self.updateStatus()
            } else if self.films.isEmpty {
                self.status.text = "\(err ?? "Lỗi tải dữ liệu")\nKéo xuống để thử lại"
            }
        }
    }

    func collectionView(_ c: UICollectionView, numberOfItemsInSection s: Int) -> Int { films.count }
    func collectionView(_ c: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let cell = c.dequeueReusableCell(withReuseIdentifier: PosterCell.id, for: ip) as! PosterCell
        cell.set(films[ip.item])
        return cell
    }
    func collectionView(_ c: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt ip: IndexPath) {
        if ip.item >= films.count - 6 { loadNext() }
    }
    func collectionView(_ c: UICollectionView, layout l: UICollectionViewLayout, sizeForItemAt ip: IndexPath) -> CGSize {
        let w = c.bounds.width
        let cols = max(3, Int(w / 120))
        let itemW = floor((w - 24 - 12 * CGFloat(cols - 1)) / CGFloat(cols))
        return CGSize(width: itemW, height: itemW * 1.5 + 40)
    }
    func collectionView(_ c: UICollectionView, didSelectItemAt ip: IndexPath) {
        navigationController?.pushViewController(DetailViewController(slug: films[ip.item].slug), animated: true)
    }
}
