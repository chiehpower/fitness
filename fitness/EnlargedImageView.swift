import SwiftUI

struct EnlargedImageView: View {
    let imageName: String
    @State private var image: UIImage?
    @State private var isLoading = true
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack {
            if isLoading {
                ProgressView()
            } else if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding()
            } else {
                Text(L("無法載入圖片"))
                    .foregroundColor(.red)
            }

            Button(L("關閉")) { dismiss() }
                .padding()
        }
        .task(id: imageName) {
            let name = imageName
            image = await Task.detached(priority: .userInitiated) {
                ImageStore.shared.fullImage(named: name)
            }.value
            isLoading = false
        }
    }
}
