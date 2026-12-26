import SwiftUI
import Combine

struct Equipment: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var imageName: String?
    var nfcTagId: String?
    var location: String?
    var pr: Double?
    var mainPart: String
    var muscleTags: [String]
    var actions: [String]

    init(
        id: UUID,
        name: String,
        imageName: String?,
        nfcTagId: String?,
        location: String?,
        pr: Double?,
        mainPart: String = BodyPart.fullBody,
        muscleTags: [String] = [],
        actions: [String] = []
    ) {
        self.id = id
        self.name = name
        self.imageName = imageName
        self.nfcTagId = nfcTagId
        self.location = location
        self.pr = pr
        self.mainPart = mainPart
        self.muscleTags = muscleTags
        self.actions = actions
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case imageName
        case nfcTagId
        case location
        case pr
        case mainPart
        case muscleTags
        case actions
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        imageName = try container.decodeIfPresent(String.self, forKey: .imageName)
        nfcTagId = try container.decodeIfPresent(String.self, forKey: .nfcTagId)
        location = try container.decodeIfPresent(String.self, forKey: .location)
        pr = try container.decodeIfPresent(Double.self, forKey: .pr)
        mainPart = try container.decodeIfPresent(String.self, forKey: .mainPart) ?? BodyPart.fullBody
        muscleTags = try container.decodeIfPresent([String].self, forKey: .muscleTags) ?? []
        actions = try container.decodeIfPresent([String].self, forKey: .actions) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(imageName, forKey: .imageName)
        try container.encodeIfPresent(nfcTagId, forKey: .nfcTagId)
        try container.encodeIfPresent(location, forKey: .location)
        try container.encodeIfPresent(pr, forKey: .pr)
        try container.encode(mainPart, forKey: .mainPart)
        try container.encode(muscleTags, forKey: .muscleTags)
        try container.encode(actions, forKey: .actions)
    }
}

struct Muscle: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var color: String
    var subMuscles: [SubMuscle]
}

struct SubMuscle: Codable, Hashable {
    var name: String
    var color: String
}

struct TrainingSet: Identifiable, Codable, Equatable {
    let id: UUID
    var equipment: Equipment
    var mainMuscle: String
    var subMuscle: String?
    var variant: String?
    var sets: [SetInfo]
}

struct SetInfo: Codable, Equatable {
    var reps: Int
    var weight: Double
    var weightUnit: String
    var time: Int
    var timeUnit: String
}

struct TrainingLog: Identifiable, Codable, Equatable {
    let id: UUID
    var date: Date
    var sets: [TrainingSet]
}

struct PreviousSet: Equatable {
    let date: Date
    let info: SetInfo
}

// 數據管理器
class DataManager: ObservableObject {
    @Published var muscles: [Muscle] = []
    @Published var equipments: [Equipment] = []
    @Published private(set) var trainingLogs: [TrainingLog] = []
    @Published var preferredWeightUnit: WeightUnit = .kg
    @Published var locations: [String] = []
    @Published var variants: [String] = []
    /// 讀取或儲存失敗時要讓使用者看到的訊息（翻譯鍵值）。
    @Published var storageAlertKey: String?

    private let store: DataStore
    /// 有資料讀取失敗時，無法確定哪些照片已無人使用，因此不刪除任何照片。
    private var hasLoadFailure = false
    private let images: ImageStore
    private let defaults: UserDefaults

    init(
        directory: URL = DataStore.defaultDirectory,
        defaults: UserDefaults = .standard,
        images: ImageStore = .shared
    ) {
        self.store = DataStore(directory: directory, defaults: defaults)
        self.images = images
        self.defaults = defaults
        loadData()
    }

    private func loadData() {
        muscles = load([Muscle].self, key: "muscles") ?? []
        equipments = load([Equipment].self, key: "equipments") ?? []
        trainingLogs = load([TrainingLog].self, key: "trainingLogs") ?? []
        syncEquipmentSnapshots()

        if let rawValue = defaults.string(forKey: "preferredWeightUnit"),
           let unit = WeightUnit(rawValue: rawValue) {
            preferredWeightUnit = unit
        }
        locations = defaults.stringArray(forKey: "locations") ?? []
        variants = defaults.stringArray(forKey: "variants") ?? []
    }

    private func load<Value: Codable>(_ type: Value.Type, key: String) -> Value? {
        switch store.load(type, key: key) {
        case .value(let value):
            return value
        case .missing:
            return nil
        case .corrupted:
            hasLoadFailure = true
            storageAlertKey = "部分資料已損毀，無法讀取。原始檔案已保留，沒有被刪除；可以從備份匯入還原。"
            return nil
        case .unreadable:
            hasLoadFailure = true
            storageAlertKey = "目前無法讀取資料。為避免覆蓋既有紀錄，請先完全關閉 App 再重新開啟。"
            return nil
        }
    }

    @discardableResult
    private func save<Value: Encodable>(_ value: Value, key: String) -> Bool {
        let saved = store.save(value, key: key)
        if !saved {
            storageAlertKey = "儲存失敗，剛才的變更可能不會保留。請確認儲存空間後重新開啟 App。"
        }
        return saved
    }

    // MARK: - Equipments

    func addEquipment(_ equipment: Equipment) {
        equipments.append(equipment)
        save(equipments, key: "equipments")
    }

    func updateEquipment(_ updated: Equipment) {
        guard let index = equipments.firstIndex(where: { $0.id == updated.id }) else { return }
        let oldImage = equipments[index].imageName
        equipments[index] = updated
        let logsChanged = syncEquipmentSnapshots()

        let equipmentsSaved = save(equipments, key: "equipments")
        let logsSaved = !logsChanged || save(trainingLogs, key: "trainingLogs")
        if equipmentsSaved && logsSaved {
            deleteUnusedImages(among: [oldImage])
        }
    }

    /// 歷史紀錄會保留器材的名稱與照片。
    func deleteEquipment(_ equipment: Equipment) {
        equipments.removeAll { $0.id == equipment.id }
        if save(equipments, key: "equipments") {
            deleteUnusedImages(among: [equipment.imageName])
        }
    }

    func equipment(forNfcTagId nfcTagId: String) -> Equipment? {
        equipments.first { $0.nfcTagId?.caseInsensitiveCompare(nfcTagId) == .orderedSame }
    }

    /// 紀錄內含器材的複本；讓複本跟上改名或換照片後的器材。
    @discardableResult
    private func syncEquipmentSnapshots() -> Bool {
        let current = Dictionary(equipments.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var logs = trainingLogs
        for logIndex in logs.indices {
            for setIndex in logs[logIndex].sets.indices {
                if let equipment = current[logs[logIndex].sets[setIndex].equipment.id] {
                    logs[logIndex].sets[setIndex].equipment = equipment
                }
            }
        }
        guard logs != trainingLogs else { return false }
        trainingLogs = logs
        return true
    }

    private var referencedImageNames: Set<String> {
        Set(equipments.compactMap(\.imageName))
            .union(trainingLogs.flatMap(\.sets).compactMap(\.equipment.imageName))
    }

    private func deleteUnusedImages(among names: [String?]) {
        guard !hasLoadFailure else { return }
        let referenced = referencedImageNames
        for name in Set(names.compactMap { $0 }) where !referenced.contains(name) {
            images.delete(name)
        }
    }

    // MARK: - Training Logs

    func trainingLog(on date: Date) -> TrainingLog? {
        trainingLogs.first { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }

    /// 指定日期（含當天）以前，這台器材最近的一組；優先找相同動作的紀錄。
    func previousSet(equipmentId: UUID, identity: TrainingSetIdentity, upTo date: Date) -> PreviousSet? {
        let endOfDay = Calendar.current.dateInterval(of: .day, for: date)?.end ?? date
        let candidates = trainingLogs
            .filter { $0.date < endOfDay }
            .sorted { $0.date < $1.date }
            .flatMap { log in log.sets.filter { $0.equipment.id == equipmentId }.map { (date: log.date, set: $0) } }
        guard let match = candidates.last(where: { TrainingSetIdentity($0.set) == identity }) ?? candidates.last,
              let info = match.set.sets.last else { return nil }
        return PreviousSet(date: match.date, info: info)
    }

    func addTrainingSet(_ trainingSet: TrainingSet, on date: Date) {
        if let index = trainingLogs.firstIndex(where: { Calendar.current.isDate($0.date, inSameDayAs: date) }) {
            trainingLogs[index].sets.append(trainingSet)
        } else {
            trainingLogs.append(TrainingLog(id: UUID(), date: date, sets: [trainingSet]))
        }
        save(trainingLogs, key: "trainingLogs")
    }

    func updateSet(trainingSetId: UUID, setIndex: Int, with info: SetInfo) {
        guard let position = position(of: trainingSetId, setIndex: setIndex) else { return }
        trainingLogs[position.log].sets[position.set].sets[setIndex] = info
        save(trainingLogs, key: "trainingLogs")
    }

    func deleteSet(trainingSetId: UUID, setIndex: Int) {
        guard let position = position(of: trainingSetId, setIndex: setIndex) else { return }
        var logs = trainingLogs
        let imageName = logs[position.log].sets[position.set].equipment.imageName
        logs[position.log].sets[position.set].sets.remove(at: setIndex)
        if logs[position.log].sets[position.set].sets.isEmpty {
            logs[position.log].sets.remove(at: position.set)
        }
        if logs[position.log].sets.isEmpty {
            logs.remove(at: position.log)
        }
        trainingLogs = logs
        if save(trainingLogs, key: "trainingLogs") {
            deleteUnusedImages(among: [imageName])
        }
    }

    private func position(of trainingSetId: UUID, setIndex: Int) -> (log: Int, set: Int)? {
        for (logIndex, log) in trainingLogs.enumerated() {
            if let index = log.sets.firstIndex(where: { $0.id == trainingSetId }),
               log.sets[index].sets.indices.contains(setIndex) {
                return (logIndex, index)
            }
        }
        return nil
    }

    // MARK: - Preferences

    func savePreferredWeightUnit() {
        defaults.set(preferredWeightUnit.rawValue, forKey: "preferredWeightUnit")
    }

    func addLocation(_ location: String) {
        guard !locations.contains(location) else { return }
        locations.append(location)
        defaults.set(locations, forKey: "locations")
    }

    // MARK: - Backup

    /// 回傳的內容尚未包含照片；照片由 `BackupPayload.encoded(images:)` 在背景讀取。
    func makeBackupPayload() -> BackupPayload {
        BackupPayload(
            exportedAt: Date(),
            muscles: muscles,
            equipments: equipments,
            trainingLogs: trainingLogs,
            preferredWeightUnit: preferredWeightUnit,
            locations: locations,
            variants: variants,
            images: nil
        )
    }

    /// 先寫入照片，成功後才取代現有資料。
    func applyBackup(_ payload: BackupPayload) throws {
        for (name, data) in payload.images ?? [:] {
            try images.write(data, named: name)
        }
        let oldImages = referencedImageNames

        muscles = payload.muscles
        equipments = payload.equipments
        trainingLogs = payload.trainingLogs
        preferredWeightUnit = payload.preferredWeightUnit
        locations = payload.locations
        variants = payload.variants ?? []
        syncEquipmentSnapshots()

        let results = [
            save(muscles, key: "muscles"),
            save(equipments, key: "equipments"),
            save(trainingLogs, key: "trainingLogs")
        ]
        savePreferredWeightUnit()
        defaults.set(locations, forKey: "locations")
        defaults.set(variants, forKey: "variants")
        if results.allSatisfy({ $0 }) {
            deleteUnusedImages(among: Array(oldImages))
        }
    }
}

struct BackupPayload: Codable {
    let exportedAt: Date
    let muscles: [Muscle]
    let equipments: [Equipment]
    let trainingLogs: [TrainingLog]
    let preferredWeightUnit: WeightUnit
    let locations: [String]
    let variants: [String]?
    /// 檔名對應照片內容；舊版備份沒有這個欄位。
    var images: [String: Data]?

    func encoded(images store: ImageStore = .shared) throws -> Data {
        let names = Set(equipments.compactMap(\.imageName))
            .union(trainingLogs.flatMap(\.sets).compactMap(\.equipment.imageName))
        var payload = self
        payload.images = names.reduce(into: [:]) { $0[$1] = store.backupData(named: $1) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    static func decode(_ data: Data) throws -> BackupPayload {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(BackupPayload.self, from: data)
    }
}
