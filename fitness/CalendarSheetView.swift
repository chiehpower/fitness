import SwiftUI

struct CalendarSheetView: View {
    @Binding var selectedDate: Date
    @ObservedObject var dataManager: DataManager
    @State private var pickedDate: Date
    @State private var month: Date
    @Environment(\.dismiss) private var dismiss

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    init(selectedDate: Binding<Date>, dataManager: DataManager) {
        _selectedDate = selectedDate
        self.dataManager = dataManager
        _pickedDate = State(initialValue: selectedDate.wrappedValue)
        _month = State(initialValue: selectedDate.wrappedValue)
    }

    var body: some View {
        let trainedDays = Set(dataManager.trainingLogs.map { calendar.startOfDay(for: $0.date) })
        VStack(spacing: 0) {
            SheetHeader(title: L("選擇日期"), closeLabel: L("取消")) { dismiss() }
            ScrollView {
                VStack(spacing: 24) {
                    monthHeader
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(0..<7, id: \.self) { index in
                            Text(weekdaySymbol(index))
                                .font(.footnote)
                                .foregroundStyle(Theme.secondaryText)
                                .accessibilityHidden(true)
                        }
                        ForEach(MonthGrid.dates(for: month, calendar: calendar), id: \.self) { date in
                            dayButton(date, isTrained: trainedDays.contains(calendar.startOfDay(for: date)))
                        }
                    }
                    HStack(spacing: 8) {
                        Capsule().fill(Theme.accent).frame(width: 18, height: 4)
                        Text(L("有訓練記錄")).font(.footnote).foregroundStyle(Theme.secondaryText)
                        Spacer()
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 20)
            }
            Button(L("查看 %@", AppDateFormat.string(from: pickedDate, template: "MMMd"))) {
                selectedDate = pickedDate
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(16)
        }
        .foregroundStyle(Theme.text)
        .presentationBackground(Theme.background)
    }

    private var monthHeader: some View {
        HStack(alignment: .bottom) {
            HStack(alignment: .bottom, spacing: 10) {
                Text("\(calendar.component(.month, from: month))")
                    .font(.number(104, weight: .heavy))
                    .frame(height: 80)
                VStack(alignment: .leading) {
                    Text(LocalizationSupport.currentCode.hasPrefix("zh") ? "月" : AppDateFormat.string(from: month, template: "MMM"))
                        .font(.headline)
                    Text(AppDateFormat.string(from: month, template: "y"))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer()
            IconButton(systemImage: "chevron.left", label: L("上個月")) { moveMonth(-1) }
            IconButton(systemImage: "chevron.right", label: L("下個月")) { moveMonth(1) }
        }
        .padding(.horizontal, 4)
    }

    private func dayButton(_ date: Date, isTrained: Bool) -> some View {
        let isSelected = calendar.isDate(date, inSameDayAs: pickedDate)
        let isInMonth = calendar.isDate(date, equalTo: month, toGranularity: .month)
        return Button {
            pickedDate = date
            if !isInMonth { month = date }
        } label: {
            VStack(spacing: 5) {
                Text("\(calendar.component(.day, from: date))").font(.number(25))
                Capsule()
                    .fill(isTrained ? (isSelected ? Theme.ink : Theme.accent) : .clear)
                    .frame(width: 18, height: 4)
            }
            .foregroundStyle(isSelected ? Theme.ink : isInMonth ? Theme.text : Theme.plate)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(isSelected ? Theme.accent : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(AppDateFormat.string(from: date, template: "MMMdEEEE")))
        .accessibilityValue(Text(isTrained ? L("有訓練記錄") : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func weekdaySymbol(_ index: Int) -> String {
        var localized = Calendar(identifier: .gregorian)
        localized.locale = LocalizationSupport.currentLocale
        return localized.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + index) % 7]
    }

    private func moveMonth(_ offset: Int) {
        guard let start = calendar.dateInterval(of: .month, for: month)?.start,
              let target = calendar.date(byAdding: .month, value: offset, to: start) else { return }
        month = target
    }
}

enum MonthGrid {
    /// 涵蓋整個月份的完整週，包含前後月份的補齊日期。
    static func dates(for month: Date, calendar: Calendar) -> [Date] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let days = calendar.dateComponents([.day], from: interval.start, to: interval.end).day else { return [] }
        let leading = (calendar.component(.weekday, from: interval.start) - calendar.firstWeekday + 7) % 7
        let total = Int((Double(leading + days) / 7).rounded(.up)) * 7
        return (0..<total).compactMap { calendar.date(byAdding: .day, value: $0 - leading, to: interval.start) }
    }
}
