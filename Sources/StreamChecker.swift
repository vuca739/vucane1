import Foundation

/// Kiem tra kenh TV con song khong: tai 1 doan dau cua link (toi da 8 kenh cung luc, timeout 8 giay).
/// Link .m3u8: phai tra ve noi dung bat dau bang #EXTM3U. Link khac: chi can server tra ma 2xx.
/// Luu y: chi kiem tra "link phat / playlist co phan hoi", khong kiem tra tung doan video ben trong.
final class StreamChecker: NSObject, URLSessionDataDelegate {
    enum State { case ok, bad }
    static let shared = StreamChecker()

    private(set) var results: [String: State] = [:]
    var onResult: ((String) -> Void)?

    private var pending: [String] = []
    private var queued = Set<String>()
    private var running = 0
    private let maxRunning = 8
    private var session: URLSession!

    private struct Job { var url: String; var body = Data(); var isM3U8 = false }
    private var jobs: [Int: Job] = [:]

    override init() {
        super.init()
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 15
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: .main)
    }

    func state(_ url: String) -> State? { results[url] }

    func enqueue(_ url: String) {
        if results[url] != nil || queued.contains(url) { return }
        queued.insert(url)
        pending.append(url)
        pump()
    }

    /// Bo cac kenh dang cho (cac kenh dang kiem tra do se chay not)
    func cancelPending() {
        for u in pending { queued.remove(u) }
        pending.removeAll()
    }

    private func pump() {
        while running < maxRunning, !pending.isEmpty {
            let u = pending.removeFirst()
            start(u)
        }
    }

    private func start(_ u: String) {
        guard let url = URL(string: u), let scheme = url.scheme, scheme.hasPrefix("http") else {
            queued.remove(u); results[u] = .bad; onResult?(u); return
        }
        running += 1
        var req = URLRequest(url: url)
        req.setValue("bytes=0-2047", forHTTPHeaderField: "Range")
        req.setValue("AppleCoreMedia/1.0.0.16F6 (iPad; U; CPU OS 12_5 like Mac OS X; en_us)", forHTTPHeaderField: "User-Agent")
        let t = session.dataTask(with: req)
        jobs[t.taskIdentifier] = Job(url: u)
        t.resume()
    }

    private func finish(_ task: URLSessionTask, _ st: State) {
        guard let job = jobs.removeValue(forKey: task.taskIdentifier) else { return }
        running -= 1
        queued.remove(job.url)
        results[job.url] = st
        task.cancel()
        onResult?(job.url)
        pump()
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard var job = jobs[dataTask.taskIdentifier] else { completionHandler(.cancel); return }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 200
        if !(200...299).contains(code) {
            completionHandler(.cancel)
            finish(dataTask, .bad)
            return
        }
        let ct = (response.mimeType ?? "").lowercased()
        job.isM3U8 = job.url.lowercased().contains(".m3u8") || ct.contains("mpegurl")
        jobs[dataTask.taskIdentifier] = job
        if job.isM3U8 {
            completionHandler(.allow)
        } else {
            completionHandler(.cancel)
            finish(dataTask, .ok)
        }
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard var job = jobs[dataTask.taskIdentifier] else { return }
        job.body.append(data)
        jobs[dataTask.taskIdentifier] = job
        let head = String(data: job.body.prefix(2048), encoding: .utf8) ?? String(data: job.body.prefix(2048), encoding: .isoLatin1) ?? ""
        if head.contains("#EXTM3U") { finish(dataTask, .ok) }
        else if job.body.count >= 2048 { finish(dataTask, .bad) }
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let job = jobs[task.taskIdentifier] else { return }   // da ket luan truoc do
        let head = String(data: job.body.prefix(2048), encoding: .utf8) ?? String(data: job.body.prefix(2048), encoding: .isoLatin1) ?? ""
        finish(task, (error == nil && head.contains("#EXTM3U")) ? .ok : .bad)
    }
}
