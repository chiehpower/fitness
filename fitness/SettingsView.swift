import SwiftUI
import Foundation
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var dataManager: DataManager
    @State private var backupDocument: BackupDocument?
    @State private var isExporting = false
    @State private var showingExporter = false
    @State private var showingImporter = false
    @State private var pendingImportURL: URL?
    @State private var showingImportConfirm = false
    @State private var showAlert = false
    @State private var alertMessage = ""
    private let availableLanguages = LocalizationSupport.availableLanguages

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                Text(L("設定"))
                    .font(.largeTitle.weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                section(L("顯示語言")) {
                    SegmentedChoice(
                        options: availableLanguages.map { ($0.code, $0.displayName) },
                        selection: $appState.languageCode,
                        height: 52
                    )
                }
                section(L("重量單位")) {
                    SegmentedChoice(
                        options: WeightUnit.allCases.map { ($0, $0.label) },
                        selection: $dataManager.preferredWeightUnit,
                        height: 52
                    )
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(L("62.5 公斤會顯示為")).font(.footnote).foregroundStyle(Theme.secondaryText)
                        Text("\(WeightUnit.format(dataManager.preferredWeightUnit.fromKilograms(62.5))) \(dataManager.preferredWeightUnit.suffix)")
                            .font(.number(30))
                    }
                    .accessibilityElement(children: .combine)
                }
                section(L("備份")) {
                    VStack(spacing: 0) {
                        backupRow(L("匯出備份"), note: L("存成包含照片的 JSON 檔"), systemImage: "square.and.arrow.up", isBusy: isExporting, action: exportBackup)
                        Theme.line.frame(height: 1).padding(.horizontal, 16)
                        backupRow(L("匯入備份"), note: L("會覆蓋目前所有資料"), systemImage: "square.and.arrow.down") {
                            showingImporter = true
                        }
                    }
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .foregroundStyle(Theme.text)
        .screenBackground()
        .fileExporter(
            isPresented: $showingExporter,
            document: backupDocument,
            contentType: .json,
            defaultFilename: backupFileName()
        ) { result in
            if case .failure = result {
                alertMessage = L("匯出失敗，請稍後再試")
                showAlert = true
            }
        }
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.json]
        ) { result in
            switch result {
            case .success(let url):
                pendingImportURL = url
                showingImportConfirm = true
            case .failure:
                alertMessage = L("匯入失敗，請稍後再試")
                showAlert = true
            }
        }
        .alert(L("匯入備份"), isPresented: $showingImportConfirm) {
            Button(L("取消"), role: .cancel) {
                pendingImportURL = nil
            }
            Button(L("確定匯入"), role: .destructive) {
                if let url = pendingImportURL {
                    importBackup(from: url)
                }
                pendingImportURL = nil
            }
        } message: {
            Text(L("匯入會覆蓋目前所有資料，確定要繼續嗎？"))
        }
        .alert(L("錯誤"), isPresented: $showAlert) {
            Button(L("確定"), role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
        .onChange(of: dataManager.preferredWeightUnit) { _, _ in
            dataManager.savePreferredWeightUnit()
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func backupRow(_ title: String, note: String, systemImage: String, isBusy: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: systemImage).font(.title3.weight(.semibold)).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(note).font(.footnote).foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                if isBusy { ProgressView() }
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .frame(minHeight: 84)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
    }

    /// 照片可能很多，因此在背景編碼。
    private func exportBackup() {
        isExporting = true
        let payload = dataManager.makeBackupPayload()
        Task {
            let data = await Task.detached(priority: .userInitiated) { try? payload.encoded() }.value
            isExporting = false
            if let data {
                backupDocument = BackupDocument(data: data)
                showingExporter = true
            } else {
                alertMessage = L("匯出失敗，請稍後再試")
                showAlert = true
            }
        }
    }

    private func backupFileName() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return "fitness-backup-\(formatter.string(from: Date()))"
    }

    private func importBackup(from url: URL) {
        let shouldAccess = url.startAccessingSecurityScopedResource()
        defer {
            if shouldAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let payload = try BackupPayload.decode(Data(contentsOf: url))
            try dataManager.applyBackup(payload)
        } catch is DecodingError {
            alertMessage = L("匯入失敗，檔案格式不正確")
            showAlert = true
        } catch {
            alertMessage = L("匯入失敗，請稍後再試")
            showAlert = true
        }
    }

}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
