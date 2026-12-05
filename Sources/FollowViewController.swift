import UIKit

final class FollowViewController: UIViewController {
    private let seg = UISegmentedControl(items: ["Yêu thích", "Lịch sử"])
    private let list = ListViewController(title: "", path: nil)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .bg
        seg.selectedSegmentIndex = 0
        seg.tintColor = .accent
        seg.addTarget(self, action: #selector(refresh), for: .valueChanged)
        navigationItem.titleView = seg
        addChild(list)
        list.view.frame = view.bounds
        list.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(list.view)
        list.didMove(toParent: self)
        list.emptyText = "Chưa có phim nào"
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refresh()
    }

    @objc private func refresh() {
        list.setFilms(Library.films(seg.selectedSegmentIndex == 0 ? "fav" : "hist"))
    }
}
