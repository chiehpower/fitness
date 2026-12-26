import SwiftUI

/// 新增與編輯器材共用的表單；`equipment` 為 nil 時是新增。
struct EquipmentFormView: View {
    @ObservedObject var dataManager: DataManager
    private let equipment: Equipment?
    @State private var name: String
    @State private var location: String
    @State private var mainPart: String
    @State private var muscleTags: [String]
    @State private var muscleInput = ""
    @State private var actions: [String]
    @State private var actionInput = ""
    @State private var nfcTagId: String?
    @State private var image: UIImage?
    @State private var originalImage: UIImage?
    @State private var didLoadImage = false
    @State private var choosesImageSource = false
    @State private var picker: PickerSource?
    @State private var confirmsDeletion = false
    @State private var alertMessage: String?
    @Environment(\.dismiss) private var dismiss

    private enum PickerSource: String, Identifiable {
        case library, camera
        var id: String { rawValue }
    }

    init(dataManager: DataManager, equipment: Equipment?) {
        self.dataManager = dataManager
        self.equipment = equipment
        _name = State(initialValue: equipment?.name ?? "")
        _location = State(initialValue: equipment?.location ?? "")
        _mainPart = State(initialValue: equipment?.mainPart ?? BodyPart.fullBody)
        _muscleTags = State(initialValue: equipment?.muscleTags ?? [])
        _actions = State(initialValue: equipment?.actions ?? [])
        _nfcTagId = State(initialValue: equipment?.nfcTagId)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: L(equipment == nil ? "新增器材" : "編輯器材"), closeLabel: L("取消")) { dismiss() }
                .padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    photoSection
                    textField(L("器材名稱"), text: $name, prompt: L("例如：啞鈴、臥推架"))
                    textField(L("位置 (選填)"), text: $location, prompt: L("例如：二樓自由重量區"))
                    NFCTagRow(tagId: $nfcTagId) { scanned in
                        guard let owner = dataManager.equipment(forNfcTagId: scanned) else { return false }
                        return owner.id != equipment?.id
                    }
                    section(L("主要訓練部位")) {
                        SegmentedChoice(options: bodyParts.map { ($0, BodyPart.label($0)) }, selection: $mainPart, height: 46)
                    }
                    section(L("肌群")) {
                        if !muscleTags.isEmpty { muscleChips }
                        inputRow(L("輸入肌群"), text: $muscleInput, list: $muscleTags)
                    }
                    section(L("動作姿勢")) {
                        if !actions.isEmpty { actionRows }
                        inputRow(L("輸入動作名稱"), text: $actionInput, list: $actions)
                    }
                    if equipment != nil {
                        Button(L("刪除器材"), role: .destructive) { confirmsDeletion = true }
                            .font(.callout.bold())
                            .foregroundStyle(Theme.danger)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            Button(L(equipment == nil ? "完成並新增器材" : "完成並儲存"), action: save)
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .foregroundStyle(Theme.text)
        .presentationBackground(Theme.background)
        .interactiveDismissDisabled(hasChanges)
        .onAppear(perform: loadOriginalImage)
        .confirmationDialog(L("選擇圖片來源"), isPresented: $choosesImageSource, titleVisibility: .visible) {
            Button(L("從相簿選擇")) { picker = .library }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button(L("使用相機拍照")) { picker = .camera }
            }
            if image != nil {
                Button(L("移除照片"), role: .destructive) { image = nil }
            }
            Button(L("取消"), role: .cancel) {}
        }
        .sheet(item: $picker) { source in
            ImagePicker(image: $image, sourceType: source == .camera ? .camera : .photoLibrary)
                .ignoresSafeArea()
        }
        .alert(L("提示"), isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button(L("確定"), role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
        .alert(L("刪除這個器材？"), isPresented: $confirmsDeletion) {
            Button(L("刪除"), role: .destructive) {
                if let equipment { dataManager.deleteEquipment(equipment) }
                dismiss()
            }
            Button(L("取消"), role: .cancel) {}
        } message: {
            Text(L("過去的訓練紀錄會保留。"))
        }
    }

    // MARK: - 區塊

    private var photoSection: some View {
        Group {
            if let image {
                FilledImage(image: image)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "dumbbell.fill").font(.largeTitle)
                    Text(L("尚無照片")).font(.footnote)
                }
                .foregroundStyle(Theme.secondaryText)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(height: 210)
        .background(Theme.line)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            Button { choosesImageSource = true } label: {
                Label(L(image == nil ? "新增照片" : "更換照片"), systemImage: "camera")
                    .font(.footnote.bold())
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(12)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func textField(_ title: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote).foregroundStyle(Theme.secondaryText)
            field(title, text: text, prompt: prompt)
        }
    }

    private func field(_ title: String, text: Binding<String>, prompt: String) -> some View {
        TextField(title, text: text, prompt: Text(prompt).foregroundStyle(Theme.secondaryText))
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func inputRow(_ title: String, text: Binding<String>, list: Binding<[String]>) -> some View {
        HStack(spacing: 8) {
            field(title, text: text, prompt: title)
                .onSubmit { commit(text, to: list) }
            Button { commit(text, to: list) } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .bold))
                    .frame(width: 54, height: 54)
                    .background(Theme.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L("新增")))
        }
    }

    private var muscleChips: some View {
        FlowLayout(spacing: 8) {
            ForEach(muscleTags, id: \.self) { tag in
                Button { muscleTags.removeAll { $0 == tag } } label: {
                    HStack(spacing: 8) {
                        Text(tag).font(.callout.bold()).lineLimit(1)
                        Image(systemName: "xmark").font(.caption2.bold())
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L("移除%@", tag)))
            }
        }
    }

    private var actionRows: some View {
        VStack(spacing: 0) {
            ForEach(actions, id: \.self) { action in
                HStack {
                    Text(action).font(.callout.bold())
                    Spacer()
                    Button { actions.removeAll { $0 == action } } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(Theme.secondaryText)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(L("移除%@", action)))
                }
                .frame(minHeight: 52)
                .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
            }
        }
    }

    // MARK: - 動作

    /// 舊資料可能有清單以外的部位，保留它才不會在畫面上消失。
    private var bodyParts: [String] {
        let current = equipment?.mainPart ?? BodyPart.fullBody
        return BodyPart.all.contains(current) ? BodyPart.all : BodyPart.all + [current]
    }

    private var hasChanges: Bool {
        name != equipment?.name ?? ""
            || location != equipment?.location ?? ""
            || mainPart != equipment?.mainPart ?? BodyPart.fullBody
            || muscleTags != equipment?.muscleTags ?? []
            || actions != equipment?.actions ?? []
            || nfcTagId != equipment?.nfcTagId
            || image !== originalImage
            || !muscleInput.isEmpty || !actionInput.isEmpty
    }

    private func commit(_ text: Binding<String>, to list: Binding<[String]>) {
        let trimmed = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        text.wrappedValue = ""
        guard !trimmed.isEmpty, !list.wrappedValue.contains(trimmed) else { return }
        list.wrappedValue.append(trimmed)
    }

    /// 從選圖畫面返回時也會觸發 onAppear，因此只載入一次，避免蓋掉新選的照片。
    private func loadOriginalImage() {
        guard !didLoadImage else { return }
        didLoadImage = true
        originalImage = equipment?.imageName.flatMap { ImageStore.shared.thumbnail(named: $0, maxPixels: 1600) }
        image = originalImage
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            alertMessage = L("請輸入器材名稱")
            return
        }
        // 已輸入但還沒按加號的內容也一併保存。
        commit($muscleInput, to: $muscleTags)
        commit($actionInput, to: $actions)

        // 照片沒有更動就保留原檔；原檔讀不到時也不要清掉檔名。
        var imageName = equipment?.imageName
        if image !== originalImage {
            imageName = image.flatMap { ImageStore.shared.save($0) }
            if image != nil && imageName == nil {
                alertMessage = L("照片儲存失敗，請稍後再試")
                return
            }
        }

        let trimmedLocation = location.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedLocation.isEmpty { dataManager.addLocation(trimmedLocation) }
        let saved = Equipment(
            id: equipment?.id ?? UUID(),
            name: trimmedName,
            imageName: imageName,
            nfcTagId: nfcTagId,
            location: trimmedLocation.isEmpty ? nil : trimmedLocation,
            pr: equipment?.pr,
            mainPart: mainPart,
            muscleTags: muscleTags,
            actions: actions
        )
        if equipment == nil {
            dataManager.addEquipment(saved)
        } else {
            dataManager.updateEquipment(saved)
        }
        dismiss()
    }
}
