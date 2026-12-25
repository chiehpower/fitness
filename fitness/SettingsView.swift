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
        NavigationStack {
            Form {
                Section(header: Text(L("語言"))) {
                    HStack {
                        Text(L("顯示語言"))
                        Spacer()
                        Picker("", selection: $appState.languageCode) {
                            ForEach(availableLanguages) { language in
                                Text(language.displayName).tag(language.code)
                            }
                        }
                        .pickerStyle(MenuPickerStyle())
                    }
                }

                Section(header: Text(L("重量單位偏好"))) {
                    HStack {
                        Text(L("顯示重量單位"))
                        Spacer()
                        Picker("", selection: $dataManager.preferredWeightUnit) {
                            Text(WeightUnit.kg.label).tag(WeightUnit.kg)
                            Text(WeightUnit.lb.label).tag(WeightUnit.lb)
                        }
                        .pickerStyle(MenuPickerStyle())
                    }
                }

                Section(header: Text(L("備份"))) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("匯出備份(JSON)"))
                            Text(L("產生包含照片的 JSON 檔，可手動上傳到 Google Drive。"))
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        if isExporting {
                            ProgressView()
                        } else {
                            Button(L("匯出"), action: exportBackup)
                        }
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("匯入備份(JSON)"))
                            Text(L("會覆蓋目前所有資料。"))
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button(L("匯入")) {
                            showingImporter = true
                        }
                    }
                }
            }
            .navigationTitle(L("設定"))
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
        }
        .onChange(of: dataManager.preferredWeightUnit) { _, _ in
            dataManager.savePreferredWeightUnit()
        }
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
