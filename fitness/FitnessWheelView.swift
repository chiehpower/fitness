import SwiftUI

/// 抽籤轉盤，外觀是一片大槓片。
struct FitnessWheelView: View {
    private struct Option {
        let title: String
        let note: String
        let color: Color
        let textColor: Color
    }

    private let options = [
        Option(title: L("去運動！"), note: L("今天是爆發日"), color: Theme.accent, textColor: Theme.ink),
        Option(title: L("輕量運動"), note: L("維持節奏"), color: Color(red: 58/255, green: 63/255, blue: 71/255), textColor: Theme.text),
        Option(title: L("超級組訓練"), note: L("挑戰極限"), color: Theme.text, textColor: Theme.ink),
        Option(title: L("休息一天"), note: L("恢復也是訓練"), color: Color(red: 36/255, green: 39/255, blue: 44/255), textColor: Theme.text)
    ]

    @State private var rotation = 0.0
    @State private var isSpinning = false
    @State private var picked: Int?
    @State private var spinTask: Task<Void, Never>?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var segment: Double { 360 / Double(options.count) }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: L("今天運動抽籤"), closeLabel: L("關閉")) { dismiss() }
            Spacer(minLength: 12)
            wheel
                .rotationEffect(.degrees(rotation))
                .overlay(alignment: .top) {
                    Image(systemName: "arrowtriangle.down.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(Theme.danger)
                        .shadow(color: Theme.background, radius: 0, y: 3)
                        .offset(y: -18)
                }
                .padding(.horizontal, 25)
                .accessibilityHidden(true)
            Spacer(minLength: 12)
            VStack(spacing: 4) {
                Text(resultTitle)
                    .font(.largeTitle.weight(.heavy))
                    .multilineTextAlignment(.center)
                Text(resultNote)
                    .font(.body)
                    .foregroundStyle(Theme.secondaryText)
            }
            .frame(minHeight: 92)
            .padding(.horizontal, 16)
            Spacer(minLength: 12)
            Button(buttonTitle, action: spin)
                .buttonStyle(PrimaryButtonStyle(height: 66))
                .disabled(isSpinning)
                .padding(16)
        }
        .foregroundStyle(Theme.text)
        .presentationBackground(Theme.background)
        .onDisappear { spinTask?.cancel() }
    }

    private var resultTitle: String {
        if isSpinning { return L("旋轉中...") }
        return picked.map { options[$0].title } ?? L("今天練什麼？")
    }

    private var resultNote: String {
        if isSpinning { return " " }
        return picked.map { options[$0].note } ?? L("轉一下，讓槓片決定")
    }

    private var buttonTitle: String {
        if isSpinning { return L("旋轉中...") }
        return L(picked == nil ? "開始抽" : "再抽一次")
    }

    private var wheel: some View {
        GeometryReader { geometry in
            let radius = geometry.size.width / 2
            ZStack {
                Circle().fill(Theme.raised)
                ForEach(options.indices, id: \.self) { index in
                    let middle = segment * (Double(index) + 0.5)
                    WheelSlice(start: .degrees(segment * Double(index) - 90), end: .degrees(segment * Double(index + 1) - 90))
                        .fill(options[index].color)
                        .padding(10)
                    Text(options[index].title)
                        .font(.system(size: 19, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(options[index].textColor)
                        .frame(width: radius * 0.8)
                        .offset(y: -radius * 0.62)
                        .rotationEffect(.degrees(middle))
                }
                Circle().fill(Theme.background).frame(width: radius * 0.5)
                    .overlay(Circle().strokeBorder(Theme.plate, lineWidth: 5))
                Circle().strokeBorder(Theme.plate, lineWidth: 7).frame(width: radius * 0.2)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 360)
    }

    private func spin() {
        guard !isSpinning else { return }
        let target = Int.random(in: options.indices)
        let desired = -segment * (Double(target) + 0.5) + Double.random(in: -0.35...0.35) * segment
        let delta = (desired - rotation).truncatingRemainder(dividingBy: 360)
        guard !reduceMotion else {
            rotation += delta
            picked = target
            return
        }
        isSpinning = true
        withAnimation(.timingCurve(0.2, 0.9, 0.1, 1, duration: 4)) {
            rotation += 360 * 5 + delta
        }
        spinTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            picked = target
            isSpinning = false
        }
    }
}

private struct WheelSlice: Shape {
    let start: Angle
    let end: Angle

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: center)
        path.addArc(center: center, radius: min(rect.width, rect.height) / 2, startAngle: start, endAngle: end, clockwise: false)
        path.closeSubpath()
        return path
    }
}
