import UIKit

// MARK: - Poster
final class PosterCell: UICollectionViewCell {
    static let id = "PosterCell"
    private let img = UIImageView()
    private let title = UILabel()
    private let badge = UILabel()
    private let watched = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        img.contentMode = .scaleAspectFill
        img.clipsToBounds = true
        img.layer.cornerRadius = 8
        img.backgroundColor = .card
        title.font = .systemFont(ofSize: 12, weight: .semibold)
        title.textColor = .white
        title.numberOfLines = 2
        badge.font = .systemFont(ofSize: 10, weight: .bold)
        badge.textColor = .black
        badge.backgroundColor = .accent
        badge.layer.cornerRadius = 4
        badge.clipsToBounds = true
        watched.font = .systemFont(ofSize: 10, weight: .bold)
        watched.textColor = .white
        watched.backgroundColor = UIColor(white: 0, alpha: 0.7)
        watched.textAlignment = .center
        watched.adjustsFontSizeToFitWidth = true
        watched.minimumScaleFactor = 0.6
        watched.layer.cornerRadius = 4
        watched.clipsToBounds = true
        for v in [img, title, badge, watched] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(v)
        }
        NSLayoutConstraint.activate([
            img.topAnchor.constraint(equalTo: contentView.topAnchor),
            img.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            img.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            img.heightAnchor.constraint(equalTo: img.widthAnchor, multiplier: 1.5),
            title.topAnchor.constraint(equalTo: img.bottomAnchor, constant: 4),
            title.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            title.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            badge.topAnchor.constraint(equalTo: img.topAnchor, constant: 4),
            badge.leadingAnchor.constraint(equalTo: img.leadingAnchor, constant: 4),
            badge.trailingAnchor.constraint(lessThanOrEqualTo: img.trailingAnchor, constant: -4),
            watched.leadingAnchor.constraint(equalTo: img.leadingAnchor, constant: 4),
            watched.trailingAnchor.constraint(equalTo: img.trailingAnchor, constant: -4),
            watched.bottomAnchor.constraint(equalTo: img.bottomAnchor, constant: -4),
            watched.heightAnchor.constraint(equalToConstant: 18)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func set(_ f: Film) {
        title.text = f.name
        badge.text = f.badge.isEmpty ? nil : " \(f.badge) "
        badge.isHidden = f.badge.isEmpty
        if let p = Library.progress(f.slug) {
            var t = Int(p.ep) != nil ? "Tập \(p.ep)" : p.ep
            if p.pos > 0 { t += " · " + formatTime(p.pos) }
            watched.text = t
            watched.isHidden = false
        } else {
            watched.isHidden = true
        }
        ImageLoader.shared.load(f.thumb, into: img)
    }
}

// MARK: - Carousel (hang poster cuon ngang tren trang chu)
final class CarouselCell: UITableViewCell, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    static let id = "CarouselCell"
    private let titleButton = UIButton(type: .system)
    private let cv: UICollectionView
    private var films: [Film] = []
    var onSelect: ((Film) -> Void)?
    var onMore: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 12
        layout.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        cv = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        titleButton.titleLabel?.font = .systemFont(ofSize: 20, weight: .bold)
        titleButton.setTitleColor(.white, for: .normal)
        titleButton.contentHorizontalAlignment = .left
        titleButton.addTarget(self, action: #selector(more), for: .touchUpInside)
        cv.backgroundColor = .clear
        cv.showsHorizontalScrollIndicator = false
        cv.dataSource = self
        cv.delegate = self
        cv.register(PosterCell.self, forCellWithReuseIdentifier: PosterCell.id)
        for v in [titleButton, cv] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(v)
        }
        NSLayoutConstraint.activate([
            titleButton.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            titleButton.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            titleButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            titleButton.heightAnchor.constraint(equalToConstant: 30),
            cv.topAnchor.constraint(equalTo: titleButton.bottomAnchor, constant: 6),
            cv.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cv.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cv.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func more() { onMore?() }

    func configure(title: String, films: [Film]) {
        titleButton.setTitle(title + "  ›", for: .normal)
        self.films = films
        cv.reloadData()
        cv.setContentOffset(.zero, animated: false)
    }

    func collectionView(_ c: UICollectionView, numberOfItemsInSection s: Int) -> Int { films.count }
    func collectionView(_ c: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let cell = c.dequeueReusableCell(withReuseIdentifier: PosterCell.id, for: ip) as! PosterCell
        cell.set(films[ip.item])
        return cell
    }
    func collectionView(_ c: UICollectionView, layout l: UICollectionViewLayout, sizeForItemAt ip: IndexPath) -> CGSize {
        CGSize(width: Metrics.carouselW, height: Metrics.carouselW * 1.5 + 40)
    }
    func collectionView(_ c: UICollectionView, didSelectItemAt ip: IndexPath) { onSelect?(films[ip.item]) }
}

// MARK: - Detail: thong tin
final class InfoCell: UITableViewCell {
    static let id = "InfoCell"
    private let poster = UIImageView()
    private let titleLabel = UILabel()
    private let metaLabel = UILabel()
    private let descLabel = UILabel()
    private let favButton = UIButton(type: .system)
    var onFav: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        poster.contentMode = .scaleAspectFill
        poster.clipsToBounds = true
        poster.layer.cornerRadius = 8
        poster.backgroundColor = .card
        titleLabel.font = .systemFont(ofSize: 20, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 0
        metaLabel.font = .systemFont(ofSize: 13)
        metaLabel.textColor = UIColor(white: 0.75, alpha: 1)
        metaLabel.numberOfLines = 0
        descLabel.font = .systemFont(ofSize: 14)
        descLabel.textColor = UIColor(white: 0.85, alpha: 1)
        descLabel.numberOfLines = 0
        favButton.setTitleColor(.accent, for: .normal)
        favButton.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        favButton.layer.borderColor = UIColor.accent.cgColor
        favButton.layer.borderWidth = 1
        favButton.layer.cornerRadius = 16
        favButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        favButton.addTarget(self, action: #selector(favTapped), for: .touchUpInside)
        for v in [poster, titleLabel, metaLabel, descLabel, favButton] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(v)
        }
        let g = contentView
        NSLayoutConstraint.activate([
            poster.topAnchor.constraint(equalTo: g.topAnchor, constant: 12),
            poster.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 16),
            poster.widthAnchor.constraint(equalToConstant: 110),
            poster.heightAnchor.constraint(equalToConstant: 165),
            titleLabel.topAnchor.constraint(equalTo: poster.topAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: poster.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -16),
            metaLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            metaLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            metaLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            favButton.topAnchor.constraint(equalTo: metaLabel.bottomAnchor, constant: 10),
            favButton.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            favButton.heightAnchor.constraint(equalToConstant: 32),
            descLabel.topAnchor.constraint(greaterThanOrEqualTo: poster.bottomAnchor, constant: 12),
            descLabel.topAnchor.constraint(greaterThanOrEqualTo: favButton.bottomAnchor, constant: 12),
            descLabel.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 16),
            descLabel.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -16),
            descLabel.bottomAnchor.constraint(equalTo: g.bottomAnchor, constant: -12)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func favTapped() { onFav?() }

    func configure(_ d: FilmDetail, isFav: Bool) {
        titleLabel.text = d.film.name
        metaLabel.text = d.info.joined(separator: "\n")
        descLabel.text = d.desc
        ImageLoader.shared.load(d.film.thumb, into: poster)
        setFav(isFav)
    }
    func setFav(_ on: Bool) {
        favButton.setTitle(on ? "★ Đang theo dõi" : "☆ Theo dõi", for: .normal)
    }
}

// MARK: - Detail: chon server
final class ServerCell: UITableViewCell {
    static let id = "ServerCell"
    private let seg = UISegmentedControl()
    var onChange: ((Int) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        seg.tintColor = .accent
        seg.translatesAutoresizingMaskIntoConstraints = false
        seg.addTarget(self, action: #selector(changed), for: .valueChanged)
        contentView.addSubview(seg)
        NSLayoutConstraint.activate([
            seg.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            seg.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            seg.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            seg.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func changed() { onChange?(seg.selectedSegmentIndex) }

    func configure(names: [String], selected: Int) {
        seg.removeAllSegments()
        for (i, n) in names.enumerated() { seg.insertSegment(withTitle: n, at: i, animated: false) }
        seg.selectedSegmentIndex = selected
    }
}

// MARK: - Detail: luoi tap phim
final class EpisodeCell: UICollectionViewCell {
    static let id = "EpisodeCell"
    private let label = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = .card
        contentView.layer.cornerRadius = 8
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textColor = .white
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        label.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),
            label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
    func set(_ text: String, watched: Bool = false) {
        label.text = text
        contentView.backgroundColor = watched ? .accent : .card
        label.textColor = watched ? .black : .white
    }
}

final class EpisodeGridCell: UITableViewCell, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    static let id = "EpisodeGridCell"
    private let cv: UICollectionView
    private var episodes: [Episode] = []
    private var current: String?
    private var width: CGFloat = 320
    var onSelect: ((Episode) -> Void)?

    static func metrics(width: CGFloat, count: Int) -> (itemW: CGFloat, height: CGFloat) {
        let avail = width - 32
        let cols = max(3, Int(avail / 82))
        let itemW = floor((avail - 8 * CGFloat(cols - 1)) / CGFloat(cols))
        let rows = Int(ceil(Double(count) / Double(cols)))
        return (itemW, CGFloat(rows) * 44 + CGFloat(max(rows - 1, 0)) * 8 + 24)
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8
        cv = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        cv.backgroundColor = .clear
        cv.isScrollEnabled = false
        cv.dataSource = self
        cv.delegate = self
        cv.register(EpisodeCell.self, forCellWithReuseIdentifier: EpisodeCell.id)
        cv.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(cv)
        NSLayoutConstraint.activate([
            cv.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            cv.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            cv.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            cv.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ eps: [Episode], width: CGFloat, current: String? = nil) {
        episodes = eps
        self.current = current
        self.width = width
        cv.reloadData()
    }

    func collectionView(_ c: UICollectionView, numberOfItemsInSection s: Int) -> Int { episodes.count }
    func collectionView(_ c: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let cell = c.dequeueReusableCell(withReuseIdentifier: EpisodeCell.id, for: ip) as! EpisodeCell
        let n = episodes[ip.item].name
        cell.set(Int(n) != nil ? "Tập \(n)" : n, watched: n == current)
        return cell
    }
    func collectionView(_ c: UICollectionView, layout l: UICollectionViewLayout, sizeForItemAt ip: IndexPath) -> CGSize {
        CGSize(width: EpisodeGridCell.metrics(width: width, count: episodes.count).itemW, height: 44)
    }
    func collectionView(_ c: UICollectionView, didSelectItemAt ip: IndexPath) { onSelect?(episodes[ip.item]) }
}
