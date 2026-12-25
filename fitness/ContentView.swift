import SwiftUI
import Combine

struct WelcomeView: View {
    @Binding var isWelcomeActive: Bool
    @State private var appearAnimation: Double = 0
    
    var body: some View {
        ZStack {
            Color(UIColor.systemBackground).ignoresSafeArea()
            VStack {
                Spacer()

                // 嘗試加載自定義 logo
                Group {
                    if let uiImage = UIImage(named: "WelcomeIcon") ?? UIImage(named: "Assets/WelcomeIcon") {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                    } else {
                        // 後備圖像
                        Image(systemName: "dumbbell.fill")
                            .resizable()
                            .scaledToFit()
                            .foregroundColor(.blue)
                    }
                }
                .frame(width: 180, height: 180)
                .clipShape(RoundedRectangle(cornerRadius: 40))
                .shadow(color: .black.opacity(0.1), radius: 16, x: 0, y: 8)
                .overlay(
                    RoundedRectangle(cornerRadius: 40)
                        .stroke(Color.gray.opacity(0.15), lineWidth: 0.5)
                )
                .scaleEffect(0.8 + (appearAnimation * 0.2))
                .opacity(appearAnimation)

                Text("Your Personal Fitness Recorder")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .padding(.top, 50)
                    .opacity(appearAnimation)
                    .offset(y: 20 - (appearAnimation * 20))

                
                Text("Enjoy your fitness journey")
                    .font(.subheadline)
                    .padding(.top, 5)
                    .opacity(appearAnimation)
                    .offset(y: 20 - (appearAnimation * 20))

                Spacer()

                Text("© 2024 Chieh All Rights Reserved")
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
                    .padding(.bottom, 20)
                    .opacity(appearAnimation)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.6)) {
                self.appearAnimation = 1.0
            }
            
            // 3秒后自动跳转到主页面
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                withAnimation {
                    self.isWelcomeActive = false
                }
            }
        }
    }
}
struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var dataManager = DataManager()
    @State private var isWelcomeActive = true
    @State private var selection = 0

    var body: some View {
        Group {
            if isWelcomeActive {
                WelcomeView(isWelcomeActive: $isWelcomeActive)
            } else {
                TabView(selection: $selection) {
                    NavigationStack {
                        TrainingLogView(dataManager: dataManager)
                    }
                    .tabItem {
                        Image(systemName: "calendar")
                        Text(L("運動"))
                    }
                    .tag(0)
                    
                    NavigationStack {
                        EquipmentListView(dataManager: dataManager)
                    }
                    .tabItem {
                        Image(systemName: "dumbbell.fill")
                        Text(L("器材"))
                    }
                    .tag(1)

                    NavigationStack {
                        AnalysisView(dataManager: dataManager)
                    }
                    .tabItem {
                        Image(systemName: "chart.bar.xaxis")
                        Text(L("分析"))
                    }
                    .tag(2)

                    SettingsView(dataManager: dataManager)
                    .tabItem {
                        Image(systemName: "gearshape.fill")
                        Text(L("設定"))
                    }
                    .tag(3)
                }
                // 切換語言時重建畫面，讓以 L() 取得的文字一併更新。
                .id(appState.languageCode)
                .alert(L("資料問題"), isPresented: Binding(
                    get: { dataManager.storageAlertKey != nil },
                    set: { if !$0 { dataManager.storageAlertKey = nil } }
                )) {
                    Button(L("確定"), role: .cancel) {}
                } message: {
                    Text(L(dataManager.storageAlertKey ?? ""))
                }
            }
        }
        .animation(.easeInOut, value: isWelcomeActive)
        .accentColor(.customAccent)
        .onChange(of: appState.pendingNfcTagId, initial: true) { _, tagId in
            if tagId != nil {
                isWelcomeActive = false
                selection = 0
            }
        }
    }
}


// 預覽
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}

struct AnalysisView: View {
    @ObservedObject var dataManager: DataManager
    @StateObject private var viewModel = AnalysisViewModel()

    private let cardCornerRadius: CGFloat = 16

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                rangePicker

                summaryCardsSection
                weightTrendSection
                muscleDistributionSection
                insightSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .background(Color(UIColor.systemGroupedBackground))
        .navigationTitle(L("數據分析"))
        .onAppear {
            viewModel.update(logs: dataManager.trainingLogs)
        }
        .onChange(of: dataManager.trainingLogs) { _, logs in
            viewModel.update(logs: logs)
        }
    }

    private var rangePicker: some View {
        Picker(L("區間"), selection: $viewModel.selectedRange) {
            ForEach(AnalysisRange.allCases, id: \.self) { range in
                Text(range.title).tag(range)
            }
        }
        .pickerStyle(SegmentedPickerStyle())
        .onChange(of: viewModel.selectedRange) { _, _ in
            viewModel.update(logs: dataManager.trainingLogs)
        }
    }

    private var summaryCardsSection: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
            summaryCard(
                title: L("%@訓練天數", viewModel.selectedRange.title),
                iconName: "calendar",
                value: "\(viewModel.result.trainingDays)",
                unit: L("天"),
                trend: viewModel.result.trainingDaysTrend
            )

            summaryCard(
                title: L("總組數"),
                iconName: "figure.strengthtraining.traditional",
                value: "\(viewModel.result.totalSets)",
                unit: L("組"),
                trend: viewModel.result.totalSetsTrend
            )
        }
    }

    private var weightTrendSection: some View {
        let maxWeight = viewModel.result.maxWeight
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("重量成長趨勢"))
                        .font(.headline)
                    Text(weightTrendSubtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(weightHighlightText)
                        .font(.title3.bold())
                        .foregroundColor(.customAccent)
                    Text(L(maxWeight > 0 ? "PR 突破" : "尚無數據"))
                        .font(.caption2.bold())
                        .foregroundColor(maxWeight > 0 ? .green : .secondary)
                }
            }

            WeightTrendChart(points: viewModel.result.weightTrendPoints, accentColor: .customAccent)
                .frame(height: 160)

            HStack {
                ForEach(viewModel.result.weightTrendPoints) { point in
                    Text(point.label)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    if point.id != viewModel.result.weightTrendPoints.last?.id {
                        Spacer()
                    }
                }
            }
        }
        .padding(16)
        .background(Color.cardBackground)
        .cornerRadius(cardCornerRadius)
        .shadow(color: Color.black.opacity(0.03), radius: 8, x: 0, y: 4)
    }

    private var muscleDistributionSection: some View {
        return VStack(alignment: .leading, spacing: 16) {
            Text(L("部位訓練分佈"))
                .font(.headline)

            distributionCard(
                title: "Body Part",
                subtitle: L("主部位分佈"),
                segments: viewModel.result.bodyPartSegments
            )

            distributionCard(
                title: "Muscle Group",
                subtitle: L("肌群分佈"),
                segments: viewModel.result.muscleGroupSegments
            )
        }
        .padding(16)
        .background(Color.cardBackground)
        .cornerRadius(cardCornerRadius)
        .shadow(color: Color.black.opacity(0.03), radius: 8, x: 0, y: 4)
    }

    private var insightSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lightbulb")
                    .foregroundColor(.customAccent)
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("訓練洞察"))
                        .font(.subheadline.bold())
                        .foregroundColor(.customAccent)
                    Text(viewModel.result.insightText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .background(
            LinearGradient(gradient: Gradient(colors: [Color.customAccent.opacity(0.12), Color.customAccent.opacity(0.05)]), startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .cornerRadius(cardCornerRadius)
        .overlay(
            RoundedRectangle(cornerRadius: cardCornerRadius)
                .stroke(Color.customAccent.opacity(0.2), lineWidth: 1)
        )
    }

    private func summaryCard(title: String, iconName: String, value: String, unit: String, trend: TrendLabel?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: iconName)
                    .font(.caption)
                    .foregroundColor(.customAccent)
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text(unit)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            if let trend = trend {
                HStack(spacing: 4) {
                    Image(systemName: trend.isPositive ? "arrow.up" : "arrow.down")
                    Text(trend.text)
                }
                .font(.caption2.bold())
                .foregroundColor(trend.isPositive ? .green : .orange)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background((trend.isPositive ? Color.green : Color.orange).opacity(0.12))
                .cornerRadius(12)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cardBackground)
        .cornerRadius(cardCornerRadius)
        .shadow(color: Color.black.opacity(0.03), radius: 8, x: 0, y: 4)
    }


    private var weightTrendSubtitle: String {
        if let name = viewModel.result.mostUsedEquipmentName {
            return L("%@ · 過去 6 個月", name)
        }
        return L("尚無器材資料")
    }

    private var weightHighlightText: String {
        let value = viewModel.result.maxWeight
        if value > 0 {
            let unit = dataManager.preferredWeightUnit
            return String(format: "%.0f%@", unit.fromKilograms(value), unit.suffix)
        }
        return "--"
    }

    private func distributionCard(title: String, subtitle: String, segments: [MuscleSegment]) -> some View {
        let totalPercentage = segments.reduce(0.0) { $0 + $1.percentage }
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.bold())
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            HStack(alignment: .top, spacing: 20) {
                DonutChartView(segments: segments, accentColor: .customAccent)
                    .frame(width: 120, height: 120)
                    .overlay {
                        VStack(spacing: 4) {
                            Text(L("總計"))
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            Text(totalPercentage == 0 ? "0%" : "100%")
                                .font(.headline)
                        }
                    }

                VStack(alignment: .leading, spacing: 10) {
                    if segments.isEmpty {
                        Text(L("尚無訓練紀錄"))
                            .foregroundColor(.secondary)
                            .font(.caption)
                    } else {
                        ForEach(segments) { segment in
                            HStack(alignment: .top) {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(segment.color)
                                        .frame(width: 8, height: 8)
                                        .padding(.top, 4)
                                    Text(segment.name)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer()
                                Text(String(format: "%.0f%%", segment.percentage))
                                    .font(.caption.bold())
                            }
                        }
                    }
                }
            }
        }
    }


}

struct TrendLabel {
    let text: String
    let isPositive: Bool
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
    let color: Color
}

private struct WeightTrendChart: View {
    let points: [TrendPoint]
    let accentColor: Color

    var body: some View {
        GeometryReader { geometry in
            let maxValue = points.map { $0.value }.max() ?? 0
            let height = geometry.size.height
            let width = geometry.size.width
            let step = points.count > 1 ? width / CGFloat(points.count - 1) : 0

            let mappedPoints = points.enumerated().map { index, point in
                CGPoint(
                    x: CGFloat(index) * step,
                    y: yPosition(for: point.value, maxValue: maxValue, height: height)
                )
            }

            ZStack {
                if mappedPoints.count > 1 {
                    Path { path in
                        path.move(to: CGPoint(x: mappedPoints.first?.x ?? 0, y: height))
                        for point in mappedPoints {
                            path.addLine(to: point)
                        }
                        path.addLine(to: CGPoint(x: mappedPoints.last?.x ?? 0, y: height))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [accentColor.opacity(0.2), accentColor.opacity(0.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    Path { path in
                        guard let first = mappedPoints.first else {
                            return
                        }
                        path.move(to: first)
                        for point in mappedPoints.dropFirst() {
                            path.addLine(to: point)
                        }
                    }
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))

                    ForEach(mappedPoints.indices, id: \.self) { index in
                        let point = mappedPoints[index]
                        Circle()
                            .fill(accentColor)
                            .frame(width: index == mappedPoints.count - 1 ? 9 : 6, height: index == mappedPoints.count - 1 ? 9 : 6)
                            .overlay(Circle().stroke(Color.white, lineWidth: 2))
                            .position(point)
                    }
                } else {
                    Rectangle()
                        .fill(Color(UIColor.systemGray5))
                }
            }
        }
    }

    private func yPosition(for value: Double, maxValue: Double, height: CGFloat) -> CGFloat {
        guard maxValue > 0 else {
            return height * 0.75
        }
        let normalized = value / maxValue
        return height * (0.15 + (1 - normalized) * 0.7)
    }
}

private struct DonutChartView: View {
    let segments: [MuscleSegment]
    let accentColor: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color(UIColor.systemGray5), lineWidth: 10)

            ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                Circle()
                    .trim(from: startPoint(for: index), to: endPoint(for: index))
                    .stroke(segment.color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
    }

    private func startPoint(for index: Int) -> CGFloat {
        let total = segments.reduce(0.0) { $0 + $1.percentage }
        guard total > 0 else {
            return 0
        }
        let previous = segments.prefix(index).reduce(0.0) { $0 + $1.percentage }
        return CGFloat(previous / total)
    }

    private func endPoint(for index: Int) -> CGFloat {
        let total = segments.reduce(0.0) { $0 + $1.percentage }
        guard total > 0 else {
            return 0
        }
        let current = segments.prefix(index + 1).reduce(0.0) { $0 + $1.percentage }
        return CGFloat(current / total)
    }
}
