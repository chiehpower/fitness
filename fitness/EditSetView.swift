import SwiftUI

/// 修改已記錄的一組次數與重量。
struct EditSetView: View {
    let original: SetInfo
    let onSave: (SetInfo) -> Void
    private let unit: WeightUnit
    private let originalWeightText: String
    @State private var reps: Int
    @State private var weight: String
    @Environment(\.dismiss) private var dismiss

    init(set: SetInfo, onSave: @escaping (SetInfo) -> Void) {
        original = set
        self.onSave = onSave
        let unit = WeightUnit(rawValue: set.weightUnit) ?? .kg
        let text = WeightUnit.format(unit.fromKilograms(set.weight))
        self.unit = unit
        originalWeightText = text
        _reps = State(initialValue: set.reps)
        _weight = State(initialValue: text)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Stepper(value: $reps, in: 1...999) {
                    HStack {
                        Text(L("次數"))
                        Spacer()
                        Text("\(reps)").font(.title2.bold()).monospacedDigit()
                    }
                }
                .padding(.horizontal, 20)

                HStack(alignment: .firstTextBaseline) {
                    Text(L("重量"))
                    Spacer()
                    Text(weight).font(.system(size: 44, weight: .bold)).monospacedDigit()
                    Text(unit.label).foregroundColor(.secondary)
                }
                .padding(.horizontal, 20)

                CustomNumberPad(value: $weight, height: 240)
                Spacer(minLength: 0)
            }
            .padding(.top, 20)
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle(L("修改組數"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("儲存"), action: save)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func save() {
        var updated = original
        updated.reps = reps
        // 沒改重量就保留原值，避免換算造成微小變動。
        if weight != originalWeightText, let value = Double(weight) {
            updated.weight = unit.toKilograms(value)
        }
        onSave(updated)
        dismiss()
    }
}
