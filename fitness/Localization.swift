import Foundation

struct AppLanguageOption: Identifiable, Hashable {
    let code: String

    var id: String { code }

    var displayName: String {
        let locale = Locale(identifier: code)
        return locale.localizedString(forIdentifier: code)?
            .capitalized(with: locale) ?? code
    }
}

enum LocalizationSupport {
    static let defaultLanguageCode = "zh-Hant"
    static let fallbackLanguageCode = "en"

    /// App 內目前選擇的語言，由 AppState 更新。
    private(set) static var currentCode = defaultLanguageCode
    private(set) static var currentBundle = Bundle.main

    static var currentLocale: Locale { Locale(identifier: currentCode) }

    static func setCurrentLanguage(_ code: String) {
        currentCode = code
        currentBundle = Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    }

    static var availableLanguages: [AppLanguageOption] {
        let codes = Bundle.main.localizations
            .filter { $0 != "Base" }

        let preferredOrder = [defaultLanguageCode, "en"]

        return codes
            .uniqued()
            .sorted { lhs, rhs in
                let lhsRank = preferredOrder.firstIndex(of: lhs) ?? Int.max
                let rhsRank = preferredOrder.firstIndex(of: rhs) ?? Int.max
                if lhsRank != rhsRank {
                    return lhsRank < rhsRank
                }
                return lhs.localizedCompare(rhs) == .orderedAscending
            }
            .map(AppLanguageOption.init(code:))
    }

    static func resolvedLanguageCode(from savedCode: String?) -> String {
        let availableCodes = Set(availableLanguages.map(\.code))
        if let savedCode, availableCodes.contains(savedCode) {
            return savedCode
        }

        for preferredLanguage in Locale.preferredLanguages {
            if availableCodes.contains(preferredLanguage) {
                return preferredLanguage
            }

            let languageCode = Locale(identifier: preferredLanguage).language.languageCode?.identifier
            if let languageCode,
               let matchedCode = availableCodes.first(where: { Locale(identifier: $0).language.languageCode?.identifier == languageCode }) {
                return matchedCode
            }
        }

        if availableCodes.contains(fallbackLanguageCode) {
            return fallbackLanguageCode
        }

        return availableCodes.contains(defaultLanguageCode) ? defaultLanguageCode : (availableLanguages.first?.code ?? fallbackLanguageCode)
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen: Set<Element> = []
        return filter { seen.insert($0).inserted }
    }
}

/// 依 App 內選擇的語言取得字串（NSLocalizedString 只會跟隨系統語言）。
func L(_ key: String, _ arguments: CVarArg...) -> String {
    let format = LocalizationSupport.currentBundle.localizedString(forKey: key, value: key, table: nil)
    guard !arguments.isEmpty else { return format }
    return String(format: format, locale: LocalizationSupport.currentLocale, arguments: arguments)
}

enum BodyPart {
    static let fullBody = "全身"
    static let uncategorized = "未分類"
    static let all = [fullBody, "上肢", "下肢", "核心"]

    /// 內建部位以中文儲存，只在顯示時翻譯；使用者自訂的名稱維持原樣。
    static func label(_ name: String) -> String {
        all.contains(name) || name == uncategorized ? L(name) : name
    }
}

enum AppDateFormat {
    static func string(from date: Date, template: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = LocalizationSupport.currentLocale
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
}
