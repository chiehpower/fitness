import SwiftUI
import Combine
import UIKit
import CoreNFC

final class NFCScanner: NSObject, ObservableObject, NFCNDEFReaderSessionDelegate {
    private var session: NFCNDEFReaderSession?
    private var onResult: ((String) -> Void)?
    private var onError: ((String) -> Void)?

    func beginScanning(onResult: @escaping (String) -> Void, onError: @escaping (String) -> Void) {
        guard NFCNDEFReaderSession.readingAvailable else {
            onError(L("此裝置不支援 NFC"))
            return
        }

        self.onResult = onResult
        self.onError = onError

        let session = NFCNDEFReaderSession(delegate: self, queue: .main, invalidateAfterFirstRead: true)
        session.alertMessage = L("請將 iPhone 靠近 NFC Tag")
        session.begin()
        self.session = session
    }

    func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        self.session = nil
        // 讀取成功後系統也會以 FirstNDEFTagRead 結束工作階段，不算錯誤。
        if let code = (error as? NFCReaderError)?.code,
           code == .readerSessionInvalidationErrorUserCanceled || code == .readerSessionInvalidationErrorFirstNDEFTagRead {
            return
        }
        onError?(L("NFC 讀取失敗，請再試一次"))
    }

    func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {
        guard let tagId = extractTagId(from: messages) else {
            onError?(L("無法讀取有效的 Tag ID"))
            return
        }
        onResult?(tagId)
    }

    private func extractTagId(from messages: [NFCNDEFMessage]) -> String? {
        for message in messages {
            for record in message.records {
                if let id = parseRecord(record) {
                    return id
                }
            }
        }
        return nil
    }

    private func parseRecord(_ record: NFCNDEFPayload) -> String? {
        if record.typeNameFormat == .nfcWellKnown {
            if record.type == Data([0x54]) { // "T"
                if let text = parseWellKnownText(record) {
                    return extractUuid(from: text)
                }
            } else if record.type == Data([0x55]) { // "U"
                if let url = parseWellKnownURL(record) {
                    return extractUuid(from: url)
                }
            }
        }

        if let raw = String(data: record.payload, encoding: .utf8) {
            return extractUuid(from: raw)
        }

        return nil
    }

    private func parseWellKnownText(_ record: NFCNDEFPayload) -> String? {
        let payload = [UInt8](record.payload)
        guard payload.count > 1 else {
            return nil
        }
        let status = payload[0]
        let languageCodeLength = Int(status & 0x3F)
        guard payload.count > 1 + languageCodeLength else {
            return nil
        }
        let textData = Data(payload[(1 + languageCodeLength)...])
        return String(data: textData, encoding: .utf8)
    }

    private func parseWellKnownURL(_ record: NFCNDEFPayload) -> String? {
        let payload = [UInt8](record.payload)
        guard let prefixCode = payload.first else {
            return nil
        }
        let prefix = urlPrefix(for: prefixCode)
        let urlData = Data(payload.dropFirst())
        guard let url = String(data: urlData, encoding: .utf8) else {
            return nil
        }
        return prefix + url
    }

    private func urlPrefix(for code: UInt8) -> String {
        switch code {
        case 0x01:
            return "http://www."
        case 0x02:
            return "https://www."
        case 0x03:
            return "http://"
        case 0x04:
            return "https://"
        default:
            return ""
        }
    }

    private func extractUuid(from raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if UUID(uuidString: trimmed) != nil {
            return trimmed
        }

        let pattern = "[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}"
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
           let range = Range(match.range, in: trimmed) {
            return String(trimmed[range])
        }

        return nil
    }
}

/// 器材表單中的 NFC 綁定列。
struct NFCTagRow: View {
    @Binding var tagId: String?
    let isTagInUse: (String) -> Bool
    @StateObject private var scanner = NFCScanner()
    @State private var errorMessage: String?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "wave.3.right").font(.title2.weight(.semibold)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "NFC Tag").font(.callout.bold())
                Text(tagId ?? L("未綁定"))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
            if tagId != nil {
                Button(L("清除")) { tagId = nil }
                    .font(.callout.bold())
                    .foregroundStyle(Theme.danger)
                    .frame(minWidth: 44, minHeight: 44)
            }
            Button(action: scan) {
                Text(L("掃描"))
                    .font(.callout.bold())
                    .foregroundStyle(Theme.background)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(Theme.text, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L("掃描 NFC Tag")))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .alert(L("錯誤"), isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button(L("確定"), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func scan() {
        scanner.beginScanning(
            onResult: { scanned in
                if isTagInUse(scanned) {
                    errorMessage = L("此 NFC Tag 已綁定器材")
                } else {
                    tagId = scanned
                }
            },
            onError: { errorMessage = $0 }
        )
    }
}
