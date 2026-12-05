import UIKit

final class SettingsViewController: UITableViewController, UITextFieldDelegate, UIDocumentPickerDelegate {
    private var fields: [Int: UITextField] = [:]
    private var editBtns: [Int: UIButton] = [:]
    private var unlockedSections: Set<Int> = []

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .bg
        tableView.separatorColor = UIColor(white: 1, alpha: 0.1)
        tableView.keyboardDismissMode = .onDrag
    }

    private let headers = ["Nguồn phim (API)", "Truyền hình (link M3U)", "Hình ảnh", "Dữ liệu cá nhân"]
    private let footers = [
        "Địa chỉ gốc của API, mặc định \(Settings.defaultAPI). Bấm Sửa để đổi, bấm Cập nhật để lưu và áp dụng.",
        "Mặc định: \(Settings.defaultM3U). Bấm Sửa để đổi link khác, bấm Cập nhật để lưu và tải lại danh sách.",
        "Mặc định tắt vì nguồn trả ảnh PNG. iOS 12 không đọc được WebP, nếu poster không hiện thì bật mục này để đổi ảnh sang JPG qua dịch vụ wsrv.nl.",
        "Xuất ra file .json gồm lịch sử, yêu thích và tiến trình xem. Nhập file đó trên máy khác (hoặc sau khi cài lại app) để lấy lại."
    ]

    override func numberOfSections(in tv: UITableView) -> Int { 4 }
    override func tableView(_ tv: UITableView, numberOfRowsInSection s: Int) -> Int { s == 3 ? 2 : 1 }
    override func tableView(_ tv: UITableView, titleForHeaderInSection s: Int) -> String? { headers[s] }
    override func tableView(_ tv: UITableView, titleForFooterInSection s: Int) -> String? { footers[s] }
    override func tableView(_ tv: UITableView, willDisplayHeaderView view: UIView, forSection s: Int) {
        (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = .lightGray
    }
    override func tableView(_ tv: UITableView, willDisplayFooterView view: UIView, forSection s: Int) {
        (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = .gray
    }

    private func styleButton(_ b: UIButton, _ title: String, tag: Int, action: Selector) {
        b.setTitle(title, for: .normal)
        b.setTitleColor(.accent, for: .normal)
        b.setTitleColor(.gray, for: .disabled)
        b.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        b.backgroundColor = UIColor(white: 1, alpha: 0.08)
        b.layer.cornerRadius = 8
        b.contentEdgeInsets = UIEdgeInsets(top: 8, left: 20, bottom: 8, right: 20)
        b.tag = tag
        b.addTarget(self, action: action, for: .touchUpInside)
    }

    private func applyLock(_ s: Int) {
        guard let tf = fields[s] else { return }
        let on = unlockedSections.contains(s)
        tf.isEnabled = on
        tf.textColor = on ? .white : .lightGray
        tf.clearButtonMode = on ? .whileEditing : .never
        tf.backgroundColor = on ? UIColor(white: 1, alpha: 0.10) : .clear
        editBtns[s]?.isEnabled = !on
    }

    override func tableView(_ tv: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let c = UITableViewCell(style: .default, reuseIdentifier: nil)
        c.backgroundColor = .card
        c.selectionStyle = .none
        switch ip.section {
        case 0, 1:
            let s = ip.section
            let tf = UITextField()
            tf.tag = s
            tf.keyboardType = .URL
            tf.autocorrectionType = .no
            tf.autocapitalizationType = .none
            tf.returnKeyType = .done
            tf.delegate = self
            tf.layer.cornerRadius = 6
            tf.text = (s == 0) ? Settings.apiBase : Settings.m3uURL
            let ph: String = (s == 0) ? Settings.defaultAPI : Settings.defaultM3U
            tf.attributedPlaceholder = NSAttributedString(string: ph, attributes: [NSAttributedString.Key.foregroundColor: UIColor.gray])
            fields[s] = tf

            let edit = UIButton(type: .system)
            styleButton(edit, "Sửa", tag: s, action: #selector(editTapped(_:)))
            editBtns[s] = edit
            let upd = UIButton(type: .system)
            styleButton(upd, "Cập nhật", tag: s, action: #selector(updateTapped(_:)))
            let spacer = UIView()
            let rowItems: [UIView] = [edit, upd, spacer]
            let row = UIStackView(arrangedSubviews: rowItems)
            row.axis = .horizontal
            row.spacing = 10
            let colItems: [UIView] = [tf, row]
            let col = UIStackView(arrangedSubviews: colItems)
            col.axis = .vertical
            col.spacing = 10
            col.translatesAutoresizingMaskIntoConstraints = false
            c.contentView.addSubview(col)
            NSLayoutConstraint.activate([
                col.topAnchor.constraint(equalTo: c.contentView.topAnchor, constant: 12),
                col.bottomAnchor.constraint(equalTo: c.contentView.bottomAnchor, constant: -12),
                col.leadingAnchor.constraint(equalTo: c.contentView.leadingAnchor, constant: 16),
                col.trailingAnchor.constraint(equalTo: c.contentView.trailingAnchor, constant: -16),
                tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 32)
            ])
            applyLock(s)
        case 2:
            c.textLabel?.text = "Đổi ảnh sang JPG (wsrv.nl)"
            c.textLabel?.textColor = .white
            let sw = UISwitch()
            sw.isOn = Settings.imageProxy
            sw.onTintColor = .accent
            sw.addTarget(self, action: #selector(proxyChanged(_:)), for: .valueChanged)
            c.accessoryView = sw
        default:
            c.selectionStyle = .default
            let title: String = (ip.row == 0) ? "Xuất file log (lịch sử, yêu thích, tiến trình)" : "Nhập file log"
            c.textLabel?.text = title
            c.textLabel?.textColor = .accent
        }
        return c
    }

    // MARK: Sua / Cap nhat
    @objc private func editTapped(_ b: UIButton) {
        unlockedSections.insert(b.tag)
        applyLock(b.tag)
        fields[b.tag]?.becomeFirstResponder()
    }

    @objc private func updateTapped(_ b: UIButton) {
        let s = b.tag
        guard let tf = fields[s] else { return }
        let v = (tf.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if s == 0 { Settings.apiBase = v.isEmpty ? Settings.defaultAPI : v }
        else { Settings.m3uURL = v.isEmpty ? Settings.defaultM3U : v }
        tf.text = s == 0 ? Settings.apiBase : Settings.m3uURL
        tf.resignFirstResponder()
        unlockedSections.remove(s)
        applyLock(s)
        NotificationCenter.default.post(name: .settingsUpdated, object: nil)
    }

    @objc private func proxyChanged(_ sw: UISwitch) { Settings.imageProxy = sw.isOn }

    func textFieldShouldReturn(_ tf: UITextField) -> Bool { tf.resignFirstResponder(); return true }

    // MARK: Xuat / nhap log
    override func tableView(_ tv: UITableView, didSelectRowAt ip: IndexPath) {
        tv.deselectRow(at: ip, animated: true)
        guard ip.section == 3 else { return }
        if ip.row == 0 { exportLog(from: tv.cellForRow(at: ip)) } else { pickLog() }
    }

    private func alert(_ title: String, _ msg: String?) {
        let ac = UIAlertController(title: title, message: msg, preferredStyle: .alert)
        ac.addAction(UIAlertAction(title: "OK", style: .default))
        present(ac, animated: true)
    }

    private func exportLog(from cell: UIView?) {
        guard let data = Library.exportData() else { alert("Không xuất được dữ liệu", nil); return }
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmm"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("PhimLegacy-log-\(f.string(from: Date())).json")
        do { try data.write(to: url, options: .atomic) } catch { alert("Không ghi được file", error.localizedDescription); return }
        let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let pop = vc.popoverPresentationController, let cell = cell {
            pop.sourceView = cell
            pop.sourceRect = cell.bounds
        }
        present(vc, animated: true)
    }

    private func pickLog() {
        let p = UIDocumentPickerViewController(documentTypes: ["public.json", "public.text", "public.data"], in: .import)
        p.delegate = self
        present(p, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { alert("Không đọc được file", nil); return }
        let ac = UIAlertController(title: "Nhập file log",
                                   message: "Gộp: giữ dữ liệu hiện có và thêm dữ liệu từ file.\nThay thế: xóa dữ liệu hiện có, dùng đúng dữ liệu trong file.",
                                   preferredStyle: .alert)
        func run(_ replace: Bool) {
            if let r = Library.importData(data, replace: replace) {
                NotificationCenter.default.post(name: .settingsUpdated, object: nil)
                self.alert("Đã nhập xong", "Yêu thích: \(r.fav) · Lịch sử: \(r.hist) · Tiến trình: \(r.prog) phim")
            } else {
                self.alert("File không hợp lệ", "Đây không phải file log do Phim Legacy xuất ra.")
            }
        }
        ac.addAction(UIAlertAction(title: "Gộp", style: .default) { _ in run(false) })
        ac.addAction(UIAlertAction(title: "Thay thế", style: .destructive) { _ in run(true) })
        ac.addAction(UIAlertAction(title: "Hủy", style: .cancel))
        present(ac, animated: true)
    }
}
