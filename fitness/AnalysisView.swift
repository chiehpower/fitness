import SwiftUI

struct AnalysisView: View {
    @ObservedObject var dataManager: DataManager
    @StateObject private var viewModel = AnalysisViewModel()

    private static let partColors = [Theme.accent, Theme.text, Theme.plate, Color(white: 0.36), Theme.line]

    var body: some View {
        let result = viewModel.result
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("分析"))
                    .font(.largeTitle.weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                SegmentedChoice(
                    options: AnalysisRange.allCases.map { ($0, $0.title) },
                    selection: $viewModel.selectedRange,
                    height: 46,
                    selectedBackground: Theme.text,
                    selectedText: Theme.background
                )
                HStack(alignment: .top, spacing: 12) {
                    bigNumber(L("訓練天數"), result.trainingDays, unit: L("天"), trend: result.trainingDaysTrend)
                    bigNumber(L("總組數"), result.totalSets, unit: L("組"), trend: result.totalSetsTrend)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 14)
                weightCard(result)
                distributionCard(result)
                Text(result.insightText)
                    .font(.callout)
                    .lineSpacing(4)
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .foregroundStyle(Theme.text)
        .screenBackground()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { viewModel.update(logs: dataManager.trainingLogs) }
        .onChange(of: dataManager.trainingLogs) { _, logs in viewModel.update(logs: logs) }
        .onChange(of: viewModel.selectedRange) { _, _ in viewModel.update(logs: dataManager.trainingLogs) }
    }

    private func bigNumber(_ title: String, _ value: Int, unit: String, trend: TrendLabel?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.callout).foregroundStyle(Theme.secondaryText)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(value)")
                    .font(.number(92, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                Text(unit).font(.callout.bold())
            }
            .frame(height: 84)
            if let trend {
                let previous = viewModel.selectedRange.previousTitle
                Text(trend.isUnchanged ? L("和%@一樣", previous) : L(trend.isPositive ? "比%@多 %@" : "比%@少 %@", previous, trend.text))
                    .font(.footnote)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    // MARK: - 重量成長

    private func weightCard(_ result: AnalysisResult) -> some View {
        card {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("重量成長")).font(.headline).accessibilityAddTraits(.isHeader)
                    Text(result.mostUsedEquipmentName.map { L("%@，過去 6 個月", $0) } ?? L("尚無重量紀錄"))
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                if result.maxWeight > 0 {
                    Text("\(weightText(result.maxWeight)) \(dataManager.preferredWeightUnit.suffix)")
                        .font(.number(34))
                        .foregroundStyle(Theme.accent)
                }
            }
            if result.maxWeight > 0 {
                let bestId = result.weightTrendPoints.last { $0.value == result.maxWeight }?.id
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(result.weightTrendPoints) { point in
                        trendBar(point, maxWeight: result.maxWeight, isBest: point.id == bestId)
                    }
                }
            }
        }
    }

    private func trendBar(_ point: TrendPoint, maxWeight: Double, isBest: Bool) -> some View {
        VStack(spacing: 8) {
            Text(point.value > 0 ? weightText(point.value) : "–")
                .font(.number(19))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            RoundedRectangle(cornerRadius: 6)
                .fill(isBest ? Theme.accent : point.value > 0 ? Theme.plate : Theme.line)
                .frame(width: 24, height: max(4, 140 * point.value / maxWeight))
            Text(point.label).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(isBest ? Theme.accent : Theme.secondaryText)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(point.label))
        .accessibilityValue(Text(point.value > 0 ? "\(weightText(point.value)) \(dataManager.preferredWeightUnit.label)" : L("尚無重量紀錄")))
    }

    private func weightText(_ kilograms: Double) -> String {
        let value = dataManager.preferredWeightUnit.fromKilograms(kilograms)
        return WeightUnit.format((value * 10).rounded() / 10)
    }

    // MARK: - 部位分佈

    private func distributionCard(_ result: AnalysisResult) -> some View {
        card {
            Text(L("部位分佈")).font(.headline).accessibilityAddTraits(.isHeader)
            if result.bodyPartSegments.isEmpty {
                Text(L("尚無訓練紀錄")).font(.footnote).foregroundStyle(Theme.secondaryText)
            } else {
                partBar(result.bodyPartSegments)
                Text(L("肌群")).font(.callout.bold()).accessibilityAddTraits(.isHeader)
                VStack(spacing: 12) {
                    ForEach(Array(result.muscleGroupSegments.enumerated()), id: \.element.id) { index, segment in
                        muscleRow(segment, maxPercentage: result.muscleGroupSegments[0].percentage, isTop: index == 0)
                    }
                }
            }
        }
    }

    private func partColor(_ index: Int) -> Color {
        Self.partColors[min(index, Self.partColors.count - 1)]
    }

    private func partBar(_ segments: [MuscleSegment]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geometry in
                let available = geometry.size.width - 4 * CGFloat(segments.count - 1)
                HStack(spacing: 4) {
                    ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                        RoundedRectangle(cornerRadius: 8)
                            .fill(partColor(index))
                            .frame(width: max(0, available * segment.percentage / 100))
                    }
                }
            }
            .frame(height: 44)
            .accessibilityHidden(true)
            FlowLayout(spacing: 18) {
                ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) {
                            Circle().fill(partColor(index)).frame(width: 9, height: 9)
                            Text(segment.name).font(.footnote)
                        }
                        Text(percent(segment)).font(.number(22))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func muscleRow(_ segment: MuscleSegment, maxPercentage: Double, isTop: Bool) -> some View {
        HStack(spacing: 10) {
            Text(segment.name)
                .font(.callout)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 88, alignment: .leading)
            GeometryReader { geometry in
                RoundedRectangle(cornerRadius: 3)
                    .fill(isTop ? Theme.accent : Theme.secondaryText)
                    .frame(width: geometry.size.width * segment.percentage / maxPercentage)
            }
            .frame(height: 10)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 3))
            Text(percent(segment)).font(.number(20)).frame(width: 46, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func percent(_ segment: MuscleSegment) -> String {
        String(format: "%.0f%%", segment.percentage)
    }
}

struct TrendLabel {
    let text: String
    let isPositive: Bool
    var isUnchanged = false
}

struct TrendPoint: Identifiable {
    let id = UUID()
    let label: String
    let value: Double
}

struct MuscleSegment: Identifiable {
    let id = UUID()
    let name: String
    let percentage: Double
}
