import SwiftUI

enum Theme {
    static let background = Color(red: 13/255, green: 14/255, blue: 16/255)
    static let surface = Color(red: 24/255, green: 26/255, blue: 29/255)
    static let raised = Color(red: 37/255, green: 40/255, blue: 45/255)
    static let line = Color(red: 52/255, green: 56/255, blue: 63/255)
    static let text = Color(red: 245/255, green: 246/255, blue: 244/255)
    static let secondaryText = Color(red: 169/255, green: 174/255, blue: 182/255)
    static let plate = Color(red: 134/255, green: 140/255, blue: 149/255)
    static let accent = Color(red: 1, green: 212/255, blue: 0)
    /// 放在亮黃色上的文字。
    static let ink = Color(red: 21/255, green: 20/255, blue: 10/255)
    static let danger = Color(red: 1, green: 122/255, blue: 110/255)
}

extension Font {
    /// 重量、次數、日期等數字用的窄版粗體。
    static func number(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight).width(.condensed).monospacedDigit()
    }
}

extension View {
    /// 沒有導覽列的捲動頁：背景色，並遮住捲到狀態列後方的內容。
    func screenBackground() -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            Color.clear
                .frame(height: 0)
                .background(Theme.background, ignoresSafeAreaEdges: .top)
        }
        .background(Theme.background.ignoresSafeArea())
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 60

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.heavy))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// 48pt 的方形圖示按鈕。
struct IconButton: View {
    let systemImage: String
    let label: String
    var background = Theme.surface
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.text)
                .frame(width: 48, height: 48)
                .background(background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

/// 關閉鈕加置中標題，用於全螢幕的子頁面。
struct SheetHeader: View {
    let title: String
    let closeLabel: String
    var topPadding: CGFloat = 16
    let onClose: () -> Void

    var body: some View {
        HStack {
            IconButton(systemImage: "xmark", label: closeLabel, action: onClose)
            Spacer()
            Text(title)
                .font(.headline.weight(.heavy))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Color.clear.frame(width: 48, height: 48)
        }
        .padding(.horizontal, 16)
        .padding(.top, topPadding)
    }
}

/// 每一組是一片槓片：越重越高，可將最新一組標成黃色。
struct PlateStrip: View {
    let weights: [Double]
    let maxWeight: Double
    var height: CGFloat = 36
    var plateWidth: CGFloat = 8
    var highlightsLast = false

    private static let visibleCount = 8

    var body: some View {
        let shown = Array(weights.suffix(Self.visibleCount))
        HStack(spacing: 4) {
            ForEach(shown.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 3)
                    .fill(highlightsLast && index == shown.count - 1 ? Theme.accent : Theme.plate)
                    .frame(width: plateWidth, height: height * ratio(shown[index]))
            }
        }
        .padding(.horizontal, 9)
        .frame(height: height)
        .background {
            Capsule().fill(Theme.line).frame(height: 4)
        }
        .accessibilityHidden(true)
    }

    private func ratio(_ weight: Double) -> CGFloat {
        guard maxWeight > 0 else { return 0.35 }
        return 0.35 + 0.65 * min(1, weight / maxWeight)
    }
}

struct SegmentedChoice<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    var height: CGFloat = 48
    var selectedBackground = Theme.accent
    var selectedText = Theme.ink

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .font(.callout.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(isSelected ? selectedText : Theme.text)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .background(
                            isSelected ? selectedBackground : .clear,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// 大數字加左右加減鍵；點數字可改用鍵盤輸入。
struct ValueStepper<Unit: View>: View {
    let name: String
    let value: String
    let onDecrease: () -> Void
    let onIncrease: () -> Void
    let onTapValue: () -> Void
    @ViewBuilder let unit: Unit

    var body: some View {
        HStack(spacing: 8) {
            stepButton("minus", label: L("減少%@", name), action: onDecrease)
            VStack(spacing: 2) {
                Button(action: onTapValue) {
                    Text(value)
                        .font(.number(92, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity)
                        .frame(height: 88)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(name))
                .accessibilityValue(Text(value))
                .accessibilityHint(Text(L("點兩下以輸入數字")))
                unit
                    .font(.callout.bold())
                    .foregroundStyle(Theme.secondaryText)
            }
            stepButton("plus", label: L("增加%@", name), action: onIncrease)
        }
    }

    private func stepButton(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(Theme.text)
                .frame(width: 72, height: 72)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(Text(label))
    }
}

/// 直接輸入重量或次數的鍵盤。
struct NumberEntrySheet: View {
    let title: String
    let allowsDecimal: Bool
    let onDone: (Double) -> Void
    @State private var text = "0"
    @State private var hasTyped = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text(title).font(.title2.weight(.heavy)).accessibilityAddTraits(.isHeader)
                Spacer()
                IconButton(systemImage: "xmark", label: L("取消"), background: Theme.raised) { dismiss() }
            }
            Text(text)
                .font(.number(80, weight: .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(height: 80)
            VStack(spacing: 8) {
                ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [allowsDecimal ? "." : "", "0", "⌫"]], id: \.self) { row in
                    HStack(spacing: 8) {
                        ForEach(row, id: \.self) { key in
                            keyButton(key)
                        }
                    }
                }
            }
            Button(L("完成")) {
                // 沒有輸入就保留原本的數值。
                if hasTyped { onDone(Double(text) ?? 0) }
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .padding(.bottom, 12)
        .foregroundStyle(Theme.text)
        .presentationDetents([.height(540)])
        .presentationBackground(Theme.surface)
    }

    @ViewBuilder
    private func keyButton(_ key: String) -> some View {
        if key.isEmpty {
            Color.clear.frame(maxWidth: .infinity).frame(height: 56)
        } else {
            Button {
                text = NumberInput.appending(key, to: text)
                hasTyped = true
            } label: {
                Group {
                    if key == "⌫" {
                        Image(systemName: "delete.left").font(.title2.weight(.semibold))
                    } else {
                        Text(key).font(.number(30))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(key == "⌫" ? L("刪除") : key))
        }
    }
}

enum NumberInput {
    /// 整數最多三位、小數最多三位。
    static func appending(_ key: String, to text: String) -> String {
        if key == "⌫" { return text.count > 1 ? String(text.dropLast()) : "0" }
        if key == "." { return text.contains(".") ? text : text + "." }
        let updated = text == "0" ? key : text + key
        let parts = updated.split(separator: ".", omittingEmptySubsequences: false)
        guard parts[0].count <= 3, parts.count < 2 || parts[1].count <= 3 else { return text }
        return updated
    }
}

/// 依內容寬度自動換行。
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let arrangement = arrange(width: bounds.width, subviews: subviews)
        for (subview, frame) in zip(subviews, arrangement.frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, usedWidth: CGFloat = 0
        for subview in subviews {
            let ideal = subview.sizeThatFits(.unspecified)
            let size = CGSize(width: min(ideal.width, width), height: ideal.height)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            usedWidth = max(usedWidth, x - spacing)
        }
        return (CGSize(width: usedWidth, height: y + rowHeight), frames)
    }
}
