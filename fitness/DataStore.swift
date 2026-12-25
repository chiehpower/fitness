import Foundation

/// 將資料以 JSON 檔存放於磁碟；首次讀取時自動沿用舊版 UserDefaults 的資料。
final class DataStore {
    enum LoadResult<Value> {
        case value(Value)
        case missing
        /// 內容損毀。原始資料已保留，可以安全寫入新資料。
        case corrupted
        /// 檔案存在但目前讀不到。為避免覆蓋，後續寫入會被拒絕。
        case unreadable
    }

    private let directory: URL
    private let defaults: UserDefaults
    private var blockedKeys: Set<String> = []

    init(directory: URL, defaults: UserDefaults) {
        self.directory = directory
        self.defaults = defaults
    }

    static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FitnessData", isDirectory: true)
    }

    func load<Value: Codable>(_ type: Value.Type, key: String) -> LoadResult<Value> {
        let url = fileURL(for: key)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return loadLegacy(type, key: key)
        }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            blockedKeys.insert(key)
            return .unreadable
        }

        if let value = try? JSONDecoder().decode(type, from: data) {
            return .value(value)
        }

        do {
            try FileManager.default.moveItem(at: url, to: quarantineURL(for: key))
            return .corrupted
        } catch {
            blockedKeys.insert(key)
            return .unreadable
        }
    }

    @discardableResult
    func save<Value: Encodable>(_ value: Value, key: String) -> Bool {
        guard !blockedKeys.contains(key) else { return false }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: fileURL(for: key), options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// 舊版資料只讀不刪，留作保險。
    private func loadLegacy<Value: Codable>(_ type: Value.Type, key: String) -> LoadResult<Value> {
        guard !hasQuarantinedFile(for: key), let data = defaults.data(forKey: key) else { return .missing }
        guard let value = try? JSONDecoder().decode(type, from: data) else { return .corrupted }
        save(value, key: key)
        return .value(value)
    }

    private func fileURL(for key: String) -> URL {
        directory.appendingPathComponent("\(key).json")
    }

    /// 新版檔案損毀過就不再退回舊資料，否則過時的紀錄會悄悄出現。
    private func hasQuarantinedFile(for key: String) -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.contains { $0.hasPrefix("\(key).corrupt-") }
    }

    private func quarantineURL(for key: String) -> URL {
        directory.appendingPathComponent("\(key).corrupt-\(UUID().uuidString).json")
    }
}
