import UIKit

final class SettingsViewController: UITableViewController, UITextFieldDelegate, UIDocumentPickerDelegate {
    private var pickingFolder = false
    private var fields: [Int: UITextField] = [:]
    private var editBtns: [Int: UIButton] = [:]
    private var unlockedSections: Set<Int> = []

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .bg
        tableView.separatorColor = UIColor(white: 1, alpha: 0.1)
        tableView.keyboardDismissMode = .onDrag
    }

    private let headers = ["Nguồn phim (API)", "Truyền hình (link M3U)", "Hình ảnh", "Dữ liệu cá nhân", "Bỏ qua OST (Opening)"]
    private let footers = [
        "Địa chỉ gốc của API, mặc định \(Settings.defaultAPI). Bấm Sửa để đổi, bấm Cập nhật để lưu và áp dụng.",
        "Mặc định: \(Settings.defaultM3U). Bấm Sửa để đổi link khác, bấm Cập nhật để lưu và tải lại danh sách.",
        "Mặc định tắt vì nguồn trả ảnh PNG. iOS 12 không đọc được WebP, nếu poster không hiện thì bật mục này để đổi ảnh sang JPG qua dịch vụ wsrv.nl.",
        "App tự sao lưu mỗi khi bạn thoát ra màn hình chính: vào Keychain, vào thư mục PhimLegacy-log trong app Tệp (Trên iPad/iPhone > Phim Legacy), và vào thư mục bạn chọn ở đây. iOS không cho app chạy lệnh khi gỡ cài đặt hay tự quét bộ nhớ, nên hãy chọn 1 thư mục (ví dụ tạo thư mục PhimLegacy-log trong Tệp): sau khi cài lại, chọn lại đúng thư mục đó là app tự quét và nạp log.",
        "Bật tự động để app tua qua đoạn mở đầu ngay khi phát bằng AVPlayer. Thời lượng mặc định 90 giây; có thể đổi theo độ dài Opening của phim. Nút Bỏ qua OST vẫn xuất hiện khi phát để tua thủ công."
    ]

    override func numberOfSections(in tv: UITableView) -> Int { 5 }
    override func tableView(_ tv: UITableView, numberOfRowsInSection s: Int) -> Int { s == 3 ? 5 : (s == 4 ? 2 : 1) }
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
        let c = UITableViewCell(style: ip.section >= 3 ? .subtitle : .default, reuseIdentifier: nil)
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
        case 3:
            c.selectionStyle = .default
            let titles = ["Xuất file log (lịch sử, yêu thích, tiến trình)", "Nhập file log",
                          "Thư mục sao lưu tự động", "Sao lưu ngay", "Tự động sao lưu"]
            c.textLabel?.text = titles[ip.row]
            c.textLabel?.textColor = .accent
            c.detailTextLabel?.textColor = .gray
            if ip.row == 2 {
                c.detailTextLabel?.text = Backup.externalFolderName.map { "Đang dùng: " + $0 + " (bấm để đổi / quét lại)" } ?? "Chưa chọn (bấm, mở thư mục muốn dùng rồi bấm Lưu)"
            } else if ip.row == 3 {
                c.detailTextLabel?.text = "Ghi ngay ra Keychain, app Tệp và thư mục đã chọn"
            } else if ip.row == 4 {
                c.selectionStyle = .none
                c.textLabel?.textColor = .white
                let sw = UISwitch()
                sw.isOn = Backup.autoEnabled
                sw.onTintColor = .accent
                sw.addTarget(self, action: #selector(autoBackupChanged(_:)), for: .valueChanged)
                c.accessoryView = sw
            }
        case 4:
            c.selectionStyle = ip.row == 0 ? .none : .default
            c.textLabel?.textColor = .white
            c.detailTextLabel?.textColor = .gray
            if ip.row == 0 {
                c.textLabel?.text = "Tự động bỏ qua OST"
                c.detailTextLabel?.text = "Tua qua Opening ngay khi bắt đầu phát"
                let sw = UISwitch()
                sw.isOn = Settings.autoSkipOST
                sw.onTintColor = .accent
                sw.addTarget(self, action: #selector(autoSkipOSTChanged(_:)), for: .valueChanged)
                c.accessoryView = sw
            } else {
                c.textLabel?.text = "Thời lượng OST"
                c.detailTextLabel?.text = "\(Int(Settings.ostDuration)) giây · Bấm để thay đổi"
                c.accessoryType = .disclosureIndicator
            }
        default:
            break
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

    @objc private func autoBackupChanged(_ sw: UISwitch) { Backup.autoEnabled = sw.isOn }

    @objc private func autoSkipOSTChanged(_ sw: UISwitch) {
        Settings.autoSkipOST = sw.isOn
    }

    private func chooseOSTDuration() {
        let ac = UIAlertController(title: "Thời lượng OST", message: "Chọn mốc kết thúc Opening để tua đến.", preferredStyle: .actionSheet)
        for seconds in [45, 60, 75, 90, 105, 120, 150, 180, 240, 300] {
            ac.addAction(UIAlertAction(title: "\(seconds) giây", style: .default) { _ in
                Settings.ostDuration = Double(seconds)
                self.tableView.reloadRows(at: [IndexPath(row: 1, section: 4)], with: .none)
            })
        }
        ac.addAction(UIAlertAction(title: "Hủy", style: .cancel))
        if let pop = ac.popoverPresentationController {
            pop.sourceView = tableView
            pop.sourceRect = tableView.rectForRow(at: IndexPath(row: 1, section: 4))
        }
        present(ac, animated: true)
    }

    @objc private func proxyChanged(_ sw: UISwitch) { Settings.imageProxy = sw.isOn }

    func textFieldShouldReturn(_ tf: UITextField) -> Bool { tf.resignFirstResponder(); return true }

    // MARK: Xuat / nhap log
    override func tableView(_ tv: UITableView, didSelectRowAt ip: IndexPath) {
        tv.deselectRow(at: ip, animated: true)
        if ip.section == 4 {
            if ip.row == 1 { chooseOSTDuration() }
            return
        }
        guard ip.section == 3 else { return }
        switch ip.row {
        case 0: exportLog(from: tv.cellForRow(at: ip))
        case 1: pickLog()
        case 2: pickFolder()
        case 4: break
        default:
            Backup.saveAll(force: true) { [weak self] in
                self?.alert("Đã sao lưu", "File PhimLegacy-log.json nằm ở: app Tệp → Trên iPad → Phim Legacy → PhimLegacy-log." + (Backup.externalFolderName != nil ? "\nĐồng thời đã ghi vào thư mục bạn chọn." : ""))
            }
        }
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

    private func pickFolder() {
        // Chon thu muc bang cach "Luu" file log vao do: mo thu muc muon dung roi bam nut Luu / Di chuyen o goc tren
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(Backup.fileName)
        let data = Library.exportData() ?? Data("{}".utf8)
        guard (try? data.write(to: tmp, options: .atomic)) != nil else { alert("Không tạo được file", nil); return }
        pickingFolder = true
        let p = UIDocumentPickerViewController(url: tmp, in: .exportToService)
        p.delegate = self
        present(p, animated: true)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { pickingFolder = false }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        if pickingFolder {
            pickingFolder = false
            Backup.setExternalFile(url)
            tableView.reloadSections(IndexSet(integer: 3), with: .none)
            Backup.saveAll { [weak self] in
                self?.alert("Đã chọn thư mục sao lưu", "Từ giờ app tự ghi file " + url.lastPathComponent + " vào thư mục này mỗi khi thoát app.\nSau khi cài lại app, dùng \"Nhập file log\" và chọn file đó để nạp lại.")
            }
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { alert("Không đọc được file", nil); return }
        confirmImport(data, title: "Nhập file log") { Backup.saveAll() }
    }

    private func confirmImport(_ data: Data, title: String, done: @escaping () -> Void) {
        let ac = UIAlertController(title: title,
                                   message: "Gộp: giữ dữ liệu hiện có và thêm dữ liệu từ file.\nThay thế: xóa dữ liệu hiện có, dùng đúng dữ liệu trong file.",
                                   preferredStyle: .alert)
        func run(_ replace: Bool) {
            if let r = Library.importData(data, replace: replace) {
                NotificationCenter.default.post(name: .settingsUpdated, object: nil)
                self.alert("Đã nhập xong", "Yêu thích: \(r.fav) · Lịch sử: \(r.hist) · Tiến trình: \(r.prog) phim")
                done()
            } else {
                self.alert("File không hợp lệ", "Đây không phải file log do Phim Legacy xuất ra.")
            }
        }
        ac.addAction(UIAlertAction(title: "Gộp", style: .default) { _ in run(false) })
        ac.addAction(UIAlertAction(title: "Thay thế", style: .destructive) { _ in run(true) })
        ac.addAction(UIAlertAction(title: "Bỏ qua", style: .cancel) { _ in done() })
        present(ac, animated: true)
    }
}
