import SwiftUI
import UIKit

// 訓練記錄視圖
struct TrainingLogView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var dataManager: DataManager
    @State private var selectedDate = Date()
    @State private var addSetRequest: AddSetRequest?
    @State private var editingRow: SetRow?
    @State private var rowPendingDeletion: SetRow?
    @State private var showingCalendar = false
    @State private var showingWheel = false
    @State private var isEditingSets = false
    
    var body: some View {
        VStack(spacing: 0) {
            headerView
                .simultaneousGesture(
                    DragGesture(minimumDistance: 20)
                        .onEnded { value in
                            handleWeekSwipe(value)
                        }
                )

            ScrollView {
                VStack(spacing: 16) {
                    daySummaryHeader

                    let groups = equipmentGroups(for: selectedDate)
                    if groups.isEmpty {
                        emptyStateCard
                    } else {
                        ForEach(groups) { group in
                            workoutCard(for: group)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 20)
            }

        }
        .background(Color(UIColor.systemGroupedBackground))
        .navigationBarHidden(true)
        .safeAreaInset(edge: .bottom) {
            Button(action: {
                addSetRequest = AddSetRequest()
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "figure.strengthtraining.traditional")
                    Text(L("開始新動作"))
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.customAccent)
                .foregroundColor(.white)
                .cornerRadius(16)
                .shadow(color: Color.customAccent.opacity(0.2), radius: 8, x: 0, y: 4)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(UIColor.systemGroupedBackground).opacity(0.95))
        }
        .sheet(isPresented: $showingCalendar) {
            CalendarSheetView(
                selectedDate: $selectedDate,
                dataManager: dataManager,
                isPresented: $showingCalendar
            )
        }
        .sheet(isPresented: $showingWheel) {
            FitnessWheelView(isPresented: $showingWheel)
        }
        .navigationDestination(item: $addSetRequest) { request in
            AddTrainingSetView(
                dataManager: dataManager,
                date: selectedDate,
                preselectedNfcTagId: request.nfcTagId,
                preselectedEquipment: request.equipment,
                preselectedMainMuscle: request.mainMuscle,
                preselectedSubMuscle: request.subMuscle,
                preselectedVariant: request.variant
            )
            .id(request.id)
        }
        .sheet(item: $editingRow) { row in
            EditSetView(set: row.info) { updated in
                dataManager.updateSet(trainingSetId: row.trainingSetId, setIndex: row.setIndex, with: updated)
            }
        }
        .alert(L("刪除這一組？"), isPresented: Binding(
            get: { rowPendingDeletion != nil },
            set: { if !$0 { rowPendingDeletion = nil } }
        ), presenting: rowPendingDeletion) { row in
            Button(L("刪除"), role: .destructive) {
                dataManager.deleteSet(trainingSetId: row.trainingSetId, setIndex: row.setIndex)
            }
            Button(L("取消"), role: .cancel) {}
        } message: { _ in
            Text(L("刪除後無法復原。"))
        }
        .onChange(of: appState.pendingNfcTagId, initial: true) { _, tagId in
            guard let tagId else { return }
            // 用完即清除，下次掃描（包含同一個 Tag）才會再次觸發。
            appState.pendingNfcTagId = nil
            showingCalendar = false
            showingWheel = false
            editingRow = nil
            selectedDate = Date()
            addSetRequest = AddSetRequest(nfcTagId: tagId)
        }
        .onChange(of: selectedDate) { _, _ in
            isEditingSets = false
        }
        .onDisappear {
            isEditingSets = false
        }
    }

    private var headerView: some View {
        VStack(spacing: 12) {
            HStack {
                HStack(spacing: 8) {
                    Button(action: {
                        showingCalendar = true
                    }) {
                        Image(systemName: "calendar")
                            .foregroundColor(.customAccent)
                    }
                }
                .frame(width: 64, alignment: .leading)

                Text(L("訓練記錄"))
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .center)

                HStack(spacing: 8) {
                    Button(action: {
                        selectedDate = Date()
                    }) {
                        Text(L("今天"))
                            .font(.subheadline.bold())
                            .foregroundColor(Calendar.current.isDateInToday(selectedDate) ? .secondary : .customAccent)
                    }
                    .disabled(Calendar.current.isDateInToday(selectedDate))

                    Button(action: {
                        showingWheel = true
                    }) {
                        Image(systemName: "sparkles")
                            .foregroundColor(.orange)
                    }
                }
                .frame(width: 64, alignment: .trailing)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            weekStrip
        }
        .background(Color.cardBackground)
    }

    private var weekStrip: some View {
        GeometryReader { geometry in
            let totalSpacing: CGFloat = 8 * 6
            let totalPadding: CGFloat = 32
            let cellWidth = max(36, (geometry.size.width - totalSpacing - totalPadding) / 7)

            HStack(spacing: 8) {
                ForEach(weekDates(for: selectedDate), id: \.self) { date in
                    let isSelected = Calendar.current.isDate(date, inSameDayAs: selectedDate)
                    VStack(spacing: 4) {
                        Text(weekdayString(for: date))
                            .font(.caption2)
                            .foregroundColor(isSelected ? .white.opacity(0.8) : .secondary)
                        Text("\(Calendar.current.component(.day, from: date))")
                            .font(.subheadline.bold())
                            .foregroundColor(isSelected ? .white : .primary)
                        if hasTrainingLog(on: date) {
                            Circle()
                                .fill(isSelected ? Color.white : Color.customAccent)
                                .frame(width: 4, height: 4)
                        }
                    }
                    .frame(width: cellWidth, height: 60)
                    .background(isSelected ? Color.customAccent : Color.cardBackground)
                    .cornerRadius(14)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color.gray.opacity(0.15), lineWidth: isSelected ? 0 : 1)
                    )
                    .shadow(color: isSelected ? Color.customAccent.opacity(0.2) : Color.clear, radius: 4, x: 0, y: 2)
                    .onTapGesture {
                        selectedDate = date
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .frame(height: 72)
    }

    private var daySummaryHeader: some View {
        HStack {
            Text(L("今日訓練內容"))
                .font(.title3.bold())
            Spacer()
            Text(formatDaySummaryDate(selectedDate))
                .font(.footnote)
                .foregroundColor(.secondary)
            Button(L(isEditingSets ? "完成" : "編輯")) {
                isEditingSets.toggle()
            }
            .font(.footnote.bold())
            .foregroundColor(.customAccent)
        }
    }

    private var emptyStateCard: some View {
        HStack {
            Text(L("當日尚無訓練記錄"))
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 16)
        .background(Color.cardBackground)
        .cornerRadius(18)
        .shadow(color: Color.black.opacity(0.03), radius: 6, x: 0, y: 2)
    }

    private func workoutCard(for group: EquipmentGroup) -> some View {
        let sections = trainingSetSections(for: group)
        return VStack(spacing: 0) {
            HStack(spacing: 16) {
                cardThumbnail(for: group.equipment)
                    .frame(width: 72, height: 72, alignment: .leading)

                VStack(alignment: .leading, spacing: 6) {
                    Text(group.equipment.name)
                        .font(.headline)
                }

                Spacer(minLength: 0)
            }
            .padding(16)

            VStack(spacing: 0) {
                ForEach(Array(sections.enumerated()), id: \.element.id) { sectionIndex, section in
                    VStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .center, spacing: 8) {
                                Text(section.displayTitle)
                                    .font(.subheadline.bold())
                                    .foregroundColor(.primary)
                                sectionTags(for: section)
                            }

                            HStack(spacing: 0) {
                                tableHeader(L("組數"))
                                tableHeader(weightColumnTitle)
                                tableHeader(L("次數"))
                                tableHeader(L("時間"))
                                if isEditingSets {
                                    actionColumnHeader
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color(UIColor.systemGray6))
                            .cornerRadius(12)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                        .padding(.bottom, 8)

                        ForEach(section.rows.indices, id: \.self) { index in
                            let row = section.rows[index]
                            HStack(spacing: 0) {
                                tableCell("\(row.index)")
                                tableCell(displayWeight(row.info.weight))
                                tableCell("\(row.info.reps)")
                                tableCell(row.timeString, isSecondary: true)
                                if isEditingSets {
                                    HStack(spacing: 0) {
                                        Button(action: { editingRow = row }) {
                                            Image(systemName: "pencil")
                                                .frame(width: actionColumnWidth / 2, height: 32)
                                                .contentShape(Rectangle())
                                        }
                                        .accessibilityLabel(Text(L("修改組數")))
                                        Button(action: { rowPendingDeletion = row }) {
                                            Image(systemName: "trash")
                                                .foregroundColor(.red)
                                                .frame(width: actionColumnWidth / 2, height: 32)
                                                .contentShape(Rectangle())
                                        }
                                        .accessibilityLabel(Text(L("刪除")))
                                    }
                                    .font(.footnote)
                                    .foregroundColor(.customAccent)
                                    .frame(width: actionColumnWidth)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(index == section.rows.count - 1 ? Color.customAccent.opacity(0.04) : Color.cardBackground)
                            if index != section.rows.count - 1 {
                                Divider().padding(.leading, 16)
                            }
                        }

                        Button(action: {
                            addSetRequest = AddSetRequest(
                                equipment: group.equipment,
                                mainMuscle: section.mainMuscle,
                                subMuscle: section.subMuscle,
                                variant: section.variant
                            )
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                Text(section.addButtonTitle)
                                    .font(.caption.bold())
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.gray.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [4]))
                            )
                            .foregroundColor(.customAccent)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                    }
                    if sectionIndex != sections.count - 1 {
                        Divider()
                            .padding(.horizontal, 16)
                    }
                }
            }
        }
        .background(Color.cardBackground)
        .cornerRadius(20)
        .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 3)
    }

    private func cardThumbnail(for equipment: Equipment) -> some View {
        StoredImageView(imageName: equipment.imageName, maxPixels: 300)
        .frame(width: 72, height: 72)
        .background(Color(UIColor.systemGray5))
        .cornerRadius(12)
        .clipped()
    }

    private func tableHeader(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
    }

    private func tableCell(_ text: String, isSecondary: Bool = false) -> some View {
        Text(text)
            .font(.footnote)
            .monospacedDigit()
            .foregroundColor(isSecondary ? .secondary : .primary)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
    }

    private var actionColumnHeader: some View {
        Color.clear
            .frame(width: actionColumnWidth)
    }

    private var actionColumnWidth: CGFloat {
        72
    }

    private func tagView(text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.12))
            .foregroundColor(color == Color(UIColor.systemGray5) ? .secondary : color)
            .cornerRadius(6)
    }

    @ViewBuilder
    private func sectionTags(for section: TrainingSetSection) -> some View {
        if !section.mainMuscle.isEmpty {
            tagView(text: BodyPart.label(section.mainMuscle), color: colorForMuscle(section.mainMuscle))
        }
        if let subMuscle = section.subMuscle, !subMuscle.isEmpty {
            tagView(text: subMuscle, color: colorForMuscle(subMuscle))
        }
    }

    private func weekDates(for date: Date) -> [Date] {
        let calendar = Calendar.current
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else {
            return [date]
        }
        return (0..<7).compactMap { day in
            calendar.date(byAdding: .day, value: day, to: interval.start)
        }
    }

    private func hasTrainingLog(on date: Date) -> Bool {
        dataManager.trainingLog(on: date) != nil
    }

    private func handleWeekSwipe(_ value: DragGesture.Value) {
        let horizontal = value.translation.width
        let vertical = value.translation.height
        let threshold: CGFloat = 50

        guard abs(horizontal) > abs(vertical) else {
            return
        }

        if horizontal <= -threshold {
            shiftWeek(by: 1)
        } else if horizontal >= threshold {
            shiftWeek(by: -1)
        }
    }

    private func shiftWeek(by offset: Int) {
        guard let newDate = Calendar.current.date(byAdding: .weekOfYear, value: offset, to: selectedDate) else {
            return
        }
        selectedDate = newDate
    }

    private func weekdayString(for date: Date) -> String {
        AppDateFormat.string(from: date, template: "EEE")
    }

    private func formatDaySummaryDate(_ date: Date) -> String {
        AppDateFormat.string(from: date, template: "yMMMd")
    }

    private func trainingSetSections(for group: EquipmentGroup) -> [TrainingSetSection] {
        var sections: [TrainingSetSection] = []

        for trainingSet in group.trainingSets {
            let identity = TrainingSetSectionIdentity(
                mainMuscle: trainingSet.mainMuscle,
                subMuscle: normalizedOptionalText(trainingSet.subMuscle),
                variant: normalizedOptionalText(trainingSet.variant)
            )

            var rows: [SetRow] = []
            for (index, set) in trainingSet.sets.enumerated() {
                rows.append(SetRow(
                    index: index + 1,
                    info: set,
                    timeString: formatTime(set.time),
                    trainingSetId: trainingSet.id,
                    setIndex: index
                ))
            }

            if let existingIndex = sections.firstIndex(where: { $0.identity == identity }) {
                let nextIndexStart = sections[existingIndex].rows.count + 1
                let adjustedRows = rows.enumerated().map { rowIndex, row in
                    SetRow(
                        index: nextIndexStart + rowIndex,
                        info: row.info,
                        timeString: row.timeString,
                        trainingSetId: row.trainingSetId,
                        setIndex: row.setIndex
                    )
                }
                sections[existingIndex].rows.append(contentsOf: adjustedRows)
            } else {
                sections.append(
                    TrainingSetSection(
                        identity: identity,
                        mainMuscle: trainingSet.mainMuscle,
                        subMuscle: normalizedOptionalText(trainingSet.subMuscle),
                        variant: normalizedOptionalText(trainingSet.variant),
                        rows: rows
                    )
                )
            }
        }

        return sections
    }

    private func normalizedOptionalText(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        return text
    }

    private struct SetRow: Identifiable {
        let id = UUID()
        let index: Int
        let info: SetInfo
        let timeString: String
        let trainingSetId: UUID
        let setIndex: Int
    }

    private struct TrainingSetSection: Identifiable {
        let id = UUID()
        let identity: TrainingSetSectionIdentity
        let mainMuscle: String
        let subMuscle: String?
        let variant: String?
        var rows: [SetRow]

        var displayTitle: String {
            if let variant {
                return variant
            }
            if let subMuscle {
                return subMuscle
            }
            return BodyPart.label(mainMuscle)
        }

        var addButtonTitle: String {
            if let name = variant ?? subMuscle {
                return L("新增%@組數", name)
            }
            return L("新增組數")
        }
    }

    private struct TrainingSetSectionIdentity: Hashable {
        let mainMuscle: String
        let subMuscle: String?
        let variant: String?
    }

    /// 每次開啟新增畫面都是新的請求，因此 id 不重複，畫面狀態也會重設。
    private struct AddSetRequest: Identifiable, Hashable {
        let id = UUID()
        var nfcTagId: String?
        var equipment: Equipment?
        var mainMuscle: String?
        var subMuscle: String?
        var variant: String?
    }

    private func equipmentGroups(for date: Date) -> [EquipmentGroup] {
        guard let log = dataManager.trainingLog(on: date) else {
            return []
        }

        var orderedEquipmentIds: [UUID] = []
        for set in log.sets where !orderedEquipmentIds.contains(set.equipment.id) {
            orderedEquipmentIds.append(set.equipment.id)
        }

        return orderedEquipmentIds.compactMap { equipmentId in
            let sets = log.sets.filter { $0.equipment.id == equipmentId }
            guard let equipment = sets.first?.equipment else {
                return nil
            }
            return EquipmentGroup(id: equipment.id, equipment: equipment, trainingSets: sets)
        }
    }

    private func displayWeight(_ weightInKg: Double) -> String {
        guard weightInKg > 0 else { return L("徒手") }
        return WeightUnit.format(dataManager.preferredWeightUnit.fromKilograms(weightInKg))
    }

    private var weightColumnTitle: String {
        L(dataManager.preferredWeightUnit == .kg ? "重量 (kg)" : "重量 (lb)")
    }

    private func formatTime(_ minutes: Int) -> String {
        let normalized = max(0, minutes)
        let hour = normalized / 60
        let minute = normalized % 60
        return String(format: "%02d:%02d", hour, minute)
    }

    private func colorForMuscle(_ muscleName: String) -> Color {
        if let muscle = dataManager.muscles.first(where: { $0.name == muscleName }) {
            return Color(hex: muscle.color) ?? .gray
        } else if let muscle = dataManager.muscles.first(where: { $0.subMuscles.contains(where: { $0.name == muscleName }) }),
                  let subMuscle = muscle.subMuscles.first(where: { $0.name == muscleName }) {
            return Color(hex: subMuscle.color) ?? .gray
        }
        return .gray
    }
}

struct EquipmentGroup: Identifiable {
    let id: UUID
    let equipment: Equipment
    let trainingSets: [TrainingSet]
}

private struct WheelOption: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let color: Color
}

private struct WheelSliceShape: Shape {
    let startAngle: Angle
    let endAngle: Angle
    let innerRadiusRatio: CGFloat
    let outerRadiusExtension: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerRadius = (min(rect.width, rect.height) / 2) + outerRadiusExtension
        let innerRadius = outerRadius * innerRadiusRatio

        var path = Path()
        path.addArc(
            center: center,
            radius: outerRadius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: false
        )
        path.addArc(
            center: center,
            radius: innerRadius,
            startAngle: endAngle,
            endAngle: startAngle,
            clockwise: true
        )
        path.closeSubpath()
        return path
    }
}

private struct FitnessWheelView: View {
    @Binding var isPresented: Bool
    @State private var rotation: Double = 0
    @State private var isSpinning = false
    @State private var showResult = false
    @State private var selectedOption: WheelOption?
    @State private var ringSpin = false

    private let options: [WheelOption] = [
        WheelOption(title: L("去運動！"), subtitle: L("今天是爆發日"), color: Color.customAccent),
        WheelOption(title: L("輕量運動"), subtitle: L("維持節奏"), color: Color(UIColor.systemOrange)),
        WheelOption(title: L("超級組訓練"), subtitle: L("挑戰極限"), color: Color(UIColor.systemPink)),
        WheelOption(title: L("休息一天"), subtitle: L("恢復也是訓練"), color: Color(UIColor.systemIndigo)),
    ]

    var body: some View {
        ZStack {
            Color(UIColor.systemGroupedBackground)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                HStack {
                    Spacer()
                    Button(action: { isPresented = false }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 32, height: 32)
                            .background(Color.black.opacity(0.35))
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                Spacer()

                VStack(spacing: 16) {
                    VStack(spacing: 6) {
                        Text("Fitness Wheel")
                            .font(.title2.bold())
                        Text(L("今天運動抽籤"))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .offset(y: -40)

                    ZStack {
                        wheelView
                            .frame(width: 260, height: 260)
                            .rotationEffect(.degrees(rotation))
                    }
                    .overlay(alignment: .top) {
                        pointerView
                            .offset(y: -45)
                    }

                    Button(action: spin) {
                        Text(L(isSpinning ? "旋轉中..." : "開始抽"))
                            .font(.headline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.customAccent)
                            .foregroundColor(.white)
                            .cornerRadius(24)
                            .shadow(color: Color.customAccent.opacity(0.3), radius: 10, x: 0, y: 6)
                    }
                    .disabled(isSpinning)
                    .padding(.top, 20)
                }
                .padding(.horizontal, 24)

                Spacer()
            }

            if showResult, let option = selectedOption {
                resultOverlay(option: option)
            }
        }
        .onAppear {
            ringSpin = true
        }
    }

    private func spin() {
        guard !isSpinning else { return }
        isSpinning = true
        showResult = false

        let count = options.count
        let segment = 360.0 / Double(count)
        let targetIndex = Int.random(in: 0..<count)
        let current = rotation.truncatingRemainder(dividingBy: 360)
        let desiredCenter = -segment * (Double(targetIndex) + 0.5)
        let jitter = Double.random(in: -segment * 0.35 ... segment * 0.35)
        let desired = desiredCenter + jitter
        let delta = desired - current
        let turns = 5.0
        let finalRotation = rotation + (360 * turns) + delta

        withAnimation(.timingCurve(0.2, 0.9, 0.1, 1.0, duration: 4.0)) {
            rotation = finalRotation
        }

        selectedOption = options[targetIndex]
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.1) {
            showResult = true
            isSpinning = false
        }
    }

    private var wheelView: some View {
        GeometryReader { geometry in
            ZStack {
                Circle()
                    .stroke(Color.customAccent.opacity(0.2), lineWidth: 12)

                ForEach(options.indices, id: \.self) { index in
                    wheelSlice(for: index)
                    wheelLabel(for: index, in: geometry.size)
                }

                Circle()
                    .stroke(style: StrokeStyle(lineWidth: 6, lineCap: .round, dash: [8, 10]))
                    .foregroundColor(Color.customAccent.opacity(0.4))
                    .rotationEffect(.degrees(ringSpin ? 360 : 0))
                    .animation(.linear(duration: 10).repeatForever(autoreverses: false), value: ringSpin)

                VStack(spacing: 6) {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.system(size: 40, weight: .bold))
                        .foregroundColor(.customAccent)
                    Text("SPIN")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func wheelSlice(for index: Int) -> some View {
        WheelSliceShape(
            startAngle: wheelStartAngle(for: index),
            endAngle: wheelEndAngle(for: index),
            innerRadiusRatio: 0.66,
            outerRadiusExtension: 10
        )
        .fill(options[index].color.opacity(0.8))
    }

    private func wheelLabel(for index: Int, in size: CGSize) -> some View {
        let point = wheelLabelPosition(for: index, in: size)
        return Text(options[index].title)
            .font(.caption2.bold())
            .foregroundColor(.primary)
            .position(point)
    }

    private func wheelStartAngle(for index: Int) -> Angle {
        Angle(degrees: -90 + (Double(index) * wheelSegmentAngle))
    }

    private func wheelEndAngle(for index: Int) -> Angle {
        Angle(degrees: -90 + (Double(index + 1) * wheelSegmentAngle))
    }

    private func wheelLabelPosition(for index: Int, in size: CGSize) -> CGPoint {
        let radius = min(size.width, size.height) * 0.34
        let angle = CGFloat((-90 + (Double(index) + 0.5) * wheelSegmentAngle) * .pi / 180)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)

        return CGPoint(
            x: center.x + CGFloat(cos(angle)) * radius,
            y: center.y + CGFloat(sin(angle)) * radius
        )
    }

    private var wheelSegmentAngle: Double {
        360.0 / Double(options.count)
    }

    private var pointerView: some View {
        Image(systemName: "triangle.fill")
            .font(.system(size: 18, weight: .bold))
            .foregroundColor(.customAccent)
            .rotationEffect(.degrees(180))
            .padding(.top, 6)
    }

    private func resultOverlay(option: WheelOption) -> some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                VStack(spacing: 16) {
                    Circle()
                        .fill(option.color.opacity(0.15))
                        .frame(width: 90, height: 90)
                        .overlay(
                            Image(systemName: "trophy.fill")
                                .font(.system(size: 40, weight: .bold))
                                .foregroundColor(option.color)
                        )

                    Text(option.title)
                        .font(.title.bold())
                        .foregroundColor(.white)

                    Text(option.subtitle)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.85))
                        .multilineTextAlignment(.center)

                    Button(action: {
                        showResult = false
                    }) {
                        Text(L("關閉"))
                            .font(.headline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(option.color)
                            .foregroundColor(.white)
                            .cornerRadius(18)
                    }
                }
                .padding(24)
            }
            .frame(maxWidth: 340)
            .background(option.color.opacity(0.12))
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(option.color.opacity(0.25), lineWidth: 1)
            )
            .padding(.horizontal, 20)
        }
    }
}

struct CalendarSheetView: View {
    @Binding var selectedDate: Date
    @ObservedObject var dataManager: DataManager
    @Binding var isPresented: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Button(L("取消")) {
                        isPresented = false
                    }
                    .foregroundColor(.customAccent)
                    .font(.system(size: 17, weight: .medium))

                    Spacer()

                    Text(L("選擇日期"))
                        .font(.system(size: 17, weight: .bold))

                    Spacer()

                    Button(L("完成")) {
                        isPresented = false
                    }
                    .foregroundColor(.customAccent)
                    .font(.system(size: 17, weight: .semibold))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .background(Color(UIColor.systemBackground))
                .overlay(
                    Rectangle()
                        .frame(height: 1)
                        .foregroundColor(Color(UIColor.separator)),
                    alignment: .bottom
                )

                CustomDatePicker(
                    selectedDate: $selectedDate,
                    dataManager: dataManager,
                    onDateDoubleTapped: { date in
                        selectedDate = date
                        isPresented = false
                    }
                )
                .padding(.vertical, 20)
                .padding(.horizontal, 20)
            }
            .background(Color(UIColor.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
            .padding(.horizontal, 16)
            .shadow(color: Color.black.opacity(0.18), radius: 24, x: 0, y: 16)
        }
    }
}

struct CustomDatePicker: View {
    @Binding var selectedDate: Date
    @ObservedObject var dataManager: DataManager
    var onDateDoubleTapped: (Date) -> Void
    
    @State private var currentMonth: Date = Date()
    
    let days: [String] = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
    let columns = Array(repeating: GridItem(.flexible()), count: 7)
    
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text(extractYearMonth())
                    .font(.system(size: 20, weight: .bold))
                Spacer()
                HStack(spacing: 16) {
                    Button(action: { currentMonth = getPreviousMonth() }) {
                        Image(systemName: "chevron.left")
                            .foregroundColor(.customAccent)
                    }
                    Button(action: { currentMonth = getNextMonth() }) {
                        Image(systemName: "chevron.right")
                            .foregroundColor(.customAccent)
                    }
                }
            }

            HStack {
                ForEach(days, id: \.self) { day in
                    Text(day)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(extractDates()) { dateValue in
                    DayCell(
                        dateValue: dateValue,
                        selectedDate: $selectedDate,
                        dataManager: dataManager,
                        onDateDoubleTapped: onDateDoubleTapped
                    )
                }
            }
        }
        .onAppear {
            currentMonth = selectedDate
        }
    }
    
    func extractDates() -> [DateValue] {
        let calendar = Calendar.current

        guard let currentMonth = calendar.dateInterval(of: .month, for: self.currentMonth) else {
            return []
        }

        let monthStart = currentMonth.start
        let monthEnd = currentMonth.end

        let numberOfDays = calendar.dateComponents([.day], from: monthStart, to: monthEnd).day ?? 0
        let firstWeekday = calendar.component(.weekday, from: monthStart)

        var days: [DateValue] = []

        if let previousMonth = calendar.date(byAdding: .month, value: -1, to: monthStart),
           let previousInterval = calendar.dateInterval(of: .month, for: previousMonth) {
            let previousMonthDays = calendar.dateComponents([.day], from: previousInterval.start, to: previousInterval.end).day ?? 0
            let leadingDays = max(0, firstWeekday - 1)
            if leadingDays > 0 {
                let startDay = previousMonthDays - leadingDays + 1
                for day in startDay...previousMonthDays {
                    if let date = calendar.date(byAdding: .day, value: day - 1, to: previousInterval.start) {
                        days.append(DateValue(day: day, date: date, isCurrentMonth: false))
                    }
                }
            }
        }

        for day in 1...numberOfDays {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: monthStart) {
                days.append(DateValue(day: day, date: date, isCurrentMonth: true))
            }
        }

        let remainder = days.count % 7
        if remainder != 0 {
            let needed = 7 - remainder
            for day in 1...needed {
                if let date = calendar.date(byAdding: .day, value: day - 1, to: monthEnd) {
                    days.append(DateValue(day: day, date: date, isCurrentMonth: false))
                }
            }
        }

        return days
    }
    
    func extractYearMonth() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: currentMonth)
    }
    
    func getPreviousMonth() -> Date {
        let calendar = Calendar.current
        return calendar.date(byAdding: .month, value: -1, to: currentMonth)!
    }
    
    func getNextMonth() -> Date {
        let calendar = Calendar.current
        return calendar.date(byAdding: .month, value: 1, to: currentMonth)!
    }
}

struct DayCell: View {
    let dateValue: DateValue
    @Binding var selectedDate: Date
    @ObservedObject var dataManager: DataManager
    var onDateDoubleTapped: (Date) -> Void

    @State private var lastTapTime: Date?
    @State private var lastTappedDate: Date?

    var body: some View {
        Button(action: handleTap) {
            Text("\(dateValue.day)")
                .font(.system(size: 14, weight: isSelectedDate() ? .bold : .medium))
                .foregroundColor(textColor())
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(
                    Circle()
                        .fill(isSelectedDate() ? Color.customAccent : Color.clear)
                        .frame(width: 36, height: 36)
                )
                .overlay(alignment: .bottom) {
                    if hasTrainingLog() && !isSelectedDate() {
                        Circle()
                            .fill(Color.customAccent.opacity(0.6))
                            .frame(width: 4, height: 4)
                            .offset(y: 6)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private func handleTap() {
        let now = Date()

        if let lastTap = lastTapTime,
           let lastDate = lastTappedDate,
           now.timeIntervalSince(lastTap) < 0.5 &&
           Calendar.current.isDate(lastDate, inSameDayAs: dateValue.date) {
            onDateDoubleTapped(dateValue.date)
            lastTapTime = nil
            lastTappedDate = nil
        } else {
            selectedDate = dateValue.date
            lastTapTime = now
            lastTappedDate = dateValue.date
        }
    }

    private func isSelectedDate() -> Bool {
        Calendar.current.isDate(dateValue.date, inSameDayAs: selectedDate)
    }

    private func hasTrainingLog() -> Bool {
        dataManager.trainingLogs.contains { log in
            Calendar.current.isDate(log.date, inSameDayAs: dateValue.date)
        }
    }

    private func textColor() -> Color {
        if isSelectedDate() {
            return .white
        }
        return dateValue.isCurrentMonth ? .primary : .secondary
    }
}

struct DateValue: Identifiable {
    var id = UUID()
    var day: Int
    var date: Date
    var isCurrentMonth: Bool
}
