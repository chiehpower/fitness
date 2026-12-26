import SwiftUI

struct AddTrainingSetView: View {
    @ObservedObject var dataManager: DataManager
    let date: Date
    var preselectedNfcTagId: String?
    var preselectedEquipment: Equipment?
    var preselectedMainMuscle: String?
    var preselectedSubMuscle: String?
    var preselectedVariant: String?

    @State private var equipment: Equipment?
    @State private var mainMuscle = ""
    @State private var subMuscle = ""
    @State private var variant = ""
    @State private var weight = 0.0
    @State private var reps = 12
    @State private var unit = WeightUnit.kg
    @State private var previous: PreviousSet?
    /// 手動調整過數值後，切換姿勢或肌群不再覆蓋。
    @State private var hasAdjusted = false
    @State private var didPrefill = false
    @State private var entry: NumberEntry?
    @State private var alertMessage: String?
    @AppStorage("weightStep") private var weightStep = 2.5
    @Environment(\.dismiss) private var dismiss

    private enum NumberEntry: String, Identifiable {
        case weight, reps
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: L("第 %d 組", setNumber), closeLabel: L("關閉"), topPadding: 8) { dismiss() }
            ScrollView {
                VStack(spacing: 12) {
                    equipmentMenu
                    HStack(spacing: 8) {
                        bodyPartField
                        optionMenu(L("肌群"), selection: $subMuscle, options: equipment?.muscleTags ?? [])
                        optionMenu(L("姿勢"), selection: $variant, options: equipment?.actions ?? [])
                    }
                    weightSection.padding(.top, 14)
                    repsSection.padding(.top, 14)
                    Text(previousText)
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                        .padding(.top, 12)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            Button(L("記下這一組"), action: save)
                .buttonStyle(PrimaryButtonStyle(height: 66))
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .foregroundStyle(Theme.text)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar, .tabBar)
        .sheet(item: $entry) { field in
            NumberEntrySheet(
                title: L(field == .weight ? "重量" : "次數"),
                allowsDecimal: field == .weight
            ) { value in
                hasAdjusted = true
                if field == .weight { weight = value } else { reps = max(1, Int(value)) }
            }
        }
        .alert(L("提示"), isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button(L("確定"), role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
        .onAppear(perform: prefill)
        .onChange(of: identity) { _, _ in
            if !hasAdjusted { applyPreviousSet() }
        }
    }

    // MARK: - 器材與分類

    private var equipmentMenu: some View {
        Menu {
            ForEach(dataManager.equipments) { item in
                Button(item.name) { select(item) }
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("器材")).font(.caption).foregroundStyle(Theme.secondaryText)
                    Text(equipment?.name ?? L("選擇"))
                        .font(.title3.weight(.heavy))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if !todaySets.isEmpty {
                    PlateStrip(weights: todaySets.map(\.weight), maxWeight: todaySets.map(\.weight).max() ?? 0)
                }
                Image(systemName: "chevron.down").font(.footnote.bold())
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 72)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// 部位由器材決定，不需要選擇。
    private var bodyPartField: some View {
        fieldLabel(L("部位"), value: mainMuscle.isEmpty ? "–" : BodyPart.label(mainMuscle), showsChevron: false)
            .accessibilityElement(children: .combine)
    }

    private func optionMenu(_ title: String, selection: Binding<String>, options: [String]) -> some View {
        Menu {
            Button(L("不指定")) { selection.wrappedValue = "" }
            ForEach(options, id: \.self) { option in
                Button(option) { selection.wrappedValue = option }
            }
        } label: {
            fieldLabel(title, value: selection.wrappedValue.isEmpty ? L("不指定") : selection.wrappedValue, showsChevron: !options.isEmpty)
        }
        .buttonStyle(.plain)
        .disabled(options.isEmpty)
    }

    private func fieldLabel(_ title: String, value: String, showsChevron: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(Theme.secondaryText)
            HStack(spacing: 4) {
                Text(value).font(.callout.bold()).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if showsChevron { Image(systemName: "chevron.down").font(.caption2.bold()) }
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - 重量與次數

    private var weightSection: some View {
        VStack(spacing: 14) {
            ValueStepper(
                name: L("重量"),
                value: weight == 0 ? L("徒手") : WeightUnit.format(weight),
                onDecrease: { adjustWeight(-weightStep) },
                onIncrease: { adjustWeight(weightStep) },
                onTapValue: { entry = .weight }
            ) {
                Menu {
                    ForEach(WeightUnit.allCases, id: \.self) { option in
                        Button(option.label) { unit = option }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(unit.suffix)
                        Image(systemName: "chevron.down").font(.caption2.bold())
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 30)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L("重量單位")))
                .accessibilityValue(Text(unit.label))
            }
            HStack(spacing: 8) {
                ForEach([1, 2.5, 5], id: \.self) { step in
                    let isSelected = step == weightStep
                    Button { weightStep = step } label: {
                        chip("±\(WeightUnit.format(step))", isSelected: isSelected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(L("每次加減 %@", WeightUnit.format(step))))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
                Button {
                    weight = 0
                    hasAdjusted = true
                } label: {
                    chip(L("徒手"), isSelected: false)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func chip(_ title: String, isSelected: Bool) -> some View {
        Text(title)
            .font(.subheadline.bold())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(isSelected ? Theme.background : Theme.text)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(isSelected ? Theme.text : Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var repsSection: some View {
        ValueStepper(
            name: L("次數"),
            value: "\(reps)",
            onDecrease: { adjustReps(-1) },
            onIncrease: { adjustReps(1) },
            onTapValue: { entry = .reps }
        ) {
            Text(L("次"))
        }
    }

    private func adjustWeight(_ delta: Double) {
        weight = WeightUnit.stepped(weight, by: delta)
        hasAdjusted = true
    }

    private func adjustReps(_ delta: Int) {
        reps = min(999, max(1, reps + delta))
        hasAdjusted = true
    }

    // MARK: - 帶入上一組

    private var identity: TrainingSetIdentity {
        TrainingSetIdentity(mainMuscle: mainMuscle, subMuscle: subMuscle, variant: variant)
    }

    private var todaySets: [SetInfo] {
        guard let equipment else { return [] }
        return (dataManager.trainingLog(on: date)?.sets ?? [])
            .filter { $0.equipment.id == equipment.id }
            .flatMap(\.sets)
    }

    /// 與訓練記錄頁的編號一致：同器材且同動作的第幾組。
    private var setNumber: Int {
        guard let equipment else { return 1 }
        return (dataManager.trainingLog(on: date)?.sets ?? [])
            .filter { $0.equipment.id == equipment.id && TrainingSetIdentity($0) == identity }
            .reduce(1) { $0 + $1.sets.count }
    }

    private var previousText: String {
        guard let previous else { return L("第一次記錄這個器材，先調整重量與次數") }
        let originalUnit = WeightUnit(rawValue: previous.info.weightUnit) ?? .kg
        let weightText = previous.info.weight > 0
            ? "\(WeightUnit.format(originalUnit.fromKilograms(previous.info.weight))) \(originalUnit.suffix)"
            : L("徒手")
        if Calendar.current.isDate(previous.date, inSameDayAs: date) {
            return L("上一組：%@ × %d 次", weightText, previous.info.reps)
        }
        return L("上次 %@：%@ × %d 次", AppDateFormat.string(from: previous.date, template: "MMMd"), weightText, previous.info.reps)
    }

    private func prefill() {
        guard !didPrefill else { return }
        didPrefill = true
        unit = WeightUnit(rawValue: UserDefaults.standard.string(forKey: "lastUsedWeightUnit") ?? "") ?? .kg

        // 從既有紀錄新增組數：沿用同一台器材，即使它已從器材列表刪除。
        if let preselectedEquipment {
            equipment = preselectedEquipment
            mainMuscle = preselectedMainMuscle ?? preselectedEquipment.mainPart
            subMuscle = preselectedSubMuscle ?? ""
            variant = preselectedVariant ?? ""
            applyPreviousSet()
            return
        }
        if let preselectedNfcTagId {
            if let match = dataManager.equipment(forNfcTagId: preselectedNfcTagId) {
                select(match)
            } else {
                alertMessage = L("找不到對應的器材，請手動選擇")
            }
            return
        }
        if let savedId = UserDefaults.standard.string(forKey: "lastSelectedEquipmentId").flatMap(UUID.init(uuidString:)),
           let saved = dataManager.equipments.first(where: { $0.id == savedId }) {
            select(saved)
        }
    }

    private func select(_ item: Equipment) {
        equipment = item
        mainMuscle = item.mainPart
        subMuscle = ""
        variant = ""
        hasAdjusted = false
        applyPreviousSet()
    }

    private func applyPreviousSet() {
        guard let equipment else { return }
        previous = dataManager.previousSet(equipmentId: equipment.id, identity: identity, upTo: date)
        guard let info = previous?.info else {
            weight = 0
            reps = 12
            return
        }
        unit = WeightUnit(rawValue: info.weightUnit) ?? .kg
        weight = WeightUnit.rounded(unit.fromKilograms(info.weight))
        reps = info.reps
    }

    private func save() {
        guard let equipment else {
            alertMessage = L("請選擇一個器材")
            return
        }
        let time = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let info = SetInfo(
            reps: reps,
            weight: unit.toKilograms(weight),
            weightUnit: unit.rawValue,
            time: (time.hour ?? 0) * 60 + (time.minute ?? 0),
            timeUnit: "分鐘"
        )
        dataManager.addTrainingSet(
            TrainingSet(
                id: UUID(),
                equipment: equipment,
                mainMuscle: mainMuscle,
                subMuscle: identity.subMuscle,
                variant: identity.variant,
                sets: [info]
            ),
            on: date
        )
        UserDefaults.standard.set(unit.rawValue, forKey: "lastUsedWeightUnit")
        UserDefaults.standard.set(equipment.id.uuidString, forKey: "lastSelectedEquipmentId")
        dismiss()
    }
}
