import Foundation

enum WeightUnit: String, Codable, CaseIterable {
    case kg = "公斤"
    case lb = "磅"

    private static let kilogramsPerPound = 0.45359237

    var label: String { L(rawValue) }
    var suffix: String { self == .kg ? "kg" : "lb" }

    func toKilograms(_ value: Double) -> Double {
        self == .kg ? value : value * Self.kilogramsPerPound
    }

    func fromKilograms(_ kilograms: Double) -> Double {
        guard self == .lb else { return kilograms }
        let pounds = kilograms / Self.kilogramsPerPound
        // 舊版以 0.453592 換算存檔，會有約百萬分之一的誤差，顯示時修正回原本輸入的值。
        let rounded = (pounds * 100).rounded() / 100
        return abs(pounds - rounded) <= abs(pounds) * 1e-6 ? rounded : pounds
    }

    static func rounded(_ value: Double) -> Double {
        (value * 1000).rounded() / 1000
    }

    /// 加減後限制在 0 到 999 之間。
    static func stepped(_ value: Double, by delta: Double) -> Double {
        min(999, max(0, rounded(value + delta)))
    }

    /// 最多三位小數，固定使用「.」，可直接用 Double() 解析。
    static func format(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.minimumIntegerDigits = 1
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 3
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}
