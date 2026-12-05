import UIKit

final class SettingsViewController: UITableViewController, UITextFieldDelegate {
    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .bg
        tableView.separatorColor = UIColor(white: 1, alpha: 0.1)
        tableView.keyboardDismissMode = .onDrag
    }

    private let headers = ["Nguồn phim (API)", "Truyền hình (link M3U)", "Hình ảnh"]
    private let footers = [
        "Địa chỉ gốc của API, mặc định \(Settings.defaultAPI). Đổi ở đây nếu nguồn đổi tên miền.",
        "Dán link danh sách phát M3U/M3U8 của bạn. Kéo xuống ở tab Truyền hình để tải lại.",
        "Mặc định tắt vì nguồn trả ảnh PNG. iOS 12 không đọc được WebP, nếu poster không hiện thì bật mục này để đổi ảnh sang JPG qua dịch vụ wsrv.nl."
    ]

    override func numberOfSections(in tv: UITableView) -> Int { 3 }
    override func tableView(_ tv: UITableView, numberOfRowsInSection s: Int) -> Int { 1 }
    override func tableView(_ tv: UITableView, titleForHeaderInSection s: Int) -> String? { headers[s] }
    override func tableView(_ tv: UITableView, titleForFooterInSection s: Int) -> String? { footers[s] }
    override func tableView(_ tv: UITableView, willDisplayHeaderView view: UIView, forSection s: Int) {
        (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = .lightGray
    }
    override func tableView(_ tv: UITableView, willDisplayFooterView view: UIView, forSection s: Int) {
        (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = .gray
    }

    override func tableView(_ tv: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let c = UITableViewCell(style: .default, reuseIdentifier: nil)
        c.backgroundColor = .card
        c.selectionStyle = .none
        if ip.section < 2 {
            let tf = UITextField()
            tf.tag = ip.section
            tf.textColor = .white
            tf.keyboardType = .URL
            tf.autocorrectionType = .no
            tf.autocapitalizationType = .none
            tf.clearButtonMode = .whileEditing
            tf.returnKeyType = .done
            tf.delegate = self
            tf.text = ip.section == 0 ? Settings.apiBase : Settings.m3uURL
            tf.attributedPlaceholder = NSAttributedString(
                string: ip.section == 0 ? Settings.defaultAPI : "https://…/playlist.m3u",
                attributes: [.foregroundColor: UIColor.gray])
            tf.addTarget(self, action: #selector(saved(_:)), for: .editingDidEnd)
            tf.translatesAutoresizingMaskIntoConstraints = false
            c.contentView.addSubview(tf)
            NSLayoutConstraint.activate([
                tf.topAnchor.constraint(equalTo: c.contentView.topAnchor, constant: 12),
                tf.bottomAnchor.constraint(equalTo: c.contentView.bottomAnchor, constant: -12),
                tf.leadingAnchor.constraint(equalTo: c.contentView.leadingAnchor, constant: 16),
                tf.trailingAnchor.constraint(equalTo: c.contentView.trailingAnchor, constant: -16)
            ])
        } else {
            c.textLabel?.text = "Đổi ảnh sang JPG (wsrv.nl)"
            c.textLabel?.textColor = .white
            let sw = UISwitch()
            sw.isOn = Settings.imageProxy
            sw.onTintColor = .accent
            sw.addTarget(self, action: #selector(proxyChanged(_:)), for: .valueChanged)
            c.accessoryView = sw
        }
        return c
    }

    @objc private func saved(_ tf: UITextField) {
        let v = (tf.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if tf.tag == 0 { Settings.apiBase = v.isEmpty ? Settings.defaultAPI : v }
        else { Settings.m3uURL = v }
    }
    @objc private func proxyChanged(_ sw: UISwitch) { Settings.imageProxy = sw.isOn }

    func textFieldShouldReturn(_ tf: UITextField) -> Bool { tf.resignFirstResponder(); return true }
}
