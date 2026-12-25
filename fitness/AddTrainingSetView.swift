import SwiftUI

struct AddTrainingSetView: View {
    @ObservedObject var dataManager: DataManager
    @State private var selectedEquipment: Equipment?
    @State private var selectedMainMuscle = ""
    @State private var selectedSubMuscle = ""
    @State private var selectedVariant = ""
    @State private var reps: Int
    @State private var weight: String = "0"
    @State private var time = Date()
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var weightUnit: WeightUnit
    @State private var didPrefill = false
    let date: Date
    private let preselectedNfcTagId: String?
    private let preselectedEquipment: Equipment?
    private let preselectedMainMuscle: String?
    private let preselectedSubMuscle: String?
    private let preselectedVariant: String?
    @Environment(\.presentationMode) var presentationMode
    
    init(
        dataManager: DataManager,
        date: Date,
        preselectedNfcTagId: String? = nil,
        preselectedEquipment: Equipment? = nil,
        preselectedMainMuscle: String? = nil,
        preselectedSubMuscle: String? = nil,
        preselectedVariant: String? = nil
    ) {
        self.dataManager = dataManager
        self.date = date
        self.preselectedNfcTagId = preselectedNfcTagId
        self.preselectedEquipment = preselectedEquipment
        self.preselectedMainMuscle = preselectedMainMuscle
        self.preselectedSubMuscle = preselectedSubMuscle
        self.preselectedVariant = preselectedVariant
        
        let savedReps = UserDefaults.standard.integer(forKey: "lastEditedReps")
        _reps = State(initialValue: savedReps > 0 ? savedReps : 12)
        
        let savedUnit = UserDefaults.standard.string(forKey: "lastUsedWeightUnit") ?? WeightUnit.kg.rawValue
        _weightUnit = State(initialValue: WeightUnit(rawValue: savedUnit) ?? .kg)
    }
    
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                selectionGrid
                    .onChange(of: reps) { _, newValue in
                        UserDefaults.standard.set(newValue, forKey: "lastEditedReps")
                    }

                postureRow
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)

            weightCard
                .padding(.top, 4)

            CustomNumberPad(value: $weight, height: numberPadHeight())
                .padding(.top, 2)
        }
        .navigationTitle(timeTitle())
        .navigationBarTitleDisplayMode(.inline)
        .alert(L("錯誤"), isPresented: $showAlert) {
            Button(L("確定"), role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
        .accentColor(.customAccent)
        .safeAreaInset(edge: .bottom) {
            Button(action: {
                if validateInput() {
                    saveTrainingSet()
                } else {
                    showAlert = true
                }
            }) {
                Text("SAVE SET")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color.customAccent)
                    .cornerRadius(16)
            }
            .contentShape(Rectangle())
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Color(UIColor.systemBackground))
        }
        .onAppear {
            prefillEquipmentIfNeeded()
        }
    }
    private func prefillEquipmentIfNeeded() {
        guard !didPrefill else { return }
        didPrefill = true

        // 從既有紀錄新增組數：沿用同一台器材，即使它已從器材列表刪除。
        if let equipment = preselectedEquipment {
            selectedEquipment = equipment
            selectedMainMuscle = preselectedMainMuscle ?? equipment.mainPart
            selectedSubMuscle = preselectedSubMuscle ?? ""
            selectedVariant = preselectedVariant ?? ""
            return
        }

        if let tagId = preselectedNfcTagId {
            if let equipment = dataManager.equipment(forNfcTagId: tagId) {
                select(equipment)
            } else {
                alertMessage = L("找不到對應的器材，請手動選擇")
                showAlert = true
            }
            return
        }

        if let savedId = UserDefaults.standard.string(forKey: "lastSelectedEquipmentId").flatMap(UUID.init(uuidString:)),
           let equipment = dataManager.equipments.first(where: { $0.id == savedId }) {
            select(equipment)
        }
    }

    private func select(_ equipment: Equipment) {
        selectedEquipment = equipment
        selectedMainMuscle = equipment.mainPart
        selectedSubMuscle = ""
        selectedVariant = ""
    }

    private func numberPadHeight() -> CGFloat {
        let screenHeight = UIScreen.main.bounds.height
        return max(210, min(300, screenHeight * 0.30))
    }

    private var selectionGrid: some View {
        let availableMuscleGroups = selectedEquipment?.muscleTags ?? []
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                labeledMenu(title: "EQUIPMENT", value: selectedEquipment?.name ?? L("選擇")) {
                    ForEach(dataManager.equipments) { equipment in
                        Button(equipment.name) {
                            select(equipment)
                            UserDefaults.standard.set(equipment.id.uuidString, forKey: "lastSelectedEquipmentId")
                        }
                    }
                }
                labeledMenu(
                    title: "BODY PART",
                    value: selectedMainMuscle.isEmpty ? L("選擇") : BodyPart.label(selectedMainMuscle),
                    isEnabled: selectedEquipment != nil
                ) {
                    if let equipment = selectedEquipment {
                        Button(BodyPart.label(equipment.mainPart)) {
                            selectedMainMuscle = equipment.mainPart
                            selectedSubMuscle = ""
                        }
                    }
                }
            }

            HStack(spacing: 12) {
                labeledMenu(
                    title: "MUSCLE GROUP",
                    value: selectedSubMuscle.isEmpty ? L("不指定") : selectedSubMuscle,
                    isEnabled: !availableMuscleGroups.isEmpty
                ) {
                    Button(L("不指定")) { selectedSubMuscle = "" }
                    ForEach(availableMuscleGroups, id: \.self) { tag in
                        Button(tag) {
                            selectedSubMuscle = tag
                        }
                    }
                }

                repsPicker
            }
        }
    }

    private var postureRow: some View {
        let availableActions = selectedEquipment?.actions ?? []
        return labeledMenu(
            title: "FORM / POSTURE",
            value: selectedVariant.isEmpty ? L("不指定") : selectedVariant,
            isEnabled: !availableActions.isEmpty
        ) {
            Button(L("不指定")) { selectedVariant = "" }
            ForEach(availableActions, id: \.self) { action in
                Button(action) {
                    selectedVariant = action
                }
            }
        }
    }

    private var isBodyweight: Bool { Double(weight) == 0 }

    private var weightCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("重量"))
                    .font(.headline)
                Text(isBodyweight ? L("0 會記為徒手") : "WEIGHT")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text("\(weight)")
                    .font(.system(size: 52, weight: .bold))
                    .foregroundColor(Color.blue)
                Menu {
                    ForEach(WeightUnit.allCases, id: \.self) { unit in
                        Button(unit.label) {
                            weightUnit = unit
                            UserDefaults.standard.set(unit.rawValue, forKey: "lastUsedWeightUnit")
                        }
                    }
                } label: {
                    Text(weightUnit.label)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(Color.cardBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 4)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private func timeTitle() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "hh:mm a"
        return formatter.string(from: time)
    }

    private func labeledMenu<MenuContent: View>(
        title: String,
        value: String,
        isEnabled: Bool = true,
        @ViewBuilder menuContent: () -> MenuContent
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Menu {
                menuContent()
            } label: {
                HStack {
                    Text(value)
                        .foregroundColor(isEnabled ? .primary : .secondary)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(Color.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
                .cornerRadius(12)
            }
            .disabled(!isEnabled)
        }
        .frame(maxWidth: .infinity)
    }

    private var repsPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("REPS")
                .font(.caption)
                .foregroundColor(.secondary)
            Menu {
                Button("1") { reps = 1 }
                Button("5") { reps = 5 }
                Button("8") { reps = 8 }
                Button("10") { reps = 10 }
                Button("12") { reps = 12 }
                Button("15") { reps = 15 }
                Button("20") { reps = 20 }
                Button(L("自訂 +1")) { reps += 1 }
                Button(L("自訂 -1")) { reps = max(1, reps - 1) }
            } label: {
                HStack {
                    Spacer()
                    Text("\(reps)")
                        .font(.system(size: 18, weight: .semibold))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(Color.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
                .cornerRadius(12)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func validateInput() -> Bool {
        guard selectedEquipment != nil else {
            alertMessage = L("請選擇一個器材")
            return false
        }

        guard !selectedMainMuscle.isEmpty else {
            alertMessage = L("請選擇一個主部位")
            return false
        }
        
        guard let weightValue = Double(weight), weightValue >= 0 else {
            alertMessage = L("請輸入有效的重量")
            return false
        }
        
        return true
    }
    
    private func saveTrainingSet() {
        guard let equipment = selectedEquipment, let weightValue = Double(weight) else { return }
        
        let timeComponents = Calendar.current.dateComponents([.hour, .minute], from: time)
        let totalMinutes = (timeComponents.hour ?? 0) * 60 + (timeComponents.minute ?? 0)
        
        let newSet = SetInfo(
            reps: reps,
            weight: weightUnit.toKilograms(weightValue),
            weightUnit: weightUnit.rawValue,
            time: totalMinutes,
            timeUnit: "分鐘"
        )
        
        let newTrainingSet = TrainingSet(
            id: UUID(),
            equipment: equipment,
            mainMuscle: selectedMainMuscle,
            subMuscle: selectedSubMuscle.isEmpty ? nil : selectedSubMuscle,
            variant: selectedVariant.isEmpty ? nil : selectedVariant,
            sets: [newSet]
        )
        
        dataManager.addTrainingSet(newTrainingSet, on: date)

        UserDefaults.standard.set(reps, forKey: "lastEditedReps")
        UserDefaults.standard.set(weightUnit.rawValue, forKey: "lastUsedWeightUnit")
        UserDefaults.standard.set(equipment.id.uuidString, forKey: "lastSelectedEquipmentId")
        
        presentationMode.wrappedValue.dismiss()
    }
}

struct CustomNumberPad: View {
    @Binding var value: String
    let height: CGFloat
    
    let buttons: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["C", "0", "."]
    ]
    
    var body: some View {
        GeometryReader { geometry in
            let horizontalPadding: CGFloat = 16
            let columnSpacing: CGFloat = 10
            let rowSpacing: CGFloat = 10
            let availableWidth = max(0, geometry.size.width - (horizontalPadding * 2) - (columnSpacing * 2))
            let itemWidth = availableWidth / 3
            let itemHeight = (geometry.size.height - (rowSpacing * 3)) / 4

            VStack(spacing: rowSpacing) {
                ForEach(buttons, id: \.self) { row in
                    HStack(spacing: columnSpacing) {
                        ForEach(row, id: \.self) { button in
                            Button(action: {
                                self.buttonTapped(button)
                            }) {
                                Text(button)
                                    .font(.system(size: 24, weight: .semibold))
                                    .frame(width: itemWidth, height: itemHeight)
                                    .background(buttonColor(for: button))
                                    .foregroundColor(buttonTextColor(for: button))
                                    .cornerRadius(12)
                                    .shadow(color: Color.black.opacity(0.12), radius: 6, x: 0, y: 4)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, horizontalPadding)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
    }
    
    private func buttonColor(for button: String) -> Color {
        switch button {
        case "C":
            return Color(red: 0.86, green: 0.73, blue: 0.73)
        default:
            return Color.cardBackground
        }
    }
    
    private func buttonTextColor(for button: String) -> Color {
        switch button {
        case "C":
            return .white
        default:
            return .primary
        }
    }
    
    private func buttonTapped(_ button: String) {
        switch button {
        case "C":
            value = "0"
        case ".":
            if !value.contains(".") {
                value += "."
            }
        default:
            if value == "0" {
                value = button
            } else {
                value += button
            }
        }
        
        // 限制小數點後三位
        if value.contains(".") {
            let parts = value.split(separator: ".")
            if parts.count > 1 && parts[1].count > 3 {
                value = String(value.prefix(value.count - 1))
            }
        }
        
        // 限制整數部分為3位數
        if !value.contains(".") && value.count > 3 {
            value = String(value.prefix(3))
        }
    }
}
