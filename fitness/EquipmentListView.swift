import SwiftUI

struct EquipmentListView: View {
    @ObservedObject var dataManager: DataManager
    @State private var form: EquipmentForm?
    @State private var enlargedImage: EnlargedImage?
    @State private var pendingDeletion: Equipment?
    @State private var searchText = ""

    private enum EquipmentForm: Identifiable {
        case add
        case edit(Equipment)

        var id: String {
            switch self {
            case .add: return "add"
            case .edit(let equipment): return equipment.id.uuidString
            }
        }

        var equipment: Equipment? {
            if case .edit(let equipment) = self { return equipment }
            return nil
        }
    }

    private struct EnlargedImage: Identifiable {
        let id: String
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                HStack {
                    Text(L("器材"))
                        .font(.largeTitle.weight(.heavy))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { form = .add } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 52, height: 52)
                            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(L("新增器材")))
                }
                searchField.padding(.vertical, 6)

                if filteredEquipments.isEmpty {
                    Text(L(dataManager.equipments.isEmpty ? "還沒有器材，按右上角的加號新增" : "找不到符合的器材"))
                        .font(.callout)
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.top, 60)
                }
                ForEach(filteredEquipments) { equipmentRow($0) }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .foregroundStyle(Theme.text)
        .screenBackground()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $form) { form in
            EquipmentFormView(dataManager: dataManager, equipment: form.equipment)
        }
        .sheet(item: $enlargedImage) { EnlargedImageView(imageName: $0.id) }
        .alert(L("刪除這個器材？"), isPresented: Binding(
            get: { pendingDeletion != nil },
            set: { if !$0 { pendingDeletion = nil } }
        ), presenting: pendingDeletion) { equipment in
            Button(L("刪除"), role: .destructive) { dataManager.deleteEquipment(equipment) }
            Button(L("取消"), role: .cancel) {}
        } message: { _ in
            Text(L("過去的訓練紀錄會保留。"))
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondaryText)
            TextField(L("搜尋器材"), text: $searchText, prompt: Text(L("搜尋器材")).foregroundStyle(Theme.secondaryText))
                .submitLabel(.search)
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L("清除")))
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, searchText.isEmpty ? 16 : 4)
        .frame(minHeight: 52)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func equipmentRow(_ equipment: Equipment) -> some View {
        HStack(spacing: 0) {
            Button {
                if let imageName = equipment.imageName {
                    enlargedImage = EnlargedImage(id: imageName)
                } else {
                    form = .edit(equipment)
                }
            } label: {
                StoredImageView(imageName: equipment.imageName, maxPixels: 300)
                    .frame(width: 88, height: 88)
                    .background(Theme.line)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L("%@的照片", equipment.name)))

            Button { form = .edit(equipment) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(equipment.name).font(.title3.weight(.heavy)).lineLimit(2)
                        Spacer(minLength: 8)
                        Text(BodyPart.label(equipment.mainPart))
                            .font(.footnote.bold())
                            .foregroundStyle(Theme.accent)
                    }
                    if !equipment.muscleTags.isEmpty {
                        Text(equipment.muscleTags.joined(separator: L("、"))).font(.subheadline).lineLimit(1)
                    }
                    if let details = details(of: equipment) {
                        Text(details).font(.footnote).foregroundStyle(Theme.secondaryText).lineLimit(1)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.leading, 14)
                .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(L("編輯器材")))
        }
        .padding(12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contextMenu {
            Button { form = .edit(equipment) } label: { Label(L("編輯"), systemImage: "pencil") }
            Button(role: .destructive) { pendingDeletion = equipment } label: { Label(L("刪除"), systemImage: "trash") }
        }
    }

    private func details(of equipment: Equipment) -> String? {
        var parts: [String] = []
        if let location = equipment.location, !location.isEmpty { parts.append(location) }
        if !equipment.actions.isEmpty { parts.append(L("%d 種姿勢", equipment.actions.count)) }
        return parts.isEmpty ? nil : parts.joined(separator: L("，"))
    }

    private var filteredEquipments: [Equipment] {
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return dataManager.equipments }
        return dataManager.equipments.filter { $0.name.localizedCaseInsensitiveContains(keyword) }
    }
}
