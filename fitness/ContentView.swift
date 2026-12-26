import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var dataManager = DataManager()
    @State private var isWelcomeActive = true
    @State private var selection = 0

    var body: some View {
        Group {
            if isWelcomeActive {
                WelcomeView { isWelcomeActive = false }
            } else {
                TabView(selection: $selection) {
                    NavigationStack { TrainingLogView(dataManager: dataManager) }
                        .tabItem { Label(L("運動"), systemImage: "calendar") }
                        .tag(0)
                    NavigationStack { EquipmentListView(dataManager: dataManager) }
                        .tabItem { Label(L("器材"), systemImage: "dumbbell.fill") }
                        .tag(1)
                    NavigationStack { AnalysisView(dataManager: dataManager) }
                        .tabItem { Label(L("分析"), systemImage: "chart.bar.fill") }
                        .tag(2)
                    SettingsView(dataManager: dataManager)
                        .tabItem { Label(L("設定"), systemImage: "slider.horizontal.3") }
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
        .tint(Theme.accent)
        .onChange(of: appState.pendingNfcTagId, initial: true) { _, tagId in
            if tagId != nil {
                isWelcomeActive = false
                selection = 0
            }
        }
    }
}

struct WelcomeView: View {
    let onFinish: () -> Void
    @State private var isLoaded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let plates: [(width: CGFloat, height: CGFloat)] = [(20, 150), (28, 236), (34, 300)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "Fitness")
                .font(.number(120, weight: .black))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 24)
                .padding(.top, 32)
            barbell.frame(maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: "Your Personal\nFitness Recorder").font(.title2.weight(.heavy))
                Text(verbatim: "Enjoy your fitness journey").font(.callout.weight(.medium))
                Text(verbatim: "© 2024 Chieh All Rights Reserved").font(.caption).padding(.top, 20)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Theme.accent.ignoresSafeArea())
        .statusBarHidden()
        .task {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.25)) { isLoaded = true }
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { onFinish() }
        }
    }

    /// 槓片從兩側滑入槓鈴。
    private var barbell: some View {
        ZStack {
            Rectangle().frame(height: 16)
            HStack {
                plateStack(isLeading: true)
                Spacer()
                plateStack(isLeading: false)
            }
            .padding(.horizontal, 28)
        }
        .accessibilityHidden(true)
    }

    private func plateStack(isLeading: Bool) -> some View {
        HStack(spacing: 7) {
            ForEach(isLeading ? [0, 1, 2] : [2, 1, 0], id: \.self) { index in
                RoundedRectangle(cornerRadius: 9)
                    .frame(width: plates[index].width, height: plates[index].height)
            }
        }
        .offset(x: isLoaded ? 0 : (isLeading ? -160 : 160))
    }
}

#Preview {
    ContentView().environmentObject(AppState())
}
