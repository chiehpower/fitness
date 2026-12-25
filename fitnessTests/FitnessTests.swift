import UIKit
import XCTest
@testable import fitness

final class FitnessTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: imageDirectory, withIntermediateDirectories: true)
        suiteName = "fitness-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        try FileManager.default.removeItem(at: root)
    }

    private var dataDirectory: URL { root.appendingPathComponent("data") }
    private var imageDirectory: URL { root.appendingPathComponent("images") }
    private var logsFile: URL { dataDirectory.appendingPathComponent("trainingLogs.json") }

    private func makeManager() -> DataManager {
        DataManager(directory: dataDirectory, defaults: defaults, images: ImageStore(directory: imageDirectory))
    }

    private func equipment(_ name: String = "臥推", image: String? = nil) -> Equipment {
        Equipment(id: UUID(), name: name, imageName: image, nfcTagId: nil, location: nil, pr: nil)
    }

    private func trainingSet(_ equipment: Equipment, weight: Double = 50, count: Int = 1) -> TrainingSet {
        let info = SetInfo(reps: 10, weight: weight, weightUnit: "公斤", time: 0, timeUnit: "分鐘")
        return TrainingSet(
            id: UUID(), equipment: equipment, mainMuscle: "上肢", subMuscle: nil, variant: nil,
            sets: Array(repeating: info, count: count)
        )
    }

    private func imageExists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: imageDirectory.appendingPathComponent(name).path)
    }

    // MARK: - 重量

    func testPoundsRoundTrip() {
        for pounds in 1...999 {
            let value = Double(pounds)
            XCTAssertEqual(WeightUnit.format(WeightUnit.lb.fromKilograms(WeightUnit.lb.toKilograms(value))), "\(pounds)")
            XCTAssertEqual(WeightUnit.format(WeightUnit.lb.fromKilograms(value * 0.453592)), "\(pounds)", "舊版存檔")
        }
        XCTAssertEqual(WeightUnit.format(WeightUnit.lb.fromKilograms(WeightUnit.lb.toKilograms(100.001))), "100.001")
        XCTAssertEqual(WeightUnit.format(0.5), "0.5")
        XCTAssertEqual(WeightUnit.format(1234.5), "1234.5")
    }

    // MARK: - 儲存

    func testMigratesFromUserDefaultsAndKeepsOriginal() throws {
        let logs = [TrainingLog(id: UUID(), date: Date(timeIntervalSince1970: 1_700_000_000), sets: [trainingSet(equipment())])]
        defaults.set(try JSONEncoder().encode(logs), forKey: "trainingLogs")

        XCTAssertEqual(makeManager().trainingLogs, logs)
        XCTAssertTrue(FileManager.default.fileExists(atPath: logsFile.path))
        XCTAssertNotNil(defaults.data(forKey: "trainingLogs"))
        XCTAssertEqual(makeManager().trainingLogs, logs)
    }

    func testCorruptFileIsPreservedAndReported() throws {
        let old = [TrainingLog(id: UUID(), date: Date(), sets: [trainingSet(equipment())])]
        defaults.set(try JSONEncoder().encode(old), forKey: "trainingLogs")
        try FileManager.default.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
        let garbage = Data("{broken".utf8)
        try garbage.write(to: logsFile)

        let manager = makeManager()
        XCTAssertNotNil(manager.storageAlertKey)
        manager.addTrainingSet(trainingSet(equipment()), on: Date())

        let files = try FileManager.default.contentsOfDirectory(at: dataDirectory, includingPropertiesForKeys: nil)
        let kept = try XCTUnwrap(files.first { $0.lastPathComponent.hasPrefix("trainingLogs.corrupt-") })
        XCTAssertEqual(try Data(contentsOf: kept), garbage)
        XCTAssertEqual(makeManager().trainingLogs.count, 1)
    }

    func testUnreadableFileIsNeverOverwritten() throws {
        // 以資料夾佔住檔名，模擬「存在但讀不到」。
        try FileManager.default.createDirectory(at: logsFile, withIntermediateDirectories: true)
        let manager = makeManager()
        manager.storageAlertKey = nil
        manager.addTrainingSet(trainingSet(equipment()), on: Date())
        XCTAssertNotNil(manager.storageAlertKey)
        var isDirectory: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: logsFile.path, isDirectory: &isDirectory))
        XCTAssertTrue(isDirectory.boolValue)
    }

    // MARK: - 紀錄

    func testAddUpdateAndDeleteSets() {
        let manager = makeManager()
        let first = trainingSet(equipment(), count: 2)
        manager.addTrainingSet(first, on: Date())
        manager.addTrainingSet(trainingSet(equipment()), on: Date())
        XCTAssertEqual(manager.trainingLogs.count, 1)

        var info = first.sets[1]
        info.reps = 3
        manager.updateSet(trainingSetId: first.id, setIndex: 1, with: info)
        XCTAssertEqual(makeManager().trainingLogs[0].sets[0].sets.map(\.reps), [10, 3])

        manager.deleteSet(trainingSetId: first.id, setIndex: 0)
        XCTAssertEqual(manager.trainingLogs[0].sets[0].sets.map(\.reps), [3])
        manager.deleteSet(trainingSetId: first.id, setIndex: 0)
        XCTAssertEqual(manager.trainingLogs[0].sets.count, 1)
        manager.deleteSet(trainingSetId: manager.trainingLogs[0].sets[0].id, setIndex: 0)
        XCTAssertTrue(makeManager().trainingLogs.isEmpty)
    }

    func testEquipmentChangesReachHistoryAndCleanUpImages() throws {
        let images = ImageStore(directory: imageDirectory)
        try images.write(Data([1]), named: "old.jpg")
        try images.write(Data([2]), named: "new.jpg")
        let manager = makeManager()
        var item = equipment("舊名", image: "old.jpg")
        manager.addEquipment(item)
        manager.addTrainingSet(trainingSet(item), on: Date())

        item.name = "新名"
        item.imageName = "new.jpg"
        manager.updateEquipment(item)
        XCTAssertEqual(manager.trainingLogs[0].sets[0].equipment.name, "新名")
        XCTAssertFalse(imageExists("old.jpg"))

        manager.deleteEquipment(item)
        XCTAssertTrue(imageExists("new.jpg"), "歷史紀錄仍在使用")
        manager.deleteSet(trainingSetId: manager.trainingLogs[0].sets[0].id, setIndex: 0)
        XCTAssertFalse(imageExists("new.jpg"))
    }

    // MARK: - 備份

    func testBackupRestoresDataAndImages() throws {
        let source = ImageStore(directory: imageDirectory)
        try source.write(Data([1, 2, 3]), named: "photo.jpg")
        let manager = makeManager()
        let item = equipment(image: "photo.jpg")
        manager.addEquipment(item)
        manager.addTrainingSet(trainingSet(item), on: Date(timeIntervalSince1970: 1_700_000_000))
        let data = try manager.makeBackupPayload().encoded(images: source)

        source.delete("photo.jpg")
        let restored = DataManager(
            directory: root.appendingPathComponent("other"), defaults: defaults, images: source
        )
        try restored.applyBackup(BackupPayload.decode(data))
        XCTAssertEqual(restored.equipments, [item])
        XCTAssertEqual(restored.trainingLogs, manager.trainingLogs)
        XCTAssertTrue(imageExists("photo.jpg"))
    }

    func testOldBackupWithoutImagesStillDecodes() throws {
        let json = """
        {"exportedAt":"2026-01-01T00:00:00Z","muscles":[],"equipments":[],"trainingLogs":[],
        "preferredWeightUnit":"磅","locations":["A"]}
        """
        XCTAssertEqual(try BackupPayload.decode(Data(json.utf8)).preferredWeightUnit, .lb)
    }

    func testBackupCannotWriteOutsideImageDirectory() {
        XCTAssertThrowsError(try ImageStore(directory: imageDirectory).write(Data(), named: "../evil.json"))
    }

    func testSavedImagesAreDownscaledWithAspectRatio() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let large = UIGraphicsImageRenderer(size: CGSize(width: 4000, height: 2000), format: format).image { _ in }
        let store = ImageStore(directory: imageDirectory)
        let name = try XCTUnwrap(store.save(large))
        XCTAssertEqual(store.fullImage(named: name)?.size, CGSize(width: 1600, height: 800))
        XCTAssertEqual(store.thumbnail(named: name, maxPixels: 300)?.size, CGSize(width: 300, height: 150))
    }

    // MARK: - 分析

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
        calendar.firstWeekday = 1
        return calendar
    }

    private func date(_ month: Int, _ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private func analyze(_ entries: [(Date, TrainingSet)], range: AnalysisRange) -> AnalysisResult {
        let logs = entries.map { TrainingLog(id: UUID(), date: $0.0, sets: [$0.1]) }
        return AnalysisCalculator(logs: logs, range: range, now: date(12, 25, hour: 12), calendar: calendar).calculate()
    }

    func testMidnightLogOnlyCountsInCurrentPeriod() {
        // 2026/12/20 是週日，也就是本週第一天。
        let week = analyze([(date(12, 20), trainingSet(equipment()))], range: .week)
        XCTAssertEqual(week.trainingDays, 1)
        XCTAssertNil(week.trainingDaysTrend, "上週不應有資料")
        XCTAssertNil(analyze([(date(12, 1), trainingSet(equipment()))], range: .month).trainingDaysTrend)
    }

    func testTrendIncludesStartOfFirstMonthAndGroupsById() {
        var item = equipment("舊名")
        let old = trainingSet(item, weight: 80)
        item.name = "新名"
        let result = analyze([(date(7, 2), old), (date(12, 2), trainingSet(item, weight: 90))], range: .week)
        XCTAssertEqual(result.weightTrendPoints.map(\.value), [80, 0, 0, 0, 0, 90])
        XCTAssertEqual(result.mostUsedEquipmentName, "新名")
        XCTAssertEqual(result.maxWeight, 90)
    }

    func testBodyweightSetsCountButDoNotDriveWeightTrend() {
        let result = analyze([
            (date(12, 21), trainingSet(equipment("引體向上"), weight: 0, count: 5)),
            (date(12, 22), trainingSet(equipment("臥推"), weight: 60))
        ], range: .week)
        XCTAssertEqual(result.totalSets, 6)
        XCTAssertEqual(result.mostUsedEquipmentName, "臥推")
    }

    // MARK: - 翻譯與 NFC 連結

    func testLanguageFollowsAppSetting() {
        let original = LocalizationSupport.currentCode
        defer { LocalizationSupport.setCurrentLanguage(original) }
        LocalizationSupport.setCurrentLanguage("en")
        XCTAssertEqual(L("儲存"), "Save")
        XCTAssertEqual(BodyPart.label("上肢"), "Upper Body")
        XCTAssertEqual(BodyPart.label("二頭"), "二頭")
        LocalizationSupport.setCurrentLanguage("zh-Hant")
        XCTAssertEqual(L("儲存"), "儲存")
    }

    func testDeepLinkParsesTagId() {
        let state = AppState()
        state.handleDeepLink(URL(string: "fitness://equipment?id=abc")!)
        XCTAssertEqual(state.pendingNfcTagId, "abc")
        state.handleDeepLink(URL(string: "fitness://equipment/xyz")!)
        XCTAssertEqual(state.pendingNfcTagId, "xyz")
    }
}
