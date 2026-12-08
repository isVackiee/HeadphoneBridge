import Cocoa

/// 异步写日志到 ~/Library/Logs/HeadphoneBridge.log，超过 1MB 轮转一次
final class Logger {
    static let shared = Logger()
    let logURL: URL
    private let queue = DispatchQueue(label: "hb.log", qos: .utility)
    private var handle: FileHandle?
    private let maxBytes: UInt64 = 1_000_000

    private init() {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs", isDirectory: true)
        logURL = dir.appendingPathComponent("HeadphoneBridge.log")
        let fm = FileManager.default
        if let attrs = try? fm.attributesOfItem(atPath: logURL.path),
           let size = attrs[.size] as? UInt64, size > maxBytes {
            let old = dir.appendingPathComponent("HeadphoneBridge.1.log")
            try? fm.removeItem(at: old)
            try? fm.moveItem(at: logURL, to: old)
        }
        if !fm.fileExists(atPath: logURL.path) {
            fm.createFile(atPath: logURL.path, contents: nil)
        }
        handle = FileHandle(forWritingAtPath: logURL.path)
        _ = handle?.seekToEndOfFile()
    }

    func log(_ s: String) {
        let line = "\(Self.stamp()) \(s)\n"
        let h = handle
        queue.async { h?.write(Data(line.utf8)) }
    }

    private static func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f.string(from: Date())
    }
}
