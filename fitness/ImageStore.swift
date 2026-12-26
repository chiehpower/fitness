import ImageIO
import SwiftUI
import UIKit

/// 器材照片的存取：存檔時縮小尺寸，顯示時使用保持比例的快取縮圖。
final class ImageStore {
    static let shared = ImageStore(
        directory: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    )

    private static let maxStoredPixels: CGFloat = 1600
    private static let maxBackupBytes = 1_000_000

    private let directory: URL
    private let cache = NSCache<NSString, UIImage>()

    init(directory: URL) {
        self.directory = directory
        cache.totalCostLimit = 64 * 1024 * 1024
    }

    func save(_ image: UIImage) -> String? {
        let name = UUID().uuidString + ".jpg"
        guard let data = Self.downscaled(image).jpegData(compressionQuality: 0.8) else { return nil }
        do {
            try write(data, named: name)
            return name
        } catch {
            return nil
        }
    }

    func write(_ data: Data, named name: String) throws {
        guard let url = url(for: name) else { throw CocoaError(.fileWriteInvalidFileName) }
        try data.write(to: url, options: .atomic)
        cache.removeAllObjects()
    }

    func delete(_ name: String) {
        guard let url = url(for: name) else { return }
        try? FileManager.default.removeItem(at: url)
        cache.removeAllObjects()
    }

    func fullImage(named name: String) -> UIImage? {
        url(for: name).flatMap { UIImage(contentsOfFile: $0.path) }
    }

    func thumbnail(named name: String, maxPixels: CGFloat) -> UIImage? {
        let key = "\(name)@\(Int(maxPixels))" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let image = resizedImage(named: name, maxPixels: maxPixels) else { return nil }
        cache.setObject(image, forKey: key, cost: Int(image.size.width * image.size.height * 4))
        return image
    }

    /// 舊版存下的原尺寸照片可能很大，放進備份前先縮小。
    func backupData(named name: String) -> Data? {
        guard let url = url(for: name), let data = try? Data(contentsOf: url) else { return nil }
        guard data.count > Self.maxBackupBytes else { return data }
        return resizedImage(named: name, maxPixels: Self.maxStoredPixels)?
            .jpegData(compressionQuality: 0.8) ?? data
    }

    /// 只接受單純檔名，避免匯入的備份寫到資料夾之外。
    private func url(for name: String) -> URL? {
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else { return nil }
        return directory.appendingPathComponent(name)
    }

    private func resizedImage(named name: String, maxPixels: CGFloat) -> UIImage? {
        guard let url = url(for: name),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }

    private static func downscaled(_ image: UIImage) -> UIImage {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let longest = max(pixels.width, pixels.height)
        guard longest > maxStoredPixels else { return image }
        let ratio = maxStoredPixels / longest
        let target = CGSize(width: (pixels.width * ratio).rounded(), height: (pixels.height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

/// 在背景載入縮圖，填滿外層給定的框。
struct StoredImageView: View {
    let imageName: String?
    let maxPixels: CGFloat
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                FilledImage(image: image)
            } else {
                Image(systemName: "photo")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 36, maxHeight: 36)
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .task(id: imageName) {
            guard let imageName else {
                image = nil
                return
            }
            let pixels = maxPixels
            let loaded = await Task.detached(priority: .userInitiated) {
                ImageStore.shared.thumbnail(named: imageName, maxPixels: pixels)
            }.value
            if !Task.isCancelled { image = loaded }
        }
    }
}

/// 填滿外框並裁切。放在 overlay 內，寬照片才不會把外層版面撐開。
struct FilledImage: View {
    let image: UIImage

    var body: some View {
        Color.clear
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
            .contentShape(Rectangle())
    }
}
