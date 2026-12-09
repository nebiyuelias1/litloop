//
//  InlineUriRouteDecisionHandler.swift
//  LitLoop
//

import Foundation
import HotwireNative

// Blocks data: and blob: URIs from falling through to
// SystemNavigationRouteDecisionHandler (UIApplication.shared.open can't open them).
final class InlineUriRouteDecisionHandler: RouteDecisionHandler {
    let name = "inline-uri"

    func matches(location: URL, configuration: Navigator.Configuration) -> Bool {
        guard let scheme = location.scheme?.lowercased() else { return false }
        return scheme == "data" || scheme == "blob"
    }

    func handle(location: URL, configuration: Navigator.Configuration, navigator: Navigator) -> Router.Decision {
        .cancel
    }
}
