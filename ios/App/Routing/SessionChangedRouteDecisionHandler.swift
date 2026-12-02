//
//  SessionChangedRouteDecisionHandler.swift
//  LitLoop
//

import Foundation
import HotwireNative

// After a sign-in or sign-out the server sends the app to /session_changed?to=…
// Caught here before it loads: SceneDelegate rebuilds every tab, then opens
// `to`, so the landing page loads once. (If it loads anyway, its page asks
// for the same rebuild through SessionComponent.)
final class SessionChangedRouteDecisionHandler: RouteDecisionHandler {
    let name = "session-changed"

    func matches(location: URL, configuration: Navigator.Configuration) -> Bool {
        location.scheme == baseURL.scheme &&
            location.host == baseURL.host &&
            location.port == baseURL.port &&
            location.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")) == "session_changed"
    }

    func handle(location: URL, configuration: Navigator.Configuration, navigator: Navigator) -> Router.Decision {
        let to = URLComponents(url: location, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "to" })?.value
        let landing = to
            .flatMap { $0.hasPrefix("/") && !$0.hasPrefix("//") ? $0 : nil }
            .flatMap { URL(string: $0, relativeTo: baseURL)?.absoluteURL }
        // After the navigator has finished deciding on this location.
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .litLoopSessionChanged, object: landing)
        }
        return .cancel
    }
}
