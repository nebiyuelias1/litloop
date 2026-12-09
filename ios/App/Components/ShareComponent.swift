//
//  ShareComponent.swift
//  LitLoop
//

import Foundation
import HotwireNative
import LinkPresentation
import Photos
import UIKit
import UniformTypeIdentifiers

// Native share sheet & image save (bridge--share):
//   "link"   opens UIActivityViewController for a web URL ({ url, title?, text? })
//   "image"  opens UIActivityViewController for a PNG image ({ image, filename?, title?, text? })
//   "save"   saves a PNG image directly to the Photos library ({ image, filename? })
final class ShareComponent: BridgeComponent {
    override class var name: String { "share" }

    override func onReceive(message: Message) {
        switch message.event {
        case "link":
            shareLink(message)
        case "image":
            shareImage(message)
        case "save":
            saveImage(message)
        default:
            break
        }
    }

    private func shareLink(_ message: Message) {
        guard let data: LinkData = message.data(),
              let urlString = data.url?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return
        }

        let title = data.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = (title?.isEmpty == false) ? title : nil
        let text = data.text?.trimmingCharacters(in: .whitespacesAndNewlines)

        var items: [Any] = [ShareLinkItemSource(url: url, title: resolvedTitle)]
        if let text, !text.isEmpty {
            items.insert(text, at: 0)
        }

        DispatchQueue.main.async { [weak self] in
            self?.presentShareSheet(items: items)
        }
    }

    private func shareImage(_ message: Message) {
        let jsonData = message.jsonData

        Task { [weak self] in
            // Decoding a multi-megabyte base64 PNG and writing it to disk stays off the main thread.
            let prepared = await Task.detached(priority: .userInitiated) {
                ShareComponent.prepareSharedImage(jsonData: jsonData)
            }.value

            guard let self else { return }
            guard let prepared else {
                self.replyStatus("failed", to: message)
                return
            }

            var items: [Any] = [ShareImageItemSource(fileURL: prepared.fileURL, title: prepared.title)]
            if let text = prepared.text {
                items.append(text)
            }

            let presented = self.presentShareSheet(items: items)
            self.replyStatus(presented ? "shared" : "failed", to: message)
        }
    }

    private func saveImage(_ message: Message) {
        let jsonData = message.jsonData

        Task { [weak self] in
            let bytes = await Task.detached(priority: .userInitiated) {
                ShareComponent.decodeImageBytes(jsonData: jsonData)
            }.value

            guard let self else { return }
            guard let bytes else {
                self.replyStatus("failed", to: message)
                return
            }

            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                self.replyStatus("failed", to: message)
                return
            }

            do {
                try await PHPhotoLibrary.shared().performChanges {
                    let request = PHAssetCreationRequest.forAsset()
                    request.addResource(with: .photo, data: bytes, options: nil)
                }
                self.replyStatus("saved", to: message)
            } catch {
                NSLog("ShareComponent: failed to save photo: \(error.localizedDescription)")
                self.replyStatus("failed", to: message)
            }
        }
    }

    private nonisolated static func decodeImageBytes(jsonData: String) -> Data? {
        guard let json = jsonData.data(using: .utf8),
              let data = try? JSONDecoder().decode(ImageData.self, from: json),
              let rawImage = data.image, !rawImage.isEmpty else {
            return nil
        }

        let base64: String
        if let range = rawImage.range(of: "base64,") {
            base64 = String(rawImage[range.upperBound...])
        } else {
            base64 = rawImage
        }

        guard let bytes = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
              !bytes.isEmpty,
              UIImage(data: bytes) != nil else {
            return nil
        }
        return bytes
    }

    // Tells the web side whether the share sheet opened, so it can show an error when it did not.
    // The reply replaces the (large) image payload with just the status.
    private func replyStatus(_ status: String, to message: Message) {
        reply(with: message.replacing(jsonData: "{\"status\":\"\(status)\"}"))
    }

    private struct PreparedImage: Sendable {
        let fileURL: URL
        let title: String?
        let text: String?
    }

    private nonisolated static func prepareSharedImage(jsonData: String) -> PreparedImage? {
        guard let json = jsonData.data(using: .utf8),
              let data = try? JSONDecoder().decode(ImageData.self, from: json),
              let rawImage = data.image, !rawImage.isEmpty else {
            return nil
        }

        let base64: String
        if let range = rawImage.range(of: "base64,") {
            base64 = String(rawImage[range.upperBound...])
        } else {
            base64 = rawImage
        }

        guard let bytes = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
              !bytes.isEmpty,
              UIImage(data: bytes) != nil else {
            return nil
        }

        // Each share gets its own directory so the file keeps its name (e.g. meetup-story-flyer-42.png)
        // and a later share never overwrites one a receiving app is still reading.
        let sharedRoot = FileManager.default.temporaryDirectory.appendingPathComponent("shared", isDirectory: true)
        deleteStaleShares(in: sharedRoot)
        let shareDir = sharedRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let fileURL = shareDir.appendingPathComponent(sanitizeFilename(data.filename))

        do {
            try FileManager.default.createDirectory(at: shareDir, withIntermediateDirectories: true)
            try bytes.write(to: fileURL, options: .atomic)
        } catch {
            return nil
        }

        let title = data.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = data.text?.trimmingCharacters(in: .whitespacesAndNewlines)
        return PreparedImage(
            fileURL: fileURL,
            title: (title?.isEmpty == false) ? title : nil,
            text: (text?.isEmpty == false) ? text : nil
        )
    }

    private nonisolated static func deleteStaleShares(in directory: URL, maxAge: TimeInterval = 60 * 60) {
        let fileManager = FileManager.default
        guard let entries = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey]
        ) else {
            return
        }

        let cutoff = Date().addingTimeInterval(-maxAge)
        for entry in entries {
            let modified = (try? entry.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let modified, modified < cutoff {
                try? fileManager.removeItem(at: entry)
            }
        }
    }

    private nonisolated static func sanitizeFilename(_ raw: String?) -> String {
        let fallback = "flyer.png"
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return fallback }
        let leaf = raw.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? ""
        let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-")
        var cleaned = String(leaf.filter { allowed.contains($0) })
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        if cleaned.isEmpty { return fallback }
        return cleaned.lowercased().hasSuffix(".png") ? cleaned : cleaned + ".png"
    }

    @discardableResult
    private func presentShareSheet(items: [Any]) -> Bool {
        guard let viewController = delegate?.destination as? UIViewController,
              viewController.viewIfLoaded?.window != nil else {
            return false
        }

        var presenter = viewController
        while let next = presenter.presentedViewController {
            if next is UIActivityViewController { return false }
            presenter = next
        }

        let activityViewController = UIActivityViewController(
            activityItems: items,
            applicationActivities: nil
        )

        // Required on iPad so presenting a share sheet doesn't throw.
        if let popover = activityViewController.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(
                x: presenter.view.bounds.midX,
                y: presenter.view.bounds.midY,
                width: 0,
                height: 0
            )
            popover.permittedArrowDirections = []
        }

        presenter.present(activityViewController, animated: true)
        return true
    }

    private struct LinkData: Decodable {
        let url: String?
        let title: String?
        let text: String?
    }

    private struct ImageData: Decodable, Sendable {
        let image: String?
        let filename: String?
        let title: String?
        let text: String?
    }
}

private final class ShareLinkItemSource: NSObject, UIActivityItemSource {
    private let url: URL
    private let title: String?

    init(url: URL, title: String?) {
        self.url = url
        self.title = title
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        url
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        itemForActivityType activityType: UIActivity.ActivityType?
    ) -> Any? {
        url
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        subjectForActivityType activityType: UIActivity.ActivityType?
    ) -> String {
        title ?? ""
    }

    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.originalURL = url
        metadata.url = url
        metadata.title = title
        return metadata
    }
}

private final class ShareImageItemSource: NSObject, UIActivityItemSource {
    private let fileURL: URL
    private let title: String?

    init(fileURL: URL, title: String?) {
        self.fileURL = fileURL
        self.title = title
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        fileURL
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        itemForActivityType activityType: UIActivity.ActivityType?
    ) -> Any? {
        fileURL
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        subjectForActivityType activityType: UIActivity.ActivityType?
    ) -> String {
        title ?? ""
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        dataTypeIdentifierForActivityType activityType: UIActivity.ActivityType?
    ) -> String {
        UTType.png.identifier
    }

    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title ?? fileURL.lastPathComponent
        metadata.imageProvider = NSItemProvider(contentsOf: fileURL)
        return metadata
    }
}
