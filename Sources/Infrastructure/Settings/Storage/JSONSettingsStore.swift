import Foundation

/// Thread-safe JSON file I/O primitive for settings storage.
/// Supports dot-notation keys for nested access (e.g., "app.themeMode").
/// Preserves unknown keys on write (OCP-compliant).
///
/// File location: `~/.aybar/settings.json` (default)
public final class JSONSettingsStore: @unchecked Sendable {

    /// Shared instance using the default file path
    public static let shared = JSONSettingsStore()

    public let fileURL: URL
    private let lock = NSLock()
    /// The file as last parsed, good while it is still that file: views and
    /// start-up ask for one key at a time, and the file can be edited by hand
    private var parsed: (stamp: FileStamp, settings: [String: Any])?

    /// Creates a store backed by a JSON file.
    /// - Parameter fileURL: Path to settings file. Defaults to `~/.aybar/settings.json`.
    public init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
    }

    // MARK: - Public API

    /// Reads a value for the given key path (dot-notation supported).
    /// Returns nil if key doesn't exist, file is missing, or type doesn't match.
    public func read<T>(key: String) -> T? {
        let dict = readFile()
        return resolveRead(dict: dict, keyPath: key.split(separator: ".").map(String.init)) as? T
    }

    /// Writes a value for the given key path (dot-notation supported).
    /// Pass nil to remove the key. Creates the file and parent directories if needed.
    public func write(value: Any?, key: String) {
        lock.lock()
        defer { lock.unlock() }

        var dict = readFileUnsafe()
        let parts = key.split(separator: ".").map(String.init)
        resolveWrite(dict: &dict, keyPath: parts, value: value)
        writeFile(dict)
    }

    /// Returns the full settings dictionary (for migration/debugging).
    public func readAll() -> [String: Any] {
        readFile()
    }

    // MARK: - Default Path

    public static func defaultFileURL() -> URL {
        #if DEBUG
        // pictures are drawn with settings of their own, and the real home: one
        // without a login keychain makes macOS ask to reset it
        if let path = ProcessInfo.processInfo.environment["AYBAR_SETTINGS_FILE"] { return URL(fileURLWithPath: path) }
        #endif
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".aybar/settings.json")
    }

    // MARK: - File I/O

    private func readFile() -> [String: Any] {
        lock.lock()
        defer { lock.unlock() }
        return readFileUnsafe()
    }

    /// Must be called while holding the lock.
    private func readFileUnsafe() -> [String: Any] {
        // taken before the read: a change in between shows as another stamp next time
        guard let stamp = FileStamp(of: fileURL) else {
            parsed = nil
            return [:]
        }
        if let parsed, parsed.stamp == stamp { return parsed.settings }
        guard let data = try? Data(contentsOf: fileURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            parsed = nil
            return [:]
        }
        parsed = (stamp, json)
        return json
    }

    /// What changes when a file is written, in place or by replacing it
    private struct FileStamp: Equatable {
        let device: dev_t
        let file: ino_t
        let size: off_t
        let written: [Int]
        /// Moves with every write, also one that puts the old date back
        let changed: [Int]

        init?(of url: URL) {
            var info = stat()
            guard stat(url.path, &info) == 0 else { return nil }
            (device, file, size) = (info.st_dev, info.st_ino, info.st_size)
            written = [info.st_mtimespec.tv_sec, info.st_mtimespec.tv_nsec]
            changed = [info.st_ctimespec.tv_sec, info.st_ctimespec.tv_nsec]
        }
    }

    /// Must be called while holding the lock.
    private func writeFile(_ dict: [String: Any]) {
        let parentDir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)

        if let data = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: fileURL, options: .atomic)
            parsed = nil
        }
    }

    // MARK: - Key Path Resolution

    private func resolveRead(dict: [String: Any], keyPath: [String]) -> Any? {
        guard let first = keyPath.first else { return nil }

        if keyPath.count == 1 {
            return dict[first]
        }

        guard let nested = dict[first] as? [String: Any] else { return nil }
        return resolveRead(dict: nested, keyPath: Array(keyPath.dropFirst()))
    }

    private func resolveWrite(dict: inout [String: Any], keyPath: [String], value: Any?) {
        guard let first = keyPath.first else { return }

        if keyPath.count == 1 {
            if let value = value {
                dict[first] = value
            } else {
                dict.removeValue(forKey: first)
            }
            return
        }

        var nested = (dict[first] as? [String: Any]) ?? [:]
        resolveWrite(dict: &nested, keyPath: Array(keyPath.dropFirst()), value: value)
        dict[first] = nested
    }
}
