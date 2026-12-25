import SwiftUI

enum AnalysisRange: CaseIterable {
    case week
    case month

    var title: String { self == .week ? L("本週") : L("本月") }
    var previousTitle: String { self == .week ? L("上週") : L("上月") }

    private var component: Calendar.Component { self == .week ? .weekOfYear : .month }

    func dateInterval(reference: Date, calendar: Calendar) -> DateInterval? {
        calendar.dateInterval(of: component, for: reference)
    }

    func previousDateInterval(reference: Date, calendar: Calendar) -> DateInterval? {
        guard let current = dateInterval(reference: reference, calendar: calendar),
              let previousStart = calendar.date(byAdding: component, value: -1, to: current.start) else {
            return nil
        }
        return calendar.dateInterval(of: component, for: previousStart)
    }
}

struct AnalysisResult {
    var trainingDays = 0
    var totalSets = 0
    var trainingDaysTrend: TrendLabel?
    var totalSetsTrend: TrendLabel?
    var weightTrendPoints: [TrendPoint] = []
    var maxWeight: Double = 0
    var mostUsedEquipmentName: String?
    var bodyPartSegments: [MuscleSegment] = []
    var muscleGroupSegments: [MuscleSegment] = []
    var insightText = ""
}

/// 只依賴傳入的資料，可在背景執行，也方便測試。
struct AnalysisCalculator {
    let logs: [TrainingLog]
    let range: AnalysisRange
    var now = Date()
    var calendar = Calendar.current

    func calculate() -> AnalysisResult {
        let current = logs(in: range.dateInterval(reference: now, calendar: calendar))
        let previous = logs(in: range.previousDateInterval(reference: now, calendar: calendar))
        let days = trainingDays(in: current)
        let previousDays = trainingDays(in: previous)
        let sets = setCount(in: current)

        let months = lastSixMonths()
        let recentSets = logs(in: months.first.flatMap { first in
            months.last.map { DateInterval(start: first.start, end: $0.end) }
        }).flatMap(\.sets)
        let equipment = mostUsedWeightedEquipment(in: recentSets)
        let points = weightTrend(months: months, equipmentId: equipment?.id)

        return AnalysisResult(
            trainingDays: days,
            totalSets: sets,
            trainingDaysTrend: trendLabel(current: days, previous: previousDays),
            totalSetsTrend: trendLabel(current: sets, previous: setCount(in: previous)),
            weightTrendPoints: points,
            maxWeight: points.map(\.value).max() ?? 0,
            mostUsedEquipmentName: equipment?.name,
            bodyPartSegments: segments(in: current) { bodyPart(of: $0) },
            muscleGroupSegments: segments(in: current) { nonEmpty($0.subMuscle) ?? bodyPart(of: $0) },
            insightText: insight(currentDays: days, previousDays: previousDays)
        )
    }

    /// DateInterval.contains 包含結束時間，會讓午夜的紀錄同時落在兩個區間，因此改用半開區間。
    private func logs(in interval: DateInterval?) -> [TrainingLog] {
        guard let interval else { return [] }
        return logs.filter { $0.date >= interval.start && $0.date < interval.end }
    }

    private func trainingDays(in logs: [TrainingLog]) -> Int {
        Set(logs.filter { !$0.sets.isEmpty }.map { calendar.startOfDay(for: $0.date) }).count
    }

    private func setCount(in logs: [TrainingLog]) -> Int {
        logs.flatMap(\.sets).reduce(0) { $0 + $1.sets.count }
    }

    private func lastSixMonths() -> [DateInterval] {
        guard let thisMonth = calendar.dateInterval(of: .month, for: now) else { return [] }
        return (0..<6).compactMap { index in
            calendar.date(byAdding: .month, value: index - 5, to: thisMonth.start)
                .flatMap { calendar.dateInterval(of: .month, for: $0) }
        }
    }

    /// 徒手動作沒有重量，不列入重量趨勢。
    private func mostUsedWeightedEquipment(in sets: [TrainingSet]) -> Equipment? {
        var counts: [UUID: Int] = [:]
        for set in sets {
            counts[set.equipment.id, default: 0] += set.sets.filter { $0.weight > 0 }.count
        }
        let top = counts.filter { $0.value > 0 }.max {
            ($0.value, $0.key.uuidString) < ($1.value, $1.key.uuidString)
        }
        return top.flatMap { top in sets.last { $0.equipment.id == top.key }?.equipment }
    }

    private func weightTrend(months: [DateInterval], equipmentId: UUID?) -> [TrendPoint] {
        months.map { month in
            let weights = logs(in: month)
                .flatMap(\.sets)
                .filter { $0.equipment.id == equipmentId }
                .flatMap(\.sets)
                .map(\.weight)
            return TrendPoint(
                label: AppDateFormat.string(from: month.start, template: "MMM"),
                value: weights.max() ?? 0
            )
        }
    }

    private func trendLabel(current: Int, previous: Int) -> TrendLabel? {
        guard previous > 0 else { return nil }
        let change = Double(current - previous) / Double(previous)
        return TrendLabel(text: String(format: "%.0f%%", abs(change) * 100), isPositive: change >= 0)
    }

    private func insight(currentDays: Int, previousDays: Int) -> String {
        guard previousDays > 0 else {
            return L("目前的訓練資料還不多，持續紀錄就能看到更完整的趨勢。")
        }
        let change = Double(currentDays - previousDays) / Double(previousDays)
        let key = change >= 0
            ? "你%@的訓練頻率比%@提升了 %.0f%%。目前節奏不錯，記得把恢復和強度一起安排好。"
            : "你%@的訓練頻率比%@下降了 %.0f%%。可以先固定每週幾天開練，慢慢把節奏拉回來。"
        return L(key, range.title, range.previousTitle, abs(change) * 100)
    }

    private func nonEmpty(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    private func bodyPart(of set: TrainingSet) -> String {
        nonEmpty(set.mainMuscle) ?? nonEmpty(set.equipment.mainPart) ?? BodyPart.uncategorized
    }

    private func segments(in logs: [TrainingLog], name: (TrainingSet) -> String) -> [MuscleSegment] {
        var counts: [String: Int] = [:]
        for set in logs.flatMap(\.sets) {
            counts[name(set), default: 0] += set.sets.count
        }
        let total = counts.values.reduce(0, +)
        guard total > 0 else { return [] }
        return counts
            .sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .enumerated()
            .map { index, item in
                MuscleSegment(
                    name: BodyPart.label(item.key),
                    percentage: Double(item.value) / Double(total) * 100,
                    color: Self.palette[index % Self.palette.count]
                )
            }
    }

    private static let palette: [Color] = [
        Color(red: 0.73, green: 0.59, blue: 0.57), Color(red: 0.61, green: 0.68, blue: 0.78),
        Color(red: 0.77, green: 0.69, blue: 0.52), Color(red: 0.59, green: 0.71, blue: 0.64),
        Color(red: 0.69, green: 0.62, blue: 0.78), Color(red: 0.80, green: 0.63, blue: 0.68),
        Color(red: 0.55, green: 0.63, blue: 0.59), Color(red: 0.84, green: 0.74, blue: 0.60),
        Color(red: 0.63, green: 0.58, blue: 0.54), Color(red: 0.67, green: 0.75, blue: 0.72),
        Color(red: 0.75, green: 0.66, blue: 0.72), Color(red: 0.57, green: 0.60, blue: 0.72)
    ]
}

@MainActor
final class AnalysisViewModel: ObservableObject {
    @Published var selectedRange: AnalysisRange = .week
    @Published private(set) var result = AnalysisResult()
    private var updateTask: Task<Void, Never>?

    /// 在主執行緒取得資料快照，再到背景計算；較舊的計算會被取消，不會蓋掉新結果。
    func update(logs: [TrainingLog]) {
        updateTask?.cancel()
        let calculator = AnalysisCalculator(logs: logs, range: selectedRange)
        updateTask = Task {
            let result = await Task.detached(priority: .userInitiated) { calculator.calculate() }.value
            if !Task.isCancelled { self.result = result }
        }
    }
}
