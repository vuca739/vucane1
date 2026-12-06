import UIKit

/// Ghi lai nguyen nhan crash vao Documents/PhimLegacy-crash.txt (xem duoc trong app Tep) va bao lai o lan mo sau.
enum CrashLog {
    static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("PhimLegacy-crash.txt")
    }
    private static var path: UnsafeMutablePointer<CChar>?

    static func install() {
        path = strdup(fileURL.path)
        NSSetUncaughtExceptionHandler { e in
            let text = "NSException: \(e.name.rawValue)\n\(e.reason ?? "")\n" + e.callStackSymbols.joined(separator: "\n")
            CrashLog.write(text)
        }
        for sig in [SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE] {
            signal(sig) { s in
                let text = "Signal \(s)\n" + Thread.callStackSymbols.joined(separator: "\n")
                CrashLog.write(text)
                signal(s, SIG_DFL)
                raise(s)
            }
        }
    }

    fileprivate static func write(_ text: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        let full = "[\(stamp)] state=\(UserDefaults.standard.string(forKey: "lifecycleState") ?? "?")\n" + text + "\n"
        try? full.write(to: fileURL, atomically: true, encoding: .utf8)
    }

    /// Doc va xoa log crash lan truoc (neu co)
    static func takePrevious() -> String? {
        guard let s = try? String(contentsOf: fileURL, encoding: .utf8), !s.isEmpty else { return nil }
        let archive = fileURL.deletingLastPathComponent().appendingPathComponent("PhimLegacy-crash-last.txt")
        try? FileManager.default.removeItem(at: archive)
        try? FileManager.default.moveItem(at: fileURL, to: archive)
        return s
    }
}
