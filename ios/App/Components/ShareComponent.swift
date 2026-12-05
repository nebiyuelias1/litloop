//
//  ShareComponent.swift
//  LitLoop
//

import Foundation
import HotwireNative
import LinkPresentation
import UIKit

// Native share sheet (bridge--share):
//   "link"   opens UIActivityViewController for a web URL ({ url, title?, text? })
//   "image"  opens UIActivityViewController for a PNG image ({ image, filename?, title?, text? })
final class ShareComponent: BridgeComponent {
    override class var name: String { "share" }

    override func onReceive(message: Message) {
        switch message.event {
        case "link":
            shareLink(message)
        case "image":
            shareImage(message)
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

        presentShareSheet(items: items)
    }

    private func shareImage(_ message: Message) {
        guard let data: ImageData = message.data(),
              let rawImage = data.image, !rawImage.isEmpty else {
            return
        }

        let base64: String
        if let range = rawImage.range(of: "base64,") {
            base64 = String(rawImage[range.upperBound...])
        } else {
            base64 = rawImage
        }

        guard let bytes = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
              let image = UIImage(data: bytes) else {
            return
        }

        let title = data.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = (title?.isEmpty == false) ? title : nil
        let text = data.text?.trimmingCharacters(in: .whitespacesAndNewlines)

        var items: [Any] = [ShareImageItemSource(image: image, title: resolvedTitle)]
        if let text, !text.isEmpty {
            items.append(text)
        }

        presentShareSheet(items: items)
    }

    private func presentShareSheet(items: [Any]) {
        DispatchQueue.main.async { [weak self] in
            guard let viewController = self?.delegate?.destination as? UIViewController,
                  viewController.viewIfLoaded?.window != nil else {
                return
            }

            var presenter = viewController
            while let next = presenter.presentedViewController {
                if next is UIActivityViewController { return }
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
        }
    }

    private struct LinkData: Decodable {
        let url: String?
        let title: String?
        let text: String?
    }

    private struct ImageData: Decodable {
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
    private let image: UIImage
    private let title: String?

    init(image: UIImage, title: String?) {
        self.image = image
        self.title = title
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        image
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        itemForActivityType activityType: UIActivity.ActivityType?
    ) -> Any? {
        image
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        subjectForActivityType activityType: UIActivity.ActivityType?
    ) -> String {
        title ?? ""
    }

    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title
        metadata.imageProvider = NSItemProvider(object: image)
        return metadata
    }
}
