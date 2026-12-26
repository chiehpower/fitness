import SwiftUI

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
    /// 使用者手動展開或收合的器材；沒有手動操作時展開最新一組所屬的器材。
    @State private var expandedOverride: Set<UUID>?

    var body: some View {
        let groups = equipmentGroups
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                header
                weekStrip
            }
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 20).onEnded(handleWeekSwipe))

            ScrollView {
                VStack(spacing: 10) {
                    if groups.isEmpty {
                        emptyState
                    } else {
                        summary(groups)
                        ForEach(groups) { workoutCard(for: $0, in: groups) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 20)
            }
        }
        .foregroundStyle(Theme.text)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom) {
            Button(L("開始新動作")) { addSetRequest = AddSetRequest() }
                .buttonStyle(PrimaryButtonStyle(height: 56))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Theme.background)
        }
        .sheet(isPresented: $showingCalendar) {
            CalendarSheetView(selectedDate: $selectedDate, dataManager: dataManager)
        }
        .sheet(isPresented: $showingWheel) {
            FitnessWheelView()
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
            EditSetView(number: row.index, set: row.info) { updated in
                dataManager.updateSet(trainingSetId: row.trainingSetId, setIndex: row.setIndex, with: updated)
            } onDelete: {
                dataManager.deleteSet(trainingSetId: row.trainingSetId, setIndex: row.setIndex)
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
            expandedOverride = nil
        }
        .onDisappear { isEditingSets = false }
    }

    // MARK: - 日期

    private var header: some View {
        HStack(alignment: .bottom) {
            HStack(alignment: .bottom, spacing: 10) {
                Text("\(Calendar.current.component(.day, from: selectedDate))")
                    .font(.number(88, weight: .heavy))
                    .frame(height: 68)
                VStack(alignment: .leading, spacing: 2) {
                    Text(AppDateFormat.string(from: selectedDate, template: "MMM"))
                        .font(.callout.bold())
                    if isToday {
                        Text(L("%@，今天", weekday(selectedDate)))
                            .font(.callout)
                            .foregroundStyle(Theme.secondaryText)
                    } else {
                        Button { selectedDate = Date() } label: {
                            Text(L("回到今天"))
                                .font(.callout.bold())
                                .foregroundStyle(Theme.accent)
                                .contentShape(Rectangle().inset(by: -10))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            Spacer()
            IconButton(systemImage: "calendar", label: L("選擇日期")) { showingCalendar = true }
            IconButton(systemImage: "circle.circle", label: L("今天運動抽籤")) { showingWheel = true }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    private var weekStrip: some View {
        HStack(spacing: 4) {
            ForEach(weekDates, id: \.self) { date in
                let isSelected = Calendar.current.isDate(date, inSameDayAs: selectedDate)
                let isTrained = dataManager.trainingLog(on: date) != nil
                Button { selectedDate = date } label: {
                    VStack(spacing: 2) {
                        Text(date.formatted(.dateTime.weekday(.narrow).locale(LocalizationSupport.currentLocale)))
                            .font(.caption)
                        Text("\(Calendar.current.component(.day, from: date))")
                            .font(.number(24))
                        Capsule()
                            .fill(isTrained ? (isSelected ? Theme.ink : Theme.accent) : .clear)
                            .frame(width: 16, height: 4)
                    }
                    .foregroundStyle(isSelected ? Theme.ink : Theme.text)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .background(isSelected ? Theme.accent : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(AppDateFormat.string(from: date, template: "MMMdEEEE")))
                .accessibilityValue(Text(isTrained ? L("有訓練記錄") : ""))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 12)
    }

    private var isToday: Bool { Calendar.current.isDateInToday(selectedDate) }

    private func weekday(_ date: Date) -> String {
        AppDateFormat.string(from: date, template: "EEE")
    }

    private var weekDates: [Date] {
        guard let interval = Calendar.current.dateInterval(of: .weekOfYear, for: selectedDate) else { return [selectedDate] }
        return (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: interval.start) }
    }

    private func handleWeekSwipe(_ value: DragGesture.Value) {
        let horizontal = value.translation.width
        guard abs(horizontal) > abs(value.translation.height), abs(horizontal) >= 50,
              let date = Calendar.current.date(byAdding: .weekOfYear, value: horizontal < 0 ? 1 : -1, to: selectedDate) else { return }
        selectedDate = date
    }

    // MARK: - 訓練內容

    private var emptyState: some View {
        VStack(spacing: 16) {
            // 還沒裝上槓片的空槓。
            Capsule()
                .fill(Theme.line)
                .frame(width: 180, height: 6)
                .overlay {
                    HStack(spacing: 120) {
                        RoundedRectangle(cornerRadius: 3).frame(width: 7, height: 24)
                        RoundedRectangle(cornerRadius: 3).frame(width: 7, height: 24)
                    }
                    .foregroundStyle(Theme.plate)
                }
                .frame(height: 40)
                .accessibilityHidden(true)
            Text(L("當日尚無訓練記錄"))
                .font(.callout)
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 72)
    }

    private func summary(_ groups: [EquipmentGroup]) -> some View {
        HStack {
            Text(L("%d 個動作，%d 組", groups.count, groups.reduce(0) { $0 + $1.sets.count }))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button(L(isEditingSets ? "完成" : "編輯")) { isEditingSets.toggle() }
                .font(.subheadline.bold())
                .foregroundStyle(Theme.accent)
                .frame(minWidth: 44, minHeight: 44)
        }
    }

    @ViewBuilder
    private func workoutCard(for group: EquipmentGroup, in groups: [EquipmentGroup]) -> some View {
        let isExpanded = expandedIds(groups).contains(group.id)
        let dayMax = groups.flatMap(\.sets).map(\.weight).max() ?? 0
        VStack(spacing: 0) {
            Button { toggle(group.id, in: groups) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(group.equipment.name)
                            .font(isExpanded ? .title3.weight(.heavy) : .headline)
                        if let subtitle = isExpanded ? expandedSubtitle(group) : collapsedSubtitle(group) {
                            Text(subtitle)
                                .font(.footnote)
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    PlateStrip(
                        weights: group.sets.map(\.weight),
                        maxWeight: dayMax,
                        height: isExpanded ? 46 : 36,
                        plateWidth: isExpanded ? 11 : 8,
                        highlightsLast: isExpanded
                    )
                    if groups.count > 1 {
                        Image(systemName: "chevron.down")
                            .font(.footnote.bold())
                            .foregroundStyle(Theme.secondaryText)
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, isExpanded ? 12 : 10)
                .frame(minHeight: 60)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(L(isExpanded ? "已展開" : "已收合")))

            if isExpanded {
                let sections = trainingSetSections(for: group)
                VStack(spacing: 16) {
                    ForEach(sections) { section in
                        sectionView(section, equipment: group.equipment, showsTitle: sections.count > 1)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
        }
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func sectionView(_ section: TrainingSetSection, equipment: Equipment, showsTitle: Bool) -> some View {
        VStack(spacing: 0) {
            if showsTitle {
                Text(section.identity.title)
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 6)
            }
            ForEach(section.rows) { row in
                setRow(row, isLatest: row.isLatestOfDay)
            }
            Button {
                addSetRequest = AddSetRequest(
                    equipment: equipment,
                    mainMuscle: section.identity.mainMuscle,
                    subMuscle: section.identity.subMuscle,
                    variant: section.identity.variant
                )
            } label: {
                Label(L("加一組"), systemImage: "plus")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
    }

    private func setRow(_ row: SetRow, isLatest: Bool) -> some View {
        HStack(spacing: 0) {
            Text("\(row.index)")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 26, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(displayWeight(row.info.weight))
                    .font(.number(29))
                    .foregroundStyle(isLatest ? Theme.accent : Theme.text)
                if row.info.weight > 0 {
                    Text(dataManager.preferredWeightUnit.suffix)
                        .font(.number(17))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("×").font(.number(19)).foregroundStyle(Theme.secondaryText)
                Text("\(row.info.reps)").font(.number(29))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isEditingSets {
                rowButton("pencil", label: L("修改第 %d 組", row.index)) { editingRow = row }
                rowButton("trash", label: L("刪除第 %d 組", row.index), color: Theme.danger) { rowPendingDeletion = row }
            } else {
                Text(formatTime(row.info.time))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .frame(height: 44)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }

    private func rowButton(_ systemImage: String, label: String, color: Color = Theme.text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    private func expandedSubtitle(_ group: EquipmentGroup) -> String? {
        let sections = trainingSetSections(for: group)
        return sections.count == 1 ? sections[0].identity.title : nil
    }

    private func collapsedSubtitle(_ group: EquipmentGroup) -> String? {
        let heaviest = group.sets.map(\.weight).max() ?? 0
        guard heaviest > 0 else { return L("%d 組，徒手", group.sets.count) }
        return L("%d 組，最重 %@", group.sets.count, "\(displayWeight(heaviest)) \(dataManager.preferredWeightUnit.suffix)")
    }

    private func expandedIds(_ groups: [EquipmentGroup]) -> Set<UUID> {
        if let expandedOverride { return expandedOverride }
        let latest = dataManager.trainingLog(on: selectedDate)?.sets.last?.equipment.id
        return Set([latest].compactMap { $0 })
    }

    private func toggle(_ id: UUID, in groups: [EquipmentGroup]) {
        guard groups.count > 1 else { return }
        withAnimation(.snappy) {
            expandedOverride = expandedIds(groups).symmetricDifference([id])
        }
    }

    private func displayWeight(_ kilograms: Double) -> String {
        guard kilograms > 0 else { return L("徒手") }
        return WeightUnit.format(dataManager.preferredWeightUnit.fromKilograms(kilograms))
    }

    private func formatTime(_ minutes: Int) -> String {
        String(format: "%02d:%02d", max(0, minutes) / 60, max(0, minutes) % 60)
    }

    // MARK: - 資料整理

    private var equipmentGroups: [EquipmentGroup] {
        guard let log = dataManager.trainingLog(on: selectedDate) else { return [] }
        var order: [UUID] = []
        for set in log.sets where !order.contains(set.equipment.id) { order.append(set.equipment.id) }
        return order.compactMap { id in
            let sets = log.sets.filter { $0.equipment.id == id }
            return sets.first.map { EquipmentGroup(equipment: $0.equipment, trainingSets: sets) }
        }
    }

    private func trainingSetSections(for group: EquipmentGroup) -> [TrainingSetSection] {
        let latestId = dataManager.trainingLog(on: selectedDate)?.sets.last?.id
        var sections: [TrainingSetSection] = []
        for trainingSet in group.trainingSets {
            let identity = TrainingSetIdentity(trainingSet)
            if !sections.contains(where: { $0.identity == identity }) {
                sections.append(TrainingSetSection(identity: identity, rows: []))
            }
            let sectionIndex = sections.firstIndex { $0.identity == identity }!
            for (setIndex, info) in trainingSet.sets.enumerated() {
                sections[sectionIndex].rows.append(SetRow(
                    index: sections[sectionIndex].rows.count + 1,
                    info: info,
                    trainingSetId: trainingSet.id,
                    setIndex: setIndex,
                    isLatestOfDay: trainingSet.id == latestId && setIndex == trainingSet.sets.count - 1
                ))
            }
        }
        return sections
    }

    private struct EquipmentGroup: Identifiable {
        let equipment: Equipment
        let trainingSets: [TrainingSet]
        var id: UUID { equipment.id }
        var sets: [SetInfo] { trainingSets.flatMap(\.sets) }
    }

    private struct SetRow: Identifiable {
        let index: Int
        let info: SetInfo
        let trainingSetId: UUID
        let setIndex: Int
        let isLatestOfDay: Bool
        var id: String { "\(trainingSetId)-\(setIndex)" }
    }

    private struct TrainingSetSection: Identifiable {
        let identity: TrainingSetIdentity
        var rows: [SetRow]
        var id: TrainingSetIdentity { identity }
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
}

/// 同一台器材中，部位、肌群與姿勢都相同的組數視為同一個動作。
struct TrainingSetIdentity: Hashable {
    let mainMuscle: String
    let subMuscle: String?
    let variant: String?

    init(mainMuscle: String, subMuscle: String?, variant: String?) {
        self.mainMuscle = mainMuscle
        self.subMuscle = Self.normalized(subMuscle)
        self.variant = Self.normalized(variant)
    }

    init(_ set: TrainingSet) {
        self.init(mainMuscle: set.mainMuscle, subMuscle: set.subMuscle, variant: set.variant)
    }

    var title: String {
        let parts = [variant, subMuscle].compactMap { $0 }
        return parts.isEmpty ? BodyPart.label(mainMuscle) : parts.joined(separator: L("，"))
    }

    private static func normalized(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}
