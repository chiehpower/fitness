import SwiftUI

/// 修改已記錄的一組次數與重量。
struct EditSetView: View {
    let number: Int
    let original: SetInfo
    let onSave: (SetInfo) -> Void
    let onDelete: () -> Void
    private let unit: WeightUnit
    private let originalWeight: Double
    @State private var weight: Double
    @State private var reps: Int
    @State private var editsWeight = false
    @State private var editsReps = false
    @State private var confirmsDeletion = false
    @AppStorage("weightStep") private var weightStep = 2.5
    @Environment(\.dismiss) private var dismiss

    init(number: Int, set: SetInfo, onSave: @escaping (SetInfo) -> Void, onDelete: @escaping () -> Void) {
        self.number = number
        original = set
        self.onSave = onSave
        self.onDelete = onDelete
        let unit = WeightUnit(rawValue: set.weightUnit) ?? .kg
        let weight = WeightUnit.rounded(unit.fromKilograms(set.weight))
        self.unit = unit
        originalWeight = weight
        _weight = State(initialValue: weight)
        _reps = State(initialValue: set.reps)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                HStack {
                    Text(L("修改第 %d 組", number))
                        .font(.title2.weight(.heavy))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    IconButton(systemImage: "xmark", label: L("取消"), background: Theme.raised) { dismiss() }
                }
                VStack(spacing: 8) {
                    ValueStepper(
                        name: L("重量"),
                        value: weightText(weight),
                        onDecrease: { weight = WeightUnit.stepped(weight, by: -weightStep) },
                        onIncrease: { weight = WeightUnit.stepped(weight, by: weightStep) },
                        onTapValue: { editsWeight = true }
                    ) { Text(unit.suffix) }
                    originalText(originalWeight > 0 ? "\(weightText(originalWeight)) \(unit.suffix)" : L("徒手"))
                }
                VStack(spacing: 8) {
                    ValueStepper(
                        name: L("次數"),
                        value: "\(reps)",
                        onDecrease: { reps = max(1, reps - 1) },
                        onIncrease: { reps = min(999, reps + 1) },
                        onTapValue: { editsReps = true }
                    ) { Text(L("次")) }
                    originalText(L("%d 次", original.reps))
                }
                HStack(spacing: 10) {
                    Button { confirmsDeletion = true } label: {
                        Image(systemName: "trash")
                            .font(.title3.bold())
                            .foregroundStyle(Theme.danger)
                            .frame(width: 64, height: 64)
                            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(L("刪除這一組")))
                    Button(L("儲存"), action: save)
                        .buttonStyle(PrimaryButtonStyle(height: 64))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .padding(.bottom, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Theme.text)
        .presentationDetents([.height(490), .large])
        .presentationBackground(Theme.surface)
        .sheet(isPresented: $editsWeight) {
            NumberEntrySheet(title: L("重量"), allowsDecimal: true) { weight = $0 }
        }
        .sheet(isPresented: $editsReps) {
            NumberEntrySheet(title: L("次數"), allowsDecimal: false) { reps = max(1, Int($0)) }
        }
        .alert(L("刪除這一組？"), isPresented: $confirmsDeletion) {
            Button(L("刪除"), role: .destructive) {
                onDelete()
                dismiss()
            }
            Button(L("取消"), role: .cancel) {}
        } message: {
            Text(L("刪除後無法復原。"))
        }
    }

    private func weightText(_ value: Double) -> String {
        value == 0 ? L("徒手") : WeightUnit.format(value)
    }

    private func originalText(_ value: String) -> some View {
        Text(L("原本 %@", value))
            .font(.footnote)
            .foregroundStyle(Theme.secondaryText)
    }

    private func save() {
        var updated = original
        updated.reps = reps
        // 沒改重量就保留原值，避免換算造成微小變動。
        if weight != originalWeight {
            updated.weight = unit.toKilograms(weight)
        }
        onSave(updated)
        dismiss()
    }
}
