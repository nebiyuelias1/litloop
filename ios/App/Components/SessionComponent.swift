//
//  SessionComponent.swift
//  LitLoop
//

import Foundation
import HotwireNative

extension Notification.Name {
    /// Posted after a sign-in or sign-out, with the landing page as `object` (a URL, or nil).
    static let litLoopSessionChanged = Notification.Name("LitLoopSessionChanged")
}

// Session changes (bridge--session):
//   "changed"  the first page after a sign-in or sign-out; every tab drops
//              the pages from before it (and their Back buttons) and reloads.
// SceneDelegate rebuilds the tabs.
final class SessionComponent: BridgeComponent {
    override class var name: String { "session" }

    override func onReceive(message: Message) {
        guard message.event == "changed" else { return }
        let data: ChangedData? = message.data()
        let url = data?.url.flatMap { URL(string: $0) }
        // Not while the page that sent this is still handling the message.
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .litLoopSessionChanged, object: url)
        }
    }

    private struct ChangedData: Decodable {
        let url: String?
    }
}
