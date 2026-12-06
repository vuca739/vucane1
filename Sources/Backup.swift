import UIKit
import Security

/// Sao luu tu dong lich su / yeu thich / tien trinh xem.
/// iOS khong cho app chay code luc go cai dat va cung khong cho quet toan bo bo nho trong, nen app:
///  1) tu ghi ban sao luu moi khi chuyen nen / thoat app, vao 3 noi:
///     - Keychain (thuong con nguyen sau khi go app, tu khoi phuc khi cai lai),
///     - Documents/PhimLegacy-log (xem duoc trong app Tep > Tren iPad/iPhone > Phim Legacy),
///     - thu muc ngoai do nguoi dung chon (con nguyen ca khi go app),
///  2) khi mo app ma chua co du lieu: tu nap lai tu cac ban sao luu tren.
enum Backup {
    static let folderName = "PhimLegacy-log"
    static let fileName = "PhimLegacy-log.json"
    private static let service = "PhimLegacy-log"
    private static let bookmarkKey = "backupFolderBookmark"

    /// Cong tac "tu dong sao luu" (mac dinh bat). Tat -> khong ghi gi khi roi app / dinh ky
    static var autoEnabled: Bool {
        get { (UserDefaults.standard.object(forKey: "autoBackup") as? Bool) ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "autoBackup") }
    }

    // MARK: Ghi
    /// external = false khi app dang o nen: ghi vao thu muc ngoai (iCloud/Tep) luc o nen co the bi treo va iOS giet app
    static func saveAll(external: Bool = true, force: Bool = false, then: (() -> Void)? = nil) {
        guard force || Library.hasData, let data = Library.exportData() else { then?(); return }
        DispatchQueue.global(qos: .utility).async {
            saveKeychain(data)
            saveDocuments(data)
            if external { saveExternal(data) }
            DispatchQueue.main.async { then?() }
        }
    }

    private static var timer: Timer?
    private static var lastExternal: Data?
    /// Khi app dang mo: moi 45 giay, neu du lieu doi thi ghi ra thu muc ngoai (an toan, khong phai luc o nen)
    static func startAutoSave() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 45, repeats: true) { _ in
            guard Library.hasData, let d = Library.exportData(), d != lastExternal else { return }
            lastExternal = d
            saveAll()
        }
    }
    static func stopAutoSave() { timer?.invalidate(); timer = nil }

    // MARK: Keychain
    private static func keychainQuery() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "backup"]
    }
    private static func saveKeychain(_ data: Data) {
        let q = keychainQuery()
        SecItemDelete(q as CFDictionary)
        var add = q
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
    private static func loadKeychain() -> Data? {
        var q = keychainQuery()
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    // MARK: Documents (hien trong app Tep)
    static var documentsFile: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(folderName, isDirectory: true).appendingPathComponent(fileName)
    }
    private static func saveDocuments(_ data: Data) {
        let f = documentsFile
        try? FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: f, options: .atomic)
    }

    // MARK: Thu muc ngoai (nguoi dung chon 1 lan)
    static func setExternalFolder(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        if let b = try? url.bookmarkData() { UserDefaults.standard.set(b, forKey: bookmarkKey) }
    }
    static func resolveFolder() -> URL? {
        guard let b = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: b, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let nb = try? url.bookmarkData() { UserDefaults.standard.set(nb, forKey: bookmarkKey) }
        return url
    }
    /// Nguoi dung chon thu muc bang cach "Luu" 1 file log vao do (iOS cu khong co nut chon thu muc) -> nho file do
    static func setExternalFile(_ url: URL) { setExternalFolder(url) }
    private static func isLogFile(_ u: URL) -> Bool { u.pathExtension.lowercased() == "json" }
    static var externalFolderName: String? {
        guard let u = resolveFolder() else { return nil }
        return isLogFile(u) ? u.deletingLastPathComponent().lastPathComponent : u.lastPathComponent
    }

    private static func saveExternal(_ data: Data) {
        guard let folder = resolveFolder() else { return }
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        if isLogFile(folder) {
            if (try? data.write(to: folder, options: .atomic)) == nil { try? data.write(to: folder) }
            return
        }
        let dir = folder.lastPathComponent == folderName ? folder : folder.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = dir.appendingPathComponent(fileName)
        if (try? data.write(to: f, options: .atomic)) == nil { try? data.write(to: f) }
    }

    /// Quet thu muc (va thu muc con PhimLegacy-log) tim file .json log hop le, moi nhat truoc
    static func newestLog(in folder: URL) -> (data: Data, name: String)? {
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        var files: [(url: URL, date: Date)] = []
        for dir in [folder, folder.appendingPathComponent(folderName, isDirectory: true)] {
            guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else { continue }
            for u in items where u.pathExtension.lowercased() == "json" {
                let d = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                files.append((u, d))
            }
        }
        files.sort { $0.date > $1.date }
        for f in files {
            if let d = try? Data(contentsOf: f.url), Library.isValidLog(d) { return (d, f.url.lastPathComponent) }
        }
        return nil
    }

    // MARK: Khoi phuc khi mo app ma chua co du lieu
    /// Tra ve ten nguon da khoi phuc (de bao cho nguoi dung), nil neu khong co gi.
    static func restoreIfEmpty() -> String? {
        if Library.hasData { return nil }
        if let d = loadKeychain(), Library.importData(d, replace: true) != nil { return "Keychain" }
        if let d = try? Data(contentsOf: documentsFile), Library.isValidLog(d), Library.importData(d, replace: true) != nil {
            return "thư mục Phim Legacy trong app Tệp"
        }
        if let f = resolveFolder(), isLogFile(f) {
            let ok = f.startAccessingSecurityScopedResource()
            defer { if ok { f.stopAccessingSecurityScopedResource() } }
            if let d = try? Data(contentsOf: f), Library.isValidLog(d), Library.importData(d, replace: true) != nil { return "thư mục sao lưu" }
        }
        if let folder = resolveFolder(), !isLogFile(folder), let found = newestLog(in: folder), Library.importData(found.data, replace: true) != nil {
            return "thư mục sao lưu (\(found.name))"
        }
        return nil
    }
}
